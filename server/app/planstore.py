from __future__ import annotations

import hashlib
import json
import re
import secrets
import sqlite3
import time
from contextlib import contextmanager
from datetime import date as dt_date
from datetime import datetime, timedelta, timezone
from typing import Any, Iterator
from zoneinfo import ZoneInfo

from .categories import clean_category
from .db import Database
from .security import generate_api_key, hash_api_key, sanitize_text

LINK_PREFIX = "zfl_"
LINK_RE = re.compile(r"^zfl_[A-Za-z0-9_-]{32}$")
ID_RE = re.compile(r"^[A-Za-z0-9_-]{1,64}$")
DAY_RE = re.compile(r"^\d{4}-\d{2}-\d{2}$")
LINK_TTL_SEC = 24 * 3600
MAX_ITEMS = 4000
PAGE = 200
EDITS_SHOWN = 10
TOMBSTONE_DAYS = 180
DEFAULT_TZ = "Europe/Moscow"

SCHEMA = """
CREATE TABLE IF NOT EXISTS people (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    role TEXT NOT NULL CHECK(role IN ('owner', 'friend')),
    tz TEXT NOT NULL DEFAULT 'Europe/Moscow',
    rev INTEGER NOT NULL DEFAULT 0,
    created_at INTEGER NOT NULL
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_people_owner ON people(role) WHERE role = 'owner';
CREATE UNIQUE INDEX IF NOT EXISTS idx_people_name ON people(name);

CREATE TABLE IF NOT EXISTS pair_links (
    id TEXT PRIMARY KEY,
    token_hash TEXT UNIQUE NOT NULL,
    person_id TEXT NOT NULL REFERENCES people(id) ON DELETE CASCADE,
    created_at INTEGER NOT NULL,
    expires_at INTEGER NOT NULL,
    used_at INTEGER,
    key_id TEXT
);

CREATE TABLE IF NOT EXISTS plan_items (
    person_id TEXT NOT NULL REFERENCES people(id) ON DELETE CASCADE,
    kind TEXT NOT NULL CHECK(kind IN ('block', 'task')),
    id TEXT NOT NULL,
    day TEXT NOT NULL DEFAULT '',
    data TEXT NOT NULL,
    deleted INTEGER NOT NULL DEFAULT 0,
    updated_ms INTEGER NOT NULL,
    rev INTEGER NOT NULL,
    PRIMARY KEY (person_id, kind, id)
);

CREATE INDEX IF NOT EXISTS idx_plan_rev ON plan_items(person_id, rev);
CREATE INDEX IF NOT EXISTS idx_plan_day ON plan_items(person_id, day);

CREATE TABLE IF NOT EXISTS plan_edits (
    seq INTEGER PRIMARY KEY AUTOINCREMENT,
    id TEXT UNIQUE NOT NULL,
    person_id TEXT NOT NULL REFERENCES people(id) ON DELETE CASCADE,
    ts INTEGER NOT NULL,
    summary TEXT NOT NULL,
    changes TEXT NOT NULL,
    undone_at INTEGER
);

CREATE INDEX IF NOT EXISTS idx_edits_person ON plan_edits(person_id, seq);

CREATE TABLE IF NOT EXISTS meta (
    name TEXT PRIMARY KEY,
    value TEXT NOT NULL
);
"""


class PlanError(ValueError):
    pass


class LinkError(PlanError):
    pass


def now_ms() -> int:
    return time.time_ns() // 1_000_000


def new_id() -> str:
    return secrets.token_hex(6)


def hash_link(token: str) -> str:
    return hashlib.sha256(("link:" + token).encode("ascii")).hexdigest()


def clean_day(value: Any) -> str:
    if not isinstance(value, str) or not DAY_RE.fullmatch(value):
        raise PlanError("Нужна дата вида ГГГГ-ММ-ДД")
    try:
        dt_date.fromisoformat(value)
    except ValueError:
        raise PlanError(f"Нет такой даты: {value}") from None
    return value


def _int(value: Any, low: int, high: int, what: str) -> int:
    if isinstance(value, bool) or not isinstance(value, (int, float)) or value != int(value):
        raise PlanError(f"{what}: нужно целое число")
    number = int(value)
    if not low <= number <= high:
        raise PlanError(f"{what}: допустимо от {low} до {high}")
    return number


