from __future__ import annotations

import logging
import time
from typing import Any

from fastapi import Depends, FastAPI, HTTPException, Request, Response
from fastapi.responses import JSONResponse
from starlette.types import ASGIApp, Message, Receive, Scope, Send

from .agent import BaseAgentDispatcher, ProviderError, build_dispatcher, build_prompts
from .config import MAX_BODY_BYTES, Settings, load_settings
from .db import Database, effective_limits
from .limits import LimitExceeded, LimitManager, estimate_tokens
from .schemas import HealthResponse, MeResponse, PlanRequest, PlanResponse, UsageSummary
from .security import SECURITY_HEADERS, extract_client_ip, hash_ip, parse_bearer_token

log = logging.getLogger("zfc.planner")


class BodySizeLimitMiddleware:
    def __init__(self, app: ASGIApp, max_bytes: int = MAX_BODY_BYTES) -> None:
        self.app = app
        self.max_bytes = max_bytes

    async def __call__(self, scope: Scope, receive: Receive, send: Send) -> None:
        if scope["type"] != "http":
            await self.app(scope, receive, send)
            return

        method = scope.get("method", "GET").upper()
        headers = dict(scope.get("headers") or [])
        cl_raw = headers.get(b"content-length")
        if cl_raw is not None:
            try:
                cl_val = int(cl_raw.decode("ascii").strip())
            except (UnicodeDecodeError, ValueError):
                await self._send_json(scope, receive, send, 400, {"detail": "Invalid Content-Length"})
                return
            if cl_val < 0:
                await self._send_json(scope, receive, send, 400, {"detail": "Invalid Content-Length"})
                return
            if cl_val > self.max_bytes:
                await self._send_json(scope, receive, send, 413, {"detail": "Request body too large"})
                return

        if method in ("GET", "HEAD", "OPTIONS"):
            await self.app(scope, receive, send)
            return

        chunks: list[bytes] = []
        total_bytes = 0
        more_body = True
        while more_body:
            message = await receive()
            if message["type"] == "http.disconnect":
                return
            if message["type"] != "http.request":
                continue
            body = message.get("body") or b""
            total_bytes += len(body)
            if total_bytes > self.max_bytes:
                await self._send_json(scope, receive, send, 413, {"detail": "Request body too large"})
                return
            chunks.append(body)
            more_body = bool(message.get("more_body", False))

        full_body = b"".join(chunks)
        sent = False

        async def replay_receive() -> Message:
            nonlocal sent
            if not sent:
                sent = True
                return {"type": "http.request", "body": full_body, "more_body": False}
            return await receive()

        await self.app(scope, replay_receive, send)

    @staticmethod
    async def _send_json(
        scope: Scope,
        receive: Receive,
        send: Send,
        status: int,
        body: dict[str, Any],
    ) -> None:
        resp = JSONResponse(status_code=status, content=body, headers=SECURITY_HEADERS)
        await resp(scope, receive, send)


class SecurityHeadersMiddleware:
    def __init__(self, app: ASGIApp) -> None:
        self.app = app

    async def __call__(self, scope: Scope, receive: Receive, send: Send) -> None:
        if scope["type"] != "http":
            await self.app(scope, receive, send)
            return

        async def send_with_headers(message: Message) -> None:
            if message["type"] == "http.response.start":
                raw_headers = list(message.get("headers") or [])
                existing_keys = {k.lower() for k, _ in raw_headers}
                for name, value in SECURITY_HEADERS.items():
                    if name.lower().encode("latin-1") not in existing_keys:
                        raw_headers.append((name.lower().encode("latin-1"), value.encode("latin-1")))
                message = {**message, "headers": raw_headers}
            await send(message)

        await self.app(scope, receive, send_with_headers)


