from __future__ import annotations

import asyncio
import logging
import time
from collections import defaultdict, deque
from datetime import date as dt_date
from datetime import timedelta
from typing import Any

from fastapi import Depends, FastAPI, HTTPException, Request, Response
from fastapi.responses import FileResponse, HTMLResponse, JSONResponse, RedirectResponse
from starlette.types import ASGIApp, Message, Receive, Scope, Send

from .agent import BaseAgentDispatcher, ProviderError, build_dispatcher, build_prompts
from .config import MAX_BODY_BYTES, Settings, load_settings
from .db import Database, effective_limits
from .linkpage import render as render_link_page
from .limits import LimitExceeded, LimitManager, estimate_tokens
from .planstore import LinkError, PlanError, PlanStore
from .releases import MEDIA_TYPES, PLATFORMS, Releases
from .schemas import (
    HealthResponse,
    MeResponse,
    PairRequest,
    PairResponse,
    PlanRequest,
    PlanResponse,
    SyncRequest,
    UsageSummary,
)
from .security import SECURITY_HEADERS, extract_client_ip, hash_ip, parse_bearer_token

log = logging.getLogger("zfc.planner")

WAIT_SEC = 25.0
WAIT_STEP_SEC = 1.0
WAITS_PER_KEY = 3
SYNC_PER_MIN = 120
LINK_PROBLEMS = {
    "unknown": (404, "Такой ссылки нет. Проверьте, что она вставлена целиком"),
    "used": (410, "Эта ссылка уже использована. Попросите новую"),
    "expired": (410, "Ссылка устарела. Попросите новую"),
}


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
    plans = PlanStore(db)
    releases = Releases(cfg.releases_dir or cfg.db_path.parent / "releases")
    limiter = LimitManager(db, cfg)
    recent: dict[str, deque[float]] = defaultdict(deque)
    waiting: dict[str, int] = defaultdict(int)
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
    app.state.plans = plans
    app.state.limiter = limiter
    app.state.agent = agent

    app.add_middleware(BodySizeLimitMiddleware, max_bytes=MAX_BODY_BYTES)
    app.add_middleware(SecurityHeadersMiddleware)

    def auth_failed(ip_h: str, reason: str) -> None:
        ban_sec = db.record_auth_failure(ip_h, cfg.auth_max_failures, cfg.auth_window_sec, cfg.auth_ban_sec, reason)
        if ban_sec > 0:
            raise HTTPException(
                status_code=429,
                detail="Too many failed authentication attempts",
                headers={"Retry-After": str(ban_sec)},
            )

    def allowed_ip(request: Request) -> str:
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
        return ip_h

    def require_active_key(request: Request) -> dict[str, Any]:
        ip_h = allowed_ip(request)
        raw_key = parse_bearer_token(request.headers.get("authorization"))
        if raw_key is None:
            auth_failed(ip_h, "invalid_bearer")
            raise HTTPException(status_code=401, detail="Invalid or missing API key")

        row = db.lookup_key(cfg.key_pepper, raw_key)
        if row is None or row["status"] == "revoked":
            reason = "revoked_key" if row is not None else "unknown_key"
            auth_failed(ip_h, reason)
            raise HTTPException(status_code=401, detail="Invalid or missing API key")

        if row["status"] == "pending":
            raise HTTPException(status_code=403, detail="API key is pending approval")

        return {"row": row, "ip_hash": ip_h}

    def require_person(auth: dict[str, Any] = Depends(require_active_key)) -> dict[str, Any]:
        hits = recent[auth["row"]["id"]]
        now = time.monotonic()
        while hits and now - hits[0] > 60:
            hits.popleft()
        if len(hits) >= SYNC_PER_MIN:
            raise HTTPException(status_code=429, detail="Слишком много запросов, подождите минуту", headers={"Retry-After": "60"})
        hits.append(now)
        return {**auth, "person": plans.person_for_key(auth["row"])}

    @app.get("/link", response_class=HTMLResponse)
    def link_page() -> HTMLResponse:
        html, policy = render_link_page()
        return HTMLResponse(html, headers={"Content-Security-Policy": policy})

    @app.post("/v1/pair", response_model=PairResponse)
    def pair(body: PairRequest, request: Request) -> PairResponse:
        ip_h = allowed_ip(request)
        try:
            key, person = plans.redeem_link(cfg.key_pepper, body.token, body.device)
        except LinkError as exc:
            reason = str(exc)
            if reason == "unknown":
                auth_failed(ip_h, "unknown_link")
            status_code, detail = LINK_PROBLEMS[reason]
            raise HTTPException(status_code=status_code, detail=detail) from None
        return PairResponse(key=key, person_id=person["id"], name=person["name"], role=person["role"])

    @app.post("/v1/unpair")
    def unpair(auth: dict[str, Any] = Depends(require_active_key)) -> dict[str, bool]:
        return {"ok": db.revoke_key(auth["row"]["id"])}

    @app.post("/v1/sync")
    def sync(body: SyncRequest, auth: dict[str, Any] = Depends(require_person)) -> dict[str, Any]:
        person = auth["person"]
        plans.touch_device(auth["row"]["id"], body.timezone, person["id"])
        result = plans.sync(person["id"], body.since, [change.model_dump() for change in body.changes])
        return {"person_id": person["id"], "name": person["name"], **result}

    @app.get("/v1/changes")
    async def changes(request: Request, since: int = 0, auth: dict[str, Any] = Depends(require_person)) -> dict[str, int]:
        person_id, key_id = auth["person"]["id"], auth["row"]["id"]
        if waiting[key_id] >= WAITS_PER_KEY:
            raise HTTPException(status_code=429, detail="Слишком много ожиданий", headers={"Retry-After": "30"})
        waiting[key_id] += 1
        try:
            until = time.monotonic() + WAIT_SEC
            while True:
                rev = await asyncio.to_thread(plans.rev, person_id)
                if rev != since or time.monotonic() >= until or await request.is_disconnected():
                    return {"rev": rev}
                await asyncio.sleep(WAIT_STEP_SEC)
        finally:
            waiting[key_id] -= 1

    @app.post("/v1/edits/{edit_id}/undo")
    def undo(edit_id: str, auth: dict[str, Any] = Depends(require_person)) -> dict[str, Any]:
        try:
            return plans.undo(auth["person"]["id"], edit_id[:40])
        except PlanError as exc:
            raise HTTPException(status_code=409, detail=str(exc)) from None

    @app.get("/v1/app/latest")
    def app_latest() -> dict[str, Any]:
        release = releases.latest()
        if release is None:
            raise HTTPException(status_code=404, detail="Обновлений пока нет")
        return release

    @app.api_route("/v1/app/files/{name}", methods=["GET", "HEAD"])
    def app_file(name: str) -> FileResponse:
        path = releases.file(name)
        if path is None:
            raise HTTPException(status_code=404, detail="Такого файла нет")
        return FileResponse(path, media_type=MEDIA_TYPES[path.suffix], filename=path.name)

    @app.api_route("/v1/app/get/{platform}", methods=["GET", "HEAD"])
    def app_get(platform: str) -> RedirectResponse:
        name = releases.file_for(platform) if platform in PLATFORMS else None
        if name is None:
            raise HTTPException(status_code=404, detail="Для этой системы файла нет")
        return RedirectResponse(f"../files/{name}", status_code=302)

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
        person = plans.person_for_key(row)
        following = (dt_date.fromisoformat(body.date) + timedelta(days=1)).isoformat()
        body._upcoming = [
            {"date": day, "id": b["id"], "title": b["title"], "start_min": b["start_min"], "end_min": b["end_min"], "done": b["done"]}
            for day, blocks in plans.days(person["id"], following, 7).items()
            for b in blocks
        ][:60]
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
