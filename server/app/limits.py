from __future__ import annotations

import math
import secrets
import time
from dataclasses import dataclass

from .config import CHARS_PER_TOKEN, INFLIGHT_TTL_SEC, ModelPrice, RESERVED_OUTPUT_TOKENS, RoleLimits, Settings
from .db import Database, effective_limits, utc_day


def estimate_tokens(text: str) -> int:
    if not text:
        return 0
    return max(1, math.ceil(len(text) / CHARS_PER_TOKEN))


def compute_cost_usd(
    tokens_in: int,
    tokens_out: int,
    model: str,
    pricing: dict[str, ModelPrice],
) -> float:
    rate = pricing.get(model)
    if rate is None:
        rate = ModelPrice(input_per_1m=3.00, output_per_1m=15.00)
    cost = (max(0, tokens_in) * rate.input_per_1m + max(0, tokens_out) * rate.output_per_1m) / 1_000_000.0
    return round(cost, 8)


def max_price_per_token(pricing: dict[str, ModelPrice]) -> ModelPrice:
    if not pricing:
        return ModelPrice(input_per_1m=3.00, output_per_1m=15.00)
    return ModelPrice(
        input_per_1m=max(p.input_per_1m for p in pricing.values()),
        output_per_1m=max(p.output_per_1m for p in pricing.values()),
    )


class LimitExceeded(Exception):
    def __init__(self, code: str, message: str, retry_after: int = 60) -> None:
        super().__init__(message)
        self.code = code
        self.message = message
        self.retry_after = max(1, int(retry_after))


@dataclass(frozen=True)
class Reservation:
    reservation_id: str
    key_id: str
    day_utc: str
    started_at: int
    limits: RoleLimits
    reserved_tokens: int
    reserved_cost_usd: float