def create_app(
    settings: Settings | None = None,
    dispatcher: BaseAgentDispatcher | None = None,
) -> FastAPI:
    cfg = settings or load_settings()
    db = Database(cfg.db_path)
    limiter = LimitManager(db, cfg)
    agent = dispatcher or build_dispatcher(cfg)

    docs_url = "/docs" if cfg.debug else None
    redoc_url = "/redoc" if cfg.debug else None
    openapi_url = "/openapi.json" if cfg.debug else None

    app = FastAPI(
        title="ZenFlip Planner API",
        version="0.1.0",
        docs_url=docs_url,
        redoc_url=redoc_url,
        openapi_url=openapi_url,
    )
    app.state.settings = cfg
    app.state.db = db
    app.state.limiter = limiter
    app.state.agent = agent

    app.add_middleware(BodySizeLimitMiddleware, max_bytes=MAX_BODY_BYTES)
    app.add_middleware(SecurityHeadersMiddleware)

    def require_active_key(request: Request) -> dict[str, Any]:
        direct_host = request.client.host if request.client else None
        client_ip = extract_client_ip(
            direct_host=direct_host,
            x_real_ip=request.headers.get("x-real-ip"),
            x_forwarded_for=request.headers.get("x-forwarded-for"),
            trust_proxy_headers=cfg.trust_proxy_headers,
            trusted_proxies=cfg.trusted_proxies,
        )
        ip_h = hash_ip(cfg.key_pepper, client_ip)
        retry_ban = db.is_ip_banned(ip_h)
        if retry_ban > 0:
            raise HTTPException(
                status_code=429,
                detail="Too many failed authentication attempts",
                headers={"Retry-After": str(retry_ban)},
            )

        raw_key = parse_bearer_token(request.headers.get("authorization"))
        if raw_key is None:
            ban_sec = db.record_auth_failure(
                ip_h,
                cfg.auth_max_failures,
                cfg.auth_window_sec,
                cfg.auth_ban_sec,
                "invalid_bearer",
            )
            if ban_sec > 0:
                raise HTTPException(
                    status_code=429,
                    detail="Too many failed authentication attempts",
                    headers={"Retry-After": str(ban_sec)},
                )
            raise HTTPException(status_code=401, detail="Invalid or missing API key")

        row = db.lookup_key(cfg.key_pepper, raw_key)
        if row is None or row["status"] == "revoked":
            reason = "revoked_key" if row is not None else "unknown_key"
            ban_sec = db.record_auth_failure(
                ip_h,
                cfg.auth_max_failures,
                cfg.auth_window_sec,
                cfg.auth_ban_sec,
                reason,
            )
            if ban_sec > 0:
                raise HTTPException(
                    status_code=429,
                    detail="Too many failed authentication attempts",
                    headers={"Retry-After": str(ban_sec)},
                )
            raise HTTPException(status_code=401, detail="Invalid or missing API key")

        if row["status"] == "pending":
            raise HTTPException(status_code=403, detail="API key is pending approval")

        return {"row": row, "ip_hash": ip_h}

    @app.get("/v1/health", response_model=HealthResponse)
    async def health() -> HealthResponse:
        return HealthResponse(
            ok=True,
            default_model=cfg.default_model,
            fallback_model=cfg.fallback_model,
        )

    @app.get("/v1/me", response_model=MeResponse)
    async def me(auth: dict[str, Any] = Depends(require_active_key)) -> MeResponse:
        row = auth["row"]
        limits = effective_limits(row, cfg.role_defaults)
        usage = db.get_key_usage_today(row["id"])
        return MeResponse(
            key_id=row["id"],
            label=row["label"],
            status=row["status"],
            requests_today=int(usage["requests_today"]),
            requests_limit_day=limits.req_day,
            tokens_today=int(usage["tokens_today"]),
            tokens_limit_day=limits.tokens_day,
        )

    @app.post("/v1/plan", response_model=PlanResponse)
    async def plan(
        body: PlanRequest,
        response: Response,
        auth: dict[str, Any] = Depends(require_active_key),
    ) -> PlanResponse:
        row = auth["row"]
        sys_prompt, usr_prompt = build_prompts(body)
        est_in = estimate_tokens(sys_prompt) + estimate_tokens(usr_prompt)

        try:
            reservation = limiter.reserve_plan(row["id"], est_in)
        except LimitExceeded as exc:
            status_code = 403 if exc.code == "key_inactive" else 429
            raise HTTPException(
                status_code=status_code,
                detail=exc.message,
                headers={"Retry-After": str(exc.retry_after)},
            )

        started = time.monotonic()
        try:
            result = await agent.plan(body)
        except ProviderError:
            latency_ms = int((time.monotonic() - started) * 1000)
            limiter.finalize(
                reservation,
                ok=False,
                model=None,
                fallback_used=False,
                tokens_in=0,
                tokens_out=0,
                latency_ms=latency_ms,
            )
            raise HTTPException(status_code=503, detail="Planner model is temporarily unavailable")
        except Exception:
            latency_ms = int((time.monotonic() - started) * 1000)
            limiter.finalize(
                reservation,
                ok=False,
                model=None,
                fallback_used=False,
                tokens_in=0,
                tokens_out=0,
                latency_ms=latency_ms,
            )
            log.error("unexpected planner failure")
            raise HTTPException(status_code=500, detail="Internal planner error")

        latency_ms = int((time.monotonic() - started) * 1000)
        usage_summary = limiter.finalize(
            reservation,
            ok=True,
            model=result.model,
            fallback_used=result.fallback_used,
            tokens_in=result.tokens_in,
            tokens_out=result.tokens_out,
            latency_ms=latency_ms,
        )
        return PlanResponse(
            reply=result.reply,
            model=result.model,
            fallback_used=result.fallback_used,
            actions=result.actions,
            usage=UsageSummary(**usage_summary),
        )

    return app


def get_app() -> FastAPI:
    return create_app()
