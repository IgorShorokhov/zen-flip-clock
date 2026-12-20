from __future__ import annotations

import json
import re
from datetime import date as dt_date
from typing import Any, Literal

from pydantic import AliasChoices, BaseModel, ConfigDict, Field, PrivateAttr, field_validator

from .config import (
    MAX_ACTIONS,
    MAX_BLOCKS,
    MAX_CONTEXT_BYTES,
    MAX_EVENTS,
    MAX_HISTORY_CONTENT_CHARS,
    MAX_HISTORY_ITEMS,
    MAX_MESSAGE_CHARS,
    MAX_TASKS,
)
from .categories import clean_category as _clean_category
from .security import sanitize_text

VALID_ACTION_TYPES = frozenset(
    {"add_block", "update_block", "delete_block", "add_task", "toggle_task", "delete_task"}
)
Category = Literal["deep", "study", "meeting", "sport", "health", "routine", "rest", "other"]
ISO_DATE_RE = re.compile(r"^\d{4}-\d{2}-\d{2}$")
TZ_RE = re.compile(r"^[A-Za-z0-9_./+-]{1,64}$")


def _validate_iso_date(value: str) -> str:
    if not ISO_DATE_RE.fullmatch(value):
        raise ValueError("Invalid date format, expected YYYY-MM-DD")
    dt_date.fromisoformat(value)
    return value


class ContextBlock(BaseModel):
    model_config = ConfigDict(extra="ignore")
    id: str = Field(default="", max_length=80)
    title: str = Field(default="", max_length=160)
    start_min: int = Field(default=0, ge=0, le=1439, validation_alias=AliasChoices("start_min", "startMin"))
    end_min: int = Field(default=60, ge=1, le=1440, validation_alias=AliasChoices("end_min", "endMin"))
    category: str = Field(default="other", max_length=24)
    done: bool = False
    notes: str = Field(default="", max_length=500)

    @field_validator("notes", mode="before")
    @classmethod
    def cap_notes(cls, v: Any) -> Any:
        return v[:500] if isinstance(v, str) else v


class ContextEvent(BaseModel):
    model_config = ConfigDict(extra="ignore")
    id: str = Field(default="", max_length=80)
    title: str = Field(default="", max_length=160)
    start_min: int = Field(default=0, ge=0, le=1439, validation_alias=AliasChoices("start_min", "startMin"))
    end_min: int = Field(default=60, ge=0, le=1440, validation_alias=AliasChoices("end_min", "endMin"))
    all_day: bool = Field(default=False, validation_alias=AliasChoices("all_day", "allDay"))
    calendar_name: str = Field(default="", max_length=80, validation_alias=AliasChoices("calendar_name", "calendarName"))
    location: str = Field(default="", max_length=120)


class ContextTask(BaseModel):
    model_config = ConfigDict(extra="ignore")
    id: str = Field(default="", max_length=80)
    title: str = Field(default="", max_length=200)
    done: bool = False
    priority: int = Field(default=2, ge=1, le=3)
    due_date: str = Field(default="", max_length=32, validation_alias=AliasChoices("due_date", "dueDate"))
    est_min: int = Field(default=30, ge=0, le=480, validation_alias=AliasChoices("est_min", "estMin"))

    @field_validator("priority", mode="before")
    @classmethod
    def cap_priority(cls, v: Any) -> Any:
        return min(3, v) if isinstance(v, int) else v


class PlanContext(BaseModel):
    model_config = ConfigDict(extra="forbid")
    blocks: list[ContextBlock] = Field(default_factory=list, max_length=MAX_BLOCKS)
    calendar_events: list[ContextEvent] = Field(default_factory=list, max_length=MAX_EVENTS)
    tasks: list[ContextTask] = Field(default_factory=list, max_length=MAX_TASKS)


class HistoryMessage(BaseModel):
    model_config = ConfigDict(extra="forbid")
    role: Literal["user", "assistant"]
    content: str = Field(min_length=1, max_length=MAX_HISTORY_CONTENT_CHARS)

    @field_validator("content")
    @classmethod
    def clean_content(cls, v: str) -> str:
        cleaned = sanitize_text(v, MAX_HISTORY_CONTENT_CHARS)
        if not cleaned:
            raise ValueError("History message content must not be empty")
        return cleaned


class PlanRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")
    message: str = Field(min_length=1, max_length=MAX_MESSAGE_CHARS)
    date: str = Field(min_length=10, max_length=10)
    timezone: str = Field(default="UTC", min_length=1, max_length=64)
    context: PlanContext = Field(default_factory=PlanContext)
    history: list[HistoryMessage] = Field(default_factory=list, max_length=MAX_HISTORY_ITEMS)
    _upcoming: list[dict[str, Any]] = PrivateAttr(default_factory=list)

    @field_validator("message")
    @classmethod
    def clean_message(cls, v: str) -> str:
        cleaned = sanitize_text(v, MAX_MESSAGE_CHARS)
        if not cleaned:
            raise ValueError("message must not be empty")
        return cleaned

    @field_validator("date")
    @classmethod
    def check_date(cls, v: str) -> str:
        return _validate_iso_date(v)

    @field_validator("timezone")
    @classmethod
    def check_tz(cls, v: str) -> str:
        if not TZ_RE.fullmatch(v):
            raise ValueError("Invalid timezone")
        return v

    @field_validator("context")
    @classmethod
    def check_context_size(cls, v: PlanContext) -> PlanContext:
        encoded = json.dumps(v.model_dump(), ensure_ascii=False, separators=(",", ":")).encode("utf-8")
        if len(encoded) > MAX_CONTEXT_BYTES:
            raise ValueError("context exceeds maximum size of 16 KB")
        return v


class AddBlockAction(BaseModel):
    model_config = ConfigDict(extra="ignore")
    type: Literal["add_block"]
    date: str | None = None
    title: str = Field(min_length=1, max_length=120)
    start_min: int = Field(ge=0, le=1439)
    end_min: int = Field(ge=1, le=1440)
    category: Category = "other"
    notes: str = Field(default="", max_length=500)


class UpdateBlockAction(BaseModel):
    model_config = ConfigDict(extra="ignore")
    type: Literal["update_block"]
    id: str = Field(min_length=1, max_length=80)
    date: str | None = None
    title: str | None = Field(default=None, min_length=1, max_length=120)
    start_min: int | None = Field(default=None, ge=0, le=1439)
    end_min: int | None = Field(default=None, ge=1, le=1440)
    category: Category | None = None
    done: bool | None = None
    notes: str | None = Field(default=None, max_length=500)


class DeleteBlockAction(BaseModel):
    model_config = ConfigDict(extra="ignore")
    type: Literal["delete_block"]
    id: str = Field(min_length=1, max_length=80)


class AddTaskAction(BaseModel):
    model_config = ConfigDict(extra="ignore")
    type: Literal["add_task"]
    title: str = Field(min_length=1, max_length=160)
    priority: int = Field(default=2, ge=1, le=3)
    due_date: str = Field(default="", max_length=10)
    est_min: int = Field(default=30, ge=0, le=480)


class ToggleTaskAction(BaseModel):
    model_config = ConfigDict(extra="ignore")
    type: Literal["toggle_task"]
    id: str = Field(min_length=1, max_length=80)
    done: bool | None = None


class DeleteTaskAction(BaseModel):
    model_config = ConfigDict(extra="ignore")
    type: Literal["delete_task"]
    id: str = Field(min_length=1, max_length=80)


def _as_int(value: Any) -> int | None:
    if isinstance(value, bool):
        return None
    if isinstance(value, int):
        return value
    if isinstance(value, float) and value.is_integer():
        return int(value)
    return None


def _clean_opt_str(value: Any, max_len: int) -> str | None:
    if not isinstance(value, str):
        return None
    cleaned = sanitize_text(value, max_len)
    return cleaned if cleaned else None


def _clean_date(value: Any) -> str | None:
    if not isinstance(value, str):
        return None
    try:
        return _validate_iso_date(value.strip()[:10])
    except ValueError:
        return None


