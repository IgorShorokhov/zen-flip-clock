from __future__ import annotations

import os
import sqlite3
import time
from contextlib import contextmanager
from datetime import datetime, timezone
from pathlib import Path
from typing import Iterator

from .config import ROLE_DEFAULTS, RoleLimits
from .security import generate_api_key, hash_api_key, sanitize_audit_detail, verify_digest

SCHEMA_SQL = """
CREATE TABLE IF NOT EXISTS api_keys (
    id TEXT PRIMARY KEY,
    key_hash TEXT UNIQUE NOT NULL,
    key_prefix TEXT NOT NULL,
    label TEXT NOT NULL,
    role TEXT NOT NULL CHECK(role IN ('owner', 'friend')),
    status TEXT NOT NULL CHECK(status IN ('pending', 'active', 'revoked')),
    created_at INTEGER NOT NULL,
    approved_at INTEGER,
    revoked_at INTEGER,
    last_used_at INTEGER,
    req_min_limit INTEGER,
    req_hr_limit INTEGER,
    req_day_limit INTEGER,
    tokens_day_limit INTEGER,
    budget_usd_day REAL,
    max_concurrent INTEGER
);

CREATE TABLE IF NOT EXISTS usage_events (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    key_id TEXT NOT NULL REFERENCES api_keys(id) ON DELETE CASCADE,
    ts INTEGER NOT NULL,
    day_utc TEXT NOT NULL,
    endpoint TEXT NOT NULL,
    status TEXT NOT NULL CHECK(status IN ('ok', 'error', 'rejected')),
    model TEXT,
    fallback_used INTEGER NOT NULL DEFAULT 0,
    tokens_in INTEGER NOT NULL DEFAULT 0,
    tokens_out INTEGER NOT NULL DEFAULT 0,
    tokens_total INTEGER NOT NULL DEFAULT 0,
    cost_usd REAL NOT NULL DEFAULT 0.0,
    latency_ms INTEGER
);

CREATE INDEX IF NOT EXISTS idx_usage_key_ts ON usage_events(key_id, ts);
CREATE INDEX IF NOT EXISTS idx_usage_day_status ON usage_events(day_utc, status);

CREATE TABLE IF NOT EXISTS inflight (
    reservation_id TEXT PRIMARY KEY,
    key_id TEXT NOT NULL REFERENCES api_keys(id) ON DELETE CASCADE,
    started_at INTEGER NOT NULL,
    expires_at INTEGER NOT NULL,
    reserved_tokens INTEGER NOT NULL,
    reserved_cost_usd REAL NOT NULL,
    day_utc TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_inflight_expires ON inflight(expires_at);
CREATE INDEX IF NOT EXISTS idx_inflight_key ON inflight(key_id);

CREATE TABLE IF NOT EXISTS auth_failures (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    ip_hash TEXT NOT NULL,
    ts INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_auth_failures_ip_ts ON auth_failures(ip_hash, ts);

CREATE TABLE IF NOT EXISTS ip_bans (
    ip_hash TEXT PRIMARY KEY,
    banned_until INTEGER NOT NULL,
    reason TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS audit_log (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    ts INTEGER NOT NULL,
    action TEXT NOT NULL,
    key_id TEXT,
    ip_hash TEXT,
    detail TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_audit_ts ON audit_log(ts);
"""


def utc_day(ts: int | None = None) -> str:
    value = int(time.time()) if ts is None else ts
    return datetime.fromtimestamp(value, tz=timezone.utc).strftime("%Y-%m-%d")


def effective_limits(row: sqlite3.Row, defaults: dict[str, RoleLimits] | None = None) -> RoleLimits:
    table = defaults or ROLE_DEFAULTS
    base = table[row["role"]]
    return RoleLimits(
        req_min=row["req_min_limit"] if row["req_min_limit"] is not None else base.req_min,
        req_hr=row["req_hr_limit"] if row["req_hr_limit"] is not None else base.req_hr,
        req_day=row["req_day_limit"] if row["req_day_limit"] is not None else base.req_day,
        tokens_day=row["tokens_day_limit"] if row["tokens_day_limit"] is not None else base.tokens_day,
        budget_usd_day=row["budget_usd_day"] if row["budget_usd_day"] is not None else base.budget_usd_day,
        max_concurrent=row["max_concurrent"] if row["max_concurrent"] is not None else base.max_concurrent,
    )