class LimitManager:
    def __init__(self, db: Database, settings: Settings) -> None:
        self.db = db
        self.settings = settings

    def reserve_plan(
        self,
        key_id: str,
        estimated_input_tokens: int,
        now: int | None = None,
    ) -> Reservation:
        ts = int(time.time()) if now is None else now
        day = utc_day(ts)
        reserved_tokens = max(1, estimated_input_tokens) + RESERVED_OUTPUT_TOKENS
        worst = max_price_per_token(self.settings.model_pricing)
        reserved_cost = round(
            (max(1, estimated_input_tokens) * worst.input_per_1m + RESERVED_OUTPUT_TOKENS * worst.output_per_1m)
            / 1_000_000.0,
            8,
        )
        res_id = "res_" + secrets.token_hex(12)

        with self.db.transaction() as conn:
            conn.execute("DELETE FROM inflight WHERE expires_at <= ?", (ts,))

            key_row = conn.execute("SELECT * FROM api_keys WHERE id = ?", (key_id,)).fetchone()
            if key_row is None or key_row["status"] != "active":
                raise LimitExceeded("key_inactive", "API key is not active", retry_after=60)

            limits = effective_limits(key_row, self.settings.role_defaults)

            global_inflight_row = conn.execute(
                """
                SELECT
                    COUNT(*) AS cnt,
                    COALESCE(SUM(CASE WHEN day_utc = ? THEN reserved_cost_usd ELSE 0.0 END), 0.0) AS cost_res
                FROM inflight
                """,
                (day,),
            ).fetchone()
            if int(global_inflight_row["cnt"]) >= self.settings.global_max_concurrent:
                raise LimitExceeded(
                    "global_concurrency",
                    "Server is busy, please try again shortly",
                    retry_after=5,
                )

            key_inflight_row = conn.execute(
                """
                SELECT
                    COUNT(*) AS cnt,
                    COALESCE(SUM(CASE WHEN day_utc = ? THEN 1 ELSE 0 END), 0) AS cnt_today,
                    COALESCE(SUM(CASE WHEN day_utc = ? THEN reserved_tokens ELSE 0 END), 0) AS tokens_res,
                    COALESCE(SUM(CASE WHEN day_utc = ? THEN reserved_cost_usd ELSE 0.0 END), 0.0) AS cost_res
                FROM inflight
                WHERE key_id = ?
                """,
                (day, day, day, key_id),
            ).fetchone()
            key_inflight_cnt = int(key_inflight_row["cnt"])
            if key_inflight_cnt >= limits.max_concurrent:
                raise LimitExceeded(
                    "key_concurrency",
                    "Too many concurrent requests for this key",
                    retry_after=5,
                )

            req_min_used = conn.execute(
                "SELECT COUNT(*) FROM usage_events WHERE key_id = ? AND ts >= ? AND status IN ('ok', 'error')",
                (key_id, ts - 60),
            ).fetchone()[0]
            if int(req_min_used) + key_inflight_cnt >= limits.req_min:
                raise LimitExceeded("rate_min", "Per-minute request limit exceeded", retry_after=60)

            req_hr_used = conn.execute(
                "SELECT COUNT(*) FROM usage_events WHERE key_id = ? AND ts >= ? AND status IN ('ok', 'error')",
                (key_id, ts - 3600),
            ).fetchone()[0]
            if int(req_hr_used) + key_inflight_cnt >= limits.req_hr:
                raise LimitExceeded("rate_hr", "Hourly request limit exceeded", retry_after=300)

            day_row = conn.execute(
                """
                SELECT
                    COUNT(CASE WHEN status = 'ok' THEN 1 END) AS req_day,
                    COALESCE(SUM(CASE WHEN status = 'ok' THEN tokens_total ELSE 0 END), 0) AS tokens_day,
                    COALESCE(SUM(CASE WHEN status = 'ok' THEN cost_usd ELSE 0.0 END), 0.0) AS cost_day
                FROM usage_events
                WHERE key_id = ? AND day_utc = ?
                """,
                (key_id, day),
            ).fetchone()

            if int(day_row["req_day"]) + int(key_inflight_row["cnt_today"]) >= limits.req_day:
                raise LimitExceeded("quota_req_day", "Daily request limit exceeded", retry_after=3600)

            if int(day_row["tokens_day"]) + int(key_inflight_row["tokens_res"]) + reserved_tokens > limits.tokens_day:
                raise LimitExceeded("quota_tokens_day", "Daily token limit exceeded", retry_after=3600)

            if (
                float(day_row["cost_day"]) + float(key_inflight_row["cost_res"]) + reserved_cost
                > limits.budget_usd_day + 1e-9
            ):
                raise LimitExceeded("quota_budget_day", "Daily budget limit exceeded", retry_after=3600)

            global_cost_used = conn.execute(
                "SELECT COALESCE(SUM(cost_usd), 0.0) FROM usage_events WHERE day_utc = ? AND status = 'ok'",
                (day,),
            ).fetchone()[0]
            if (
                float(global_cost_used) + float(global_inflight_row["cost_res"]) + reserved_cost
                > self.settings.global_budget_usd_day + 1e-9
            ):
                raise LimitExceeded("global_budget_day", "Daily service budget reached", retry_after=3600)

            conn.execute(
                """
                INSERT INTO inflight(reservation_id, key_id, started_at, expires_at, reserved_tokens, reserved_cost_usd, day_utc)
                VALUES (?, ?, ?, ?, ?, ?, ?)
                """,
                (res_id, key_id, ts, ts + INFLIGHT_TTL_SEC, reserved_tokens, reserved_cost, day),
            )

        return Reservation(
            reservation_id=res_id,
            key_id=key_id,
            day_utc=day,
            started_at=ts,
            limits=limits,
            reserved_tokens=reserved_tokens,
            reserved_cost_usd=reserved_cost,
        )

    def finalize(
        self,
        reservation: Reservation,
        ok: bool,
        model: str | None = None,
        fallback_used: bool = False,
        tokens_in: int = 0,
        tokens_out: int = 0,
        latency_ms: int = 0,
        now: int | None = None,
    ) -> dict[str, int]:
        ts = int(time.time()) if now is None else now
        safe_in = max(0, int(tokens_in)) if ok else 0
        safe_out = max(0, int(tokens_out)) if ok else 0
        total = safe_in + safe_out
        cost = (
            compute_cost_usd(safe_in, safe_out, model or self.settings.default_model, self.settings.model_pricing)
            if ok
            else 0.0
        )
        status = "ok" if ok else "error"

        with self.db.transaction() as conn:
            conn.execute("DELETE FROM inflight WHERE reservation_id = ?", (reservation.reservation_id,))
            conn.execute(
                """
                INSERT INTO usage_events(
                    key_id, ts, day_utc, endpoint, status, model, fallback_used,
                    tokens_in, tokens_out, tokens_total, cost_usd, latency_ms
                ) VALUES (?, ?, ?, 'plan', ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                (
                    reservation.key_id,
                    ts,
                    reservation.day_utc,
                    status,
                    model,
                    1 if fallback_used else 0,
                    safe_in,
                    safe_out,
                    total,
                    cost,
                    max(0, int(latency_ms)),
                ),
            )
            conn.execute("UPDATE api_keys SET last_used_at = ? WHERE id = ?", (ts, reservation.key_id))
            row = conn.execute(
                """
                SELECT
                    COUNT(CASE WHEN status = 'ok' THEN 1 END) AS requests_today,
                    COALESCE(SUM(CASE WHEN status = 'ok' THEN tokens_total ELSE 0 END), 0) AS tokens_today
                FROM usage_events
                WHERE key_id = ? AND day_utc = ?
                """,
                (reservation.key_id, reservation.day_utc),
            ).fetchone()
            return {
                "requests_today": int(row["requests_today"]),
                "requests_limit_day": reservation.limits.req_day,
                "tokens_today": int(row["tokens_today"]),
                "tokens_limit_day": reservation.limits.tokens_day,
            }