def _title(value: Any) -> str:
    title = sanitize_text(value, 160) if isinstance(value, str) else ""
    if not title:
        raise PlanError("У дела нет названия")
    return title


def clean_block(data: dict[str, Any]) -> dict[str, Any]:
    start = _int(data.get("start_min"), 0, 1439, "Начало")
    end = _int(data.get("end_min"), 1, 1440, "Конец")
    if end <= start:
        raise PlanError("Конец должен быть позже начала")
    notes = data.get("notes")
    return {
        "title": _title(data.get("title")),
        "start_min": start,
        "end_min": end,
        "category": clean_category(data.get("category")),
        "done": bool(data.get("done", False)),
        "notes": sanitize_text(notes, 1000) if isinstance(notes, str) else "",
    }


def clean_task(data: dict[str, Any]) -> dict[str, Any]:
    due = data.get("due_date") or ""
    return {
        "title": _title(data.get("title")),
        "done": bool(data.get("done", False)),
        "priority": _int(data.get("priority", 2), 1, 3, "Важность"),
        "due_date": clean_day(due) if due else "",
        "est_min": _int(data.get("est_min", 30), 0, 480, "Длительность"),
    }


CLEAN = {"block": clean_block, "task": clean_task}


def clean_account(value: Any) -> str:
    text = str(value or "").strip().lower()
    if text and not re.fullmatch(r"[^@\s]{1,64}@[^@\s]{1,190}", text):
        raise PlanError("Неверная почта аккаунта")
    return text


def clock(minute: int) -> str:
    return f"{minute // 60:02d}:{minute % 60:02d}"