def sanitize_action(raw: Any) -> dict[str, Any] | None:
    if not isinstance(raw, dict):
        return None
    action_type = raw.get("type")
    if not isinstance(action_type, str) or action_type not in VALID_ACTION_TYPES:
        return None

    try:
        if action_type == "add_block":
            title = _clean_opt_str(raw.get("title"), 120)
            start_min = _as_int(raw.get("start_min"))
            end_min = _as_int(raw.get("end_min"))
            if not title or start_min is None or end_min is None or not (0 <= start_min < end_min <= 1440):
                return None
            notes_raw = raw.get("notes")
            notes = sanitize_text(notes_raw, 500) if isinstance(notes_raw, str) else ""
            obj = AddBlockAction(
                type="add_block",
                date=_clean_date(raw.get("date")),
                title=title,
                start_min=start_min,
                end_min=end_min,
                category=_clean_category(raw.get("category")),
                notes=notes,
            )
            return obj.model_dump(exclude_none=True)

        if action_type == "update_block":
            block_id = _clean_opt_str(raw.get("id"), 80)
            if not block_id:
                return None
            payload: dict[str, Any] = {"type": "update_block", "id": block_id}
            if "title" in raw and raw["title"] is not None:
                title = _clean_opt_str(raw["title"], 120)
                if title:
                    payload["title"] = title
            s_min = _as_int(raw.get("start_min")) if "start_min" in raw else None
            e_min = _as_int(raw.get("end_min")) if "end_min" in raw else None
            if s_min is not None and e_min is not None:
                if not (0 <= s_min < e_min <= 1440):
                    return None
                payload["start_min"] = s_min
                payload["end_min"] = e_min
            elif s_min is not None:
                if not (0 <= s_min <= 1439):
                    return None
                payload["start_min"] = s_min
            elif e_min is not None:
                if not (1 <= e_min <= 1440):
                    return None
                payload["end_min"] = e_min
            if "category" in raw and raw["category"] is not None:
                payload["category"] = _clean_category(raw["category"])
            if isinstance(raw.get("done"), bool):
                payload["done"] = raw["done"]
            if isinstance(raw.get("notes"), str):
                payload["notes"] = sanitize_text(raw["notes"], 500)
            moved = _clean_date(raw.get("date"))
            if moved:
                payload["date"] = moved
            if len(payload) <= 2:
                return None
            return UpdateBlockAction(**payload).model_dump(exclude_none=True)

        if action_type == "delete_block":
            block_id = _clean_opt_str(raw.get("id"), 80)
            if not block_id:
                return None
            return DeleteBlockAction(type="delete_block", id=block_id).model_dump()

        if action_type == "add_task":
            title = _clean_opt_str(raw.get("title"), 160)
            if not title:
                return None
            prio = _as_int(raw.get("priority"))
            priority = prio if prio is not None and 1 <= prio <= 3 else 2
            due_raw = raw.get("due_date")
            due_date = ""
            if isinstance(due_raw, str) and due_raw.strip():
                candidate = due_raw.strip()[:10]
                try:
                    due_date = _validate_iso_date(candidate)
                except ValueError:
                    due_date = ""
            est_raw = _as_int(raw.get("est_min"))
            est_min = max(0, min(480, est_raw)) if est_raw is not None else 30
            return AddTaskAction(
                type="add_task",
                title=title,
                priority=priority,
                due_date=due_date,
                est_min=est_min,
            ).model_dump()

        if action_type == "toggle_task":
            task_id = _clean_opt_str(raw.get("id"), 80)
            if not task_id:
                return None
            payload = {"type": "toggle_task", "id": task_id}
            if isinstance(raw.get("done"), bool):
                payload["done"] = raw["done"]
            return ToggleTaskAction(**payload).model_dump(exclude_none=True)

        if action_type == "delete_task":
            task_id = _clean_opt_str(raw.get("id"), 80)
            if not task_id:
                return None
            return DeleteTaskAction(type="delete_task", id=task_id).model_dump()
    except Exception:
        return None
    return None


def sanitize_actions(raw_actions: Any) -> list[dict[str, Any]]:
    if not isinstance(raw_actions, list):
        return []
    result: list[dict[str, Any]] = []
    for item in raw_actions:
        cleaned = sanitize_action(item)
        if cleaned is not None:
            result.append(cleaned)
        if len(result) >= MAX_ACTIONS:
            break
    return result


class UsageSummary(BaseModel):
    requests_today: int
    requests_limit_day: int
    tokens_today: int
    tokens_limit_day: int


class PlanResponse(BaseModel):
    reply: str
    model: str
    fallback_used: bool
    actions: list[dict[str, Any]]
    usage: UsageSummary


class HealthResponse(BaseModel):
    ok: bool
    default_model: str
    fallback_model: str


class MeResponse(BaseModel):
    key_id: str
    label: str
    status: str
    requests_today: int
    requests_limit_day: int
    tokens_today: int
    tokens_limit_day: int


class PairRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")
    token: str = Field(min_length=10, max_length=80)
    device: str = Field(default="", max_length=120)


class PairResponse(BaseModel):
    key: str
    person_id: str
    name: str
    role: str


class ItemChange(BaseModel):
    model_config = ConfigDict(extra="forbid")
    kind: Literal["block", "task"]
    id: str = Field(pattern=r"^[A-Za-z0-9_-]{1,64}$")
    day: str = Field(default="", max_length=10)
    age_ms: int = Field(default=0, ge=0)
    data: dict[str, Any] | None = None


class SyncRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")
    since: int = Field(default=0, ge=0)
    timezone: str = Field(default="", max_length=64)
    changes: list[ItemChange] = Field(default_factory=list, max_length=100)

    @field_validator("timezone")
    @classmethod
    def check_tz(cls, v: str) -> str:
        return v if not v or TZ_RE.fullmatch(v) else ""