def _chmod_safe(path: Path, mode: int) -> None:
    try:
        if path.exists():
            os.chmod(path, mode)
    except OSError:
        pass


class Database:
    def __init__(self, path: Path) -> None:
        self.path = path
        self.init_db()

    def _prepare_dir(self) -> None:
        parent = self.path.parent
        missing: list[Path] = []
        probe = parent
        while not probe.exists():
            missing.append(probe)
            probe = probe.parent
        for part in reversed(missing):
            part.mkdir(exist_ok=True)
            _chmod_safe(part, 0o700)

    def connect(self) -> sqlite3.Connection:
        self._prepare_dir()
        conn = sqlite3.connect(str(self.path), timeout=10.0, isolation_level=None)
        conn.row_factory = sqlite3.Row
        conn.execute("PRAGMA journal_mode=WAL")
        conn.execute("PRAGMA synchronous=FULL")
        conn.execute("PRAGMA foreign_keys=ON")
        conn.execute("PRAGMA busy_timeout=5000")
        return conn

    def init_db(self) -> None:
        self._prepare_dir()
        conn = self.connect()
        try:
            conn.executescript(SCHEMA_SQL)
        finally:
            conn.close()
        _chmod_safe(self.path, 0o600)
        _chmod_safe(Path(str(self.path) + "-wal"), 0o600)
        _chmod_safe(Path(str(self.path) + "-shm"), 0o600)

    @contextmanager
    def transaction(self) -> Iterator[sqlite3.Connection]:
        conn = self.connect()
        try:
            conn.execute("BEGIN IMMEDIATE")
            yield conn
            conn.execute("COMMIT")
        except Exception:
            if conn.in_transaction:
                conn.execute("ROLLBACK")
            raise
        finally:
            conn.close()

    def write_audit(
        self,
        conn: sqlite3.Connection,
        action: str,
        detail: str,
        key_id: str | None = None,
        ip_hash: str | None = None,
        ts: int | None = None,
    ) -> None:
        now = int(time.time()) if ts is None else ts
        conn.execute(
            "INSERT INTO audit_log(ts, action, key_id, ip_hash, detail) VALUES (?, ?, ?, ?, ?)",
            (now, action[:64], key_id, ip_hash, sanitize_audit_detail(detail)),
        )

    def create_key(
        self,
        pepper: str,
        label: str,
        role: str = "friend",
        active: bool = False,
        now: int | None = None,
    ) -> tuple[str, str, str]:
        if role not in ("owner", "friend"):
            raise ValueError("Role must be 'owner' or 'friend'")
        clean_label = sanitize_audit_detail(label, max_len=64)
        if not clean_label:
            raise ValueError("Label must not be empty")
        ts = int(time.time()) if now is None else now
        key_id, raw_key, prefix = generate_api_key()
        key_hash = hash_api_key(pepper, raw_key)
        status = "active" if active else "pending"
        approved_at = ts if active else None
        with self.transaction() as conn:
            conn.execute(
                """
                INSERT INTO api_keys(id, key_hash, key_prefix, label, role, status, created_at, approved_at)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                """,
                (key_id, key_hash, prefix, clean_label, role, status, ts, approved_at),
            )
            self.write_audit(conn, "key.create", f"role={role} status={status} prefix={prefix}", key_id=key_id, ts=ts)
        return key_id, raw_key, prefix

    def lookup_key(self, pepper: str, raw_key: str) -> sqlite3.Row | None:
        candidate = hash_api_key(pepper, raw_key)
        conn = self.connect()
        try:
            row = conn.execute("SELECT * FROM api_keys WHERE key_hash = ?", (candidate,)).fetchone()
        finally:
            conn.close()
        if row is None:
            return None
        if not verify_digest(row["key_hash"], candidate):
            return None
        return row

    def approve_key(self, key_id: str, now: int | None = None) -> bool:
        ts = int(time.time()) if now is None else now
        with self.transaction() as conn:
            row = conn.execute("SELECT status FROM api_keys WHERE id = ?", (key_id,)).fetchone()
            if row is None or row["status"] == "revoked":
                return False
            conn.execute(
                "UPDATE api_keys SET status = 'active', approved_at = ? WHERE id = ?",
                (ts, key_id),
            )
            self.write_audit(conn, "key.approve", "approved", key_id=key_id, ts=ts)
            return True

    def revoke_key(self, key_id: str, now: int | None = None) -> bool:
        ts = int(time.time()) if now is None else now
        with self.transaction() as conn:
            row = conn.execute("SELECT status FROM api_keys WHERE id = ?", (key_id,)).fetchone()
            if row is None:
                return False
            conn.execute(
                "UPDATE api_keys SET status = 'revoked', revoked_at = ? WHERE id = ?",
                (ts, key_id),
            )
            conn.execute("DELETE FROM inflight WHERE key_id = ?", (key_id,))
            self.write_audit(conn, "key.revoke", "revoked", key_id=key_id, ts=ts)
            return True

    def set_key_limits(
        self,
        key_id: str,
        req_min: int | None = None,
        req_hr: int | None = None,
        req_day: int | None = None,
        tokens_day: int | None = None,
        budget_usd_day: float | None = None,
        max_concurrent: int | None = None,
    ) -> bool:
        updates: dict[str, int | float] = {}
        if req_min is not None:
            updates["req_min_limit"] = max(1, int(req_min))
        if req_hr is not None:
            updates["req_hr_limit"] = max(1, int(req_hr))
        if req_day is not None:
            updates["req_day_limit"] = max(1, int(req_day))
        if tokens_day is not None:
            updates["tokens_day_limit"] = max(1, int(tokens_day))
        if budget_usd_day is not None:
            updates["budget_usd_day"] = max(0.0, float(budget_usd_day))
        if max_concurrent is not None:
            updates["max_concurrent"] = max(1, int(max_concurrent))
        if not updates:
            return False
        cols = ", ".join(f"{col} = ?" for col in updates)
        params = list(updates.values()) + [key_id]
        with self.transaction() as conn:
            cur = conn.execute(f"UPDATE api_keys SET {cols} WHERE id = ?", params)
            if cur.rowcount == 0:
                return False
            summary = " ".join(f"{k}={v}" for k, v in updates.items())
            self.write_audit(conn, "key.limits", summary, key_id=key_id)
            return True

    def list_keys(self) -> list[sqlite3.Row]:
        conn = self.connect()
        try:
            return conn.execute("SELECT * FROM api_keys ORDER BY created_at DESC").fetchall()
        finally:
            conn.close()

    def get_key_usage_today(self, key_id: str, now: int | None = None) -> dict[str, int | float]:
        ts = int(time.time()) if now is None else now
        day = utc_day(ts)
        conn = self.connect()
        try:
            row = conn.execute(
                """
                SELECT
                    COUNT(CASE WHEN status = 'ok' THEN 1 END) AS requests_today,
                    COALESCE(SUM(CASE WHEN status = 'ok' THEN tokens_total ELSE 0 END), 0) AS tokens_today,
                    COALESCE(SUM(CASE WHEN status = 'ok' THEN cost_usd ELSE 0.0 END), 0.0) AS cost_today
                FROM usage_events
                WHERE key_id = ? AND day_utc = ?
                """,
                (key_id, day),
            ).fetchone()
            return {
                "requests_today": int(row["requests_today"]),
                "tokens_today": int(row["tokens_today"]),
                "cost_today": float(row["cost_today"]),
            }
        finally:
            conn.close()

    def is_ip_banned(self, ip_hash: str, now: int | None = None) -> int:
        ts = int(time.time()) if now is None else now
        conn = self.connect()
        try:
            row = conn.execute("SELECT banned_until FROM ip_bans WHERE ip_hash = ?", (ip_hash,)).fetchone()
        finally:
            conn.close()
        if row is None or row["banned_until"] <= ts:
            return 0
        return int(row["banned_until"] - ts)

    def record_auth_failure(
        self,
        ip_hash: str,
        max_failures: int,
        window_sec: int,
        ban_sec: int,
        reason: str,
        now: int | None = None,
    ) -> int:
        ts = int(time.time()) if now is None else now
        with self.transaction() as conn:
            conn.execute("DELETE FROM auth_failures WHERE ts < ?", (ts - max(window_sec * 4, 86400),))
            conn.execute("DELETE FROM ip_bans WHERE banned_until <= ?", (ts,))
            conn.execute("INSERT INTO auth_failures(ip_hash, ts) VALUES (?, ?)", (ip_hash, ts))
            count = conn.execute(
                "SELECT COUNT(*) FROM auth_failures WHERE ip_hash = ? AND ts >= ?",
                (ip_hash, ts - window_sec),
            ).fetchone()[0]
            if count >= max_failures:
                banned_until = ts + ban_sec
                conn.execute(
                    """
                    INSERT INTO ip_bans(ip_hash, banned_until, reason) VALUES (?, ?, ?)
                    ON CONFLICT(ip_hash) DO UPDATE SET banned_until = excluded.banned_until, reason = excluded.reason
                    """,
                    (ip_hash, banned_until, sanitize_audit_detail(reason, 64)),
                )
                self.write_audit(conn, "auth.ip_ban", f"failures={count} ban_sec={ban_sec}", ip_hash=ip_hash, ts=ts)
                return ban_sec
            self.write_audit(conn, "auth.failure", reason, ip_hash=ip_hash, ts=ts)
            return 0

    def stats(self, now: int | None = None) -> dict[str, int | float]:
        ts = int(time.time()) if now is None else now
        day = utc_day(ts)
        conn = self.connect()
        try:
            keys_row = conn.execute(
                """
                SELECT
                    COUNT(*) AS total,
                    COUNT(CASE WHEN status = 'active' THEN 1 END) AS active,
                    COUNT(CASE WHEN status = 'pending' THEN 1 END) AS pending,
                    COUNT(CASE WHEN status = 'revoked' THEN 1 END) AS revoked
                FROM api_keys
                """
            ).fetchone()
            usage_row = conn.execute(
                """
                SELECT
                    COUNT(CASE WHEN status = 'ok' THEN 1 END) AS req_ok,
                    COUNT(CASE WHEN status = 'error' THEN 1 END) AS req_error,
                    COUNT(CASE WHEN fallback_used = 1 THEN 1 END) AS fallback_count,
                    COALESCE(SUM(CASE WHEN status = 'ok' THEN tokens_total ELSE 0 END), 0) AS tokens_today,
                    COALESCE(SUM(CASE WHEN status = 'ok' THEN cost_usd ELSE 0.0 END), 0.0) AS cost_today
                FROM usage_events
                WHERE day_utc = ?
                """,
                (day,),
            ).fetchone()
            inflight_count = conn.execute(
                "SELECT COUNT(*) FROM inflight WHERE expires_at > ?",
                (ts,),
            ).fetchone()[0]
            active_bans = conn.execute(
                "SELECT COUNT(*) FROM ip_bans WHERE banned_until > ?",
                (ts,),
            ).fetchone()[0]
            return {
                "day_utc": day,
                "keys_total": int(keys_row["total"]),
                "keys_active": int(keys_row["active"]),
                "keys_pending": int(keys_row["pending"]),
                "keys_revoked": int(keys_row["revoked"]),
                "requests_ok_today": int(usage_row["req_ok"]),
                "requests_error_today": int(usage_row["req_error"]),
                "fallback_today": int(usage_row["fallback_count"]),
                "tokens_today": int(usage_row["tokens_today"]),
                "cost_usd_today": round(float(usage_row["cost_today"]), 6),
                "inflight": int(inflight_count),
                "active_ip_bans": int(active_bans),
            }
        finally:
            conn.close()

    def recent_audit(self, limit: int = 20) -> list[sqlite3.Row]:
        safe_limit = max(1, min(200, int(limit)))
        conn = self.connect()
        try:
            return conn.execute(
                "SELECT * FROM audit_log ORDER BY id DESC LIMIT ?",
                (safe_limit,),
            ).fetchall()
        finally:
            conn.close()