class PlanStore:
    def __init__(self, db: Database) -> None:
        self.db = db
        conn = db.connect()
        try:
            conn.executescript(SCHEMA)
            columns = {row["name"] for row in conn.execute("PRAGMA table_info(api_keys)")}
            for name in ("person_id", "device"):
                if name not in columns:
                    conn.execute(f"ALTER TABLE api_keys ADD COLUMN {name} TEXT")
            if "account" not in {row["name"] for row in conn.execute("PRAGMA table_info(people)")}:
                conn.execute("ALTER TABLE people ADD COLUMN account TEXT")
            conn.execute("CREATE UNIQUE INDEX IF NOT EXISTS idx_people_account ON people(account) WHERE account IS NOT NULL")
        finally:
            conn.close()

    @contextmanager
    def reading(self) -> Iterator[sqlite3.Connection]:
        conn = self.db.connect()
        try:
            yield conn
        finally:
            conn.close()

    def get_meta(self, name: str) -> str:
        with self.reading() as conn:
            row = conn.execute("SELECT value FROM meta WHERE name = ?", (name,)).fetchone()
        return row["value"] if row else ""

    def set_meta(self, name: str, value: str) -> None:
        with self.db.transaction() as conn:
            conn.execute(
                "INSERT INTO meta(name, value) VALUES (?, ?) ON CONFLICT(name) DO UPDATE SET value = excluded.value",
                (name, value),
            )

    def owner(self) -> sqlite3.Row:
        with self.db.transaction() as conn:
            return self._owner(conn)

    def _owner(self, conn: sqlite3.Connection) -> sqlite3.Row:
        row = conn.execute("SELECT * FROM people WHERE role = 'owner'").fetchone()
        if row is None:
            return self._add_person(conn, "Owner", "owner")
        return row

    def _add_person(self, conn: sqlite3.Connection, name: str, role: str) -> sqlite3.Row:
        person_id = "p_" + new_id()
        conn.execute(
            "INSERT INTO people(id, name, role, tz, created_at) VALUES (?, ?, ?, ?, ?)",
            (person_id, name, role, DEFAULT_TZ, int(time.time())),
        )
        return conn.execute("SELECT * FROM people WHERE id = ?", (person_id,)).fetchone()

    def for_account(self, email: str, owner: bool = False) -> sqlite3.Row:
        account = clean_account(email)
        with self.db.transaction() as conn:
            if owner:
                person = self._owner(conn)
                if person["account"] != account and account:
                    conn.execute("UPDATE people SET account = NULL WHERE account = ? AND id <> ?", (account, person["id"]))
                    conn.execute("UPDATE people SET account = ? WHERE id = ?", (account, person["id"]))
                    person = conn.execute("SELECT * FROM people WHERE id = ?", (person["id"],)).fetchone()
                return person
            if not account:
                raise PlanError("Чат не привязан к аккаунту портала")
            person = conn.execute("SELECT * FROM people WHERE account = ?", (account,)).fetchone()
            if person is not None:
                return person
            base = sanitize_text(account.split("@")[0], 50) or "Друг"
            name, n = base, 2
            while conn.execute("SELECT 1 FROM people WHERE name = ?", (name,)).fetchone():
                name, n = f"{base} {n}", n + 1
            person = self._add_person(conn, name, "friend")
            conn.execute("UPDATE people SET account = ? WHERE id = ?", (account, person["id"]))
            self.db.write_audit(conn, "person.account", f"person={person['id']}")
            return conn.execute("SELECT * FROM people WHERE id = ?", (person["id"],)).fetchone()

    def person(self, person_id: str) -> sqlite3.Row | None:
        with self.reading() as conn:
            return conn.execute("SELECT * FROM people WHERE id = ?", (person_id,)).fetchone()

    def create_link(self, friend: str = "", now: int | None = None, person_id: str = "") -> tuple[str, sqlite3.Row, int]:
        ts = int(time.time()) if now is None else now
        name = sanitize_text(friend, 60)
        token = LINK_PREFIX + secrets.token_urlsafe(24)
        with self.db.transaction() as conn:
            if person_id:
                person = conn.execute("SELECT * FROM people WHERE id = ?", (person_id,)).fetchone()
                if person is None:
                    raise PlanError("Такого человека нет")
            elif name:
                person = conn.execute("SELECT * FROM people WHERE name = ?", (name,)).fetchone()
                if person is None:
                    person = self._add_person(conn, name, "friend")
                elif person["role"] == "owner":
                    raise PlanError("Так зовут владельца, для друга нужно другое имя")
            else:
                person = self._owner(conn)
            conn.execute("DELETE FROM pair_links WHERE expires_at < ?", (ts - 30 * 86400,))
            conn.execute(
                "INSERT INTO pair_links(id, token_hash, person_id, created_at, expires_at) VALUES (?, ?, ?, ?, ?)",
                ("l_" + new_id(), hash_link(token), person["id"], ts, ts + LINK_TTL_SEC),
            )
            self.db.write_audit(conn, "link.create", f"person={person['id']}", ts=ts)
        return token, person, ts + LINK_TTL_SEC

    def redeem_link(self, pepper: str, token: str, device: str, now: int | None = None) -> tuple[str, sqlite3.Row]:
        ts = int(time.time()) if now is None else now
        if not LINK_RE.fullmatch(token):
            raise LinkError("unknown")
        with self.db.transaction() as conn:
            link = conn.execute("SELECT * FROM pair_links WHERE token_hash = ?", (hash_link(token),)).fetchone()
            if link is None:
                raise LinkError("unknown")
            if link["used_at"] is not None:
                raise LinkError("used")
            if link["expires_at"] <= ts:
                raise LinkError("expired")
            person = conn.execute("SELECT * FROM people WHERE id = ?", (link["person_id"],)).fetchone()
            key_id, raw_key, prefix = generate_api_key()
            conn.execute(
                """
                INSERT INTO api_keys(id, key_hash, key_prefix, label, role, status, created_at, approved_at, person_id, device)
                VALUES (?, ?, ?, ?, ?, 'active', ?, ?, ?, ?)
                """,
                (key_id, hash_api_key(pepper, raw_key), prefix, person["name"], person["role"], ts, ts, person["id"],
                 sanitize_text(device, 60) or "Устройство"),
            )
            conn.execute("UPDATE pair_links SET used_at = ?, key_id = ? WHERE id = ?", (ts, key_id, link["id"]))
            self.db.write_audit(conn, "link.use", f"person={person['id']}", key_id=key_id, ts=ts)
        return raw_key, person

    def person_for_key(self, row: sqlite3.Row) -> sqlite3.Row:
        with self.db.transaction() as conn:
            current = conn.execute("SELECT person_id FROM api_keys WHERE id = ?", (row["id"],)).fetchone()
            person = None
            if current and current["person_id"]:
                person = conn.execute("SELECT * FROM people WHERE id = ?", (current["person_id"],)).fetchone()
            if person is None:
                if row["role"] == "owner":
                    person = self._owner(conn)
                else:
                    person = self._add_person(conn, f"{row['label']} {row['id'][-4:]}", "friend")
                conn.execute("UPDATE api_keys SET person_id = ? WHERE id = ?", (person["id"], row["id"]))
            return person

    def devices(self, person_id: str = "") -> list[sqlite3.Row]:
        with self.reading() as conn:
            return conn.execute(
                """
                SELECT k.id, k.device, k.status, k.created_at, k.last_used_at, k.person_id, p.name, p.role, p.account
                FROM api_keys k JOIN people p ON p.id = k.person_id
                WHERE k.status = 'active' AND k.device IS NOT NULL AND (? = '' OR k.person_id = ?)
                ORDER BY p.role DESC, p.name, k.created_at
                """,
                (person_id, person_id),
            ).fetchall()

    def touch_device(self, key_id: str, tz: str, person_id: str) -> None:
        with self.db.transaction() as conn:
            conn.execute("UPDATE api_keys SET last_used_at = ? WHERE id = ?", (int(time.time()), key_id))
            if tz:
                conn.execute("UPDATE people SET tz = ? WHERE id = ? AND tz <> ?", (tz, person_id, tz))

    def rev(self, person_id: str) -> int:
        with self.reading() as conn:
            row = conn.execute("SELECT rev FROM people WHERE id = ?", (person_id,)).fetchone()
        return int(row["rev"]) if row else 0

    @staticmethod
    def _next_rev(conn: sqlite3.Connection, person_id: str) -> int:
        conn.execute("UPDATE people SET rev = rev + 1 WHERE id = ?", (person_id,))
        return int(conn.execute("SELECT rev FROM people WHERE id = ?", (person_id,)).fetchone()["rev"])

    @staticmethod
    def _item(conn: sqlite3.Connection, person_id: str, kind: str, item_id: str) -> sqlite3.Row | None:
        return conn.execute(
            "SELECT * FROM plan_items WHERE person_id = ? AND kind = ? AND id = ?", (person_id, kind, item_id)
        ).fetchone()

    @staticmethod
    def _write(
        conn: sqlite3.Connection, person_id: str, kind: str, item_id: str, day: str, data: dict[str, Any] | None, at_ms: int, rev: int
    ) -> None:
        conn.execute(
            """
            INSERT INTO plan_items(person_id, kind, id, day, data, deleted, updated_ms, rev) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(person_id, kind, id) DO UPDATE SET
                day = excluded.day, data = excluded.data, deleted = excluded.deleted, updated_ms = excluded.updated_ms, rev = excluded.rev
            """,
            (person_id, kind, item_id, day, json.dumps(data or {}, ensure_ascii=False), int(data is None), at_ms, rev),
        )

    def sync(self, person_id: str, since: int, changes: list[dict[str, Any]], at: int | None = None) -> dict[str, Any]:
        received = now_ms() if at is None else at
        refused: list[str] = []
        lost: list[tuple[str, str]] = []
        with self.db.transaction() as conn:
            stored = conn.execute(
                "SELECT COUNT(*) FROM plan_items WHERE person_id = ? AND deleted = 0", (person_id,)
            ).fetchone()[0]
            rev = 0
            for change in changes:
                kind, item_id = change["kind"], change["id"]
                edited = received - change["age_ms"]
                row = self._item(conn, person_id, kind, item_id)
                if row is not None and row["updated_ms"] > edited:
                    lost.append((kind, item_id))
                    continue
                try:
                    data = None if change["data"] is None else CLEAN[kind](change["data"])
                    day = clean_day(change["day"]) if kind == "block" and data is not None else ""
                except PlanError:
                    refused.append(item_id)
                    continue
                if data is None and (row is None or row["deleted"]):
                    continue
                if row is not None and data is not None and not row["deleted"] and row["day"] == day and json.loads(row["data"]) == data:
                    continue
                if row is None or row["deleted"]:
                    if data is not None and stored >= MAX_ITEMS:
                        refused.append(item_id)
                        continue
                    stored += 1
                rev = rev or self._next_rev(conn, person_id)
                self._write(conn, person_id, kind, item_id, day, data, edited, rev)
            conn.execute(
                "DELETE FROM plan_items WHERE person_id = ? AND deleted = 1 AND updated_ms < ?",
                (person_id, received - TOMBSTONE_DAYS * 86_400_000),
            )
            current = int(conn.execute("SELECT rev FROM people WHERE id = ?", (person_id,)).fetchone()["rev"])
            start = since if since <= current else 0
            rows = conn.execute(
                "SELECT * FROM plan_items WHERE person_id = ? AND rev > ? AND (deleted = 0 OR ? > 0) ORDER BY rev, kind, id LIMIT ?",
                (person_id, start, start, PAGE + 1),
            ).fetchall()
            more = len(rows) > PAGE
            if more:
                last = rows[PAGE]["rev"]
                cut = [r for r in rows if r["rev"] < last]
                if cut:
                    rows = cut
                else:
                    rows = conn.execute(
                        "SELECT * FROM plan_items WHERE person_id = ? AND rev = ? AND (deleted = 0 OR ? > 0)",
                        (person_id, last, start),
                    ).fetchall()
                current = rows[-1]["rev"]
            shown = {(r["kind"], r["id"]) for r in rows}
            rows += [self._item(conn, person_id, kind, item_id) for kind, item_id in dict.fromkeys(lost) if (kind, item_id) not in shown]
            edits = conn.execute(
                "SELECT seq, id, ts, summary, undone_at FROM plan_edits WHERE person_id = ? ORDER BY seq DESC LIMIT ?",
                (person_id, EDITS_SHOWN),
            ).fetchall()
        return {
            "rev": current,
            "more": more,
            "refused": refused,
            "items": [
                {"kind": r["kind"], "id": r["id"], "day": r["day"], "data": None if r["deleted"] else json.loads(r["data"])}
                for r in rows
            ],
            "edits": [
                {"seq": e["seq"], "id": e["id"], "ts": e["ts"], "summary": e["summary"], "undone": e["undone_at"] is not None}
                for e in reversed(edits)
            ],
        }

    def today(self, person: sqlite3.Row) -> datetime:
        try:
            zone = ZoneInfo(person["tz"])
        except Exception:
            zone = ZoneInfo(DEFAULT_TZ)
        return datetime.now(timezone.utc).astimezone(zone)

    def days(self, person_id: str, first: str, count: int) -> dict[str, list[dict[str, Any]]]:
        start = dt_date.fromisoformat(clean_day(first))
        wanted = [(start + timedelta(days=i)).isoformat() for i in range(max(1, min(62, count)))]
        out: dict[str, list[dict[str, Any]]] = {day: [] for day in wanted}
        with self.reading() as conn:
            rows = conn.execute(
                "SELECT * FROM plan_items WHERE person_id = ? AND kind = 'block' AND deleted = 0 AND day BETWEEN ? AND ?",
                (person_id, wanted[0], wanted[-1]),
            ).fetchall()
        for row in rows:
            out[row["day"]].append({"id": row["id"], **json.loads(row["data"])})
        for items in out.values():
            items.sort(key=lambda b: (b["start_min"], b["end_min"]))
        return out

    def tasks(self, person_id: str, done: bool = False) -> list[dict[str, Any]]:
        with self.reading() as conn:
            rows = conn.execute(
                "SELECT * FROM plan_items WHERE person_id = ? AND kind = 'task' AND deleted = 0", (person_id,)
            ).fetchall()
        items = [{"id": row["id"], **json.loads(row["data"])} for row in rows]
        items = [t for t in items if done or not t["done"]]
        items.sort(key=lambda t: (t["done"], t["due_date"] or "9999", -t["priority"], t["title"]))
        return items

    def edit(self, person_id: str, operations: list[dict[str, Any]], summary: str = "") -> dict[str, Any]:
        if not operations:
            raise PlanError("Нет ни одной правки")
        lines: list[str] = []
        changes: list[dict[str, Any]] = []
        at = now_ms()
        with self.db.transaction() as conn:
            rev = self._next_rev(conn, person_id)
            for op in operations:
                kind, item_id, day, data, line = self._resolve(conn, person_id, op)
                row = self._item(conn, person_id, kind, item_id)
                before = None
                if row is not None and not row["deleted"]:
                    before = {"day": row["day"], "data": json.loads(row["data"])}
                after = None if data is None else {"day": day, "data": data}
                known = next((c for c in changes if c["kind"] == kind and c["id"] == item_id), None)
                if known is None:
                    changes.append({"kind": kind, "id": item_id, "before": before, "after": after})
                else:
                    known["after"] = after
                self._write(conn, person_id, kind, item_id, day, data, at, rev)
                lines.append(line)
            text = sanitize_text(summary, 300) or "; ".join(lines)[:300]
            edit_id = "e_" + new_id()
            conn.execute(
                "INSERT INTO plan_edits(id, person_id, ts, summary, changes) VALUES (?, ?, ?, ?, ?)",
                (edit_id, person_id, int(time.time()), text, json.dumps(changes, ensure_ascii=False)),
            )
            self.db.write_audit(conn, "plan.edit", f"person={person_id} edit={edit_id} changes={len(changes)}")
        days = sorted({c["after"]["day"] for c in changes if c["kind"] == "block" and c["after"]})
        return {"id": edit_id, "summary": text, "lines": lines, "ids": [c["id"] for c in changes], "days": days}

    def _resolve(
        self, conn: sqlite3.Connection, person_id: str, op: dict[str, Any]
    ) -> tuple[str, str, str, dict[str, Any] | None, str]:
        action = op.get("type")
        verb, _, kind = str(action).partition("_")
        if verb not in ("add", "update", "delete") or kind not in CLEAN:
            raise PlanError(f"Неизвестная правка: {action}")
        fields = {k: v for k, v in op.items() if k not in ("type", "id", "date")}
        if verb == "add":
            item_id = new_id()
            if kind == "block":
                day = clean_day(op.get("date"))
                data = clean_block(fields)
                return kind, item_id, day, data, f"добавлено {self._block_line(day, data)}"
            data = clean_task(fields)
            return kind, item_id, "", data, f"новая задача «{data['title']}»"
        item_id = str(op.get("id") or "")
        row = self._item(conn, person_id, kind, item_id)
        if row is None or row["deleted"]:
            raise PlanError(f"В плане нет записи с id {item_id or '(пусто)'}")
        old = json.loads(row["data"])
        if verb == "delete":
            return kind, item_id, "", None, f"удалено «{old['title']}»"
        merged = {**old, **fields}
        if kind == "task":
            data = clean_task(merged)
            what = "выполнена" if data["done"] and not old["done"] else "изменена"
            return kind, item_id, "", data, f"задача «{data['title']}» {what}"
        if "start_min" in fields and "end_min" not in fields:
            merged["end_min"] = min(1440, merged["start_min"] + old["end_min"] - old["start_min"])
        day = clean_day(op["date"]) if op.get("date") else row["day"]
        data = clean_block(merged)
        if data["done"] and not old["done"]:
            return kind, item_id, day, data, f"выполнено «{data['title']}»"
        return kind, item_id, day, data, f"изменено {self._block_line(day, data)}"

    @staticmethod
    def _block_line(day: str, data: dict[str, Any]) -> str:
        return f"«{data['title']}» {day[8:10]}.{day[5:7]} {clock(data['start_min'])}–{clock(data['end_min'])}"

    def undo(self, person_id: str, edit_id: str = "") -> dict[str, Any]:
        at = now_ms()
        with self.db.transaction() as conn:
            if edit_id:
                row = conn.execute("SELECT * FROM plan_edits WHERE person_id = ? AND id = ?", (person_id, edit_id)).fetchone()
            else:
                row = conn.execute(
                    "SELECT * FROM plan_edits WHERE person_id = ? AND undone_at IS NULL ORDER BY seq DESC LIMIT 1", (person_id,)
                ).fetchone()
            if row is None:
                raise PlanError("Такой правки нет")
            if row["undone_at"] is not None:
                raise PlanError("Эта правка уже отменена")
            rev = self._next_rev(conn, person_id)
            kept = 0
            for change in json.loads(row["changes"]):
                item = self._item(conn, person_id, change["kind"], change["id"])
                current = None if item is None or item["deleted"] else {"day": item["day"], "data": json.loads(item["data"])}
                if current != change["after"]:
                    kept += 1
                    continue
                before = change["before"]
                self._write(
                    conn, person_id, change["kind"], change["id"], before["day"] if before else "", before["data"] if before else None, at, rev
                )
            conn.execute("UPDATE plan_edits SET undone_at = ? WHERE seq = ?", (int(time.time()), row["seq"]))
            self.db.write_audit(conn, "plan.undo", f"person={person_id} edit={row['id']} kept={kept}")
        return {"id": row["id"], "summary": row["summary"], "kept": kept}

    def edits(self, person_id: str, limit: int = 10) -> list[sqlite3.Row]:
        with self.reading() as conn:
            return conn.execute(
                "SELECT * FROM plan_edits WHERE person_id = ? ORDER BY seq DESC LIMIT ?", (person_id, max(1, min(50, limit)))
            ).fetchall()
