from __future__ import annotations

from typing import Any

CATEGORIES = ("deep", "study", "meeting", "sport", "health", "routine", "rest", "other")
ALIASES = {"break": "rest", "admin": "routine"}


def clean_category(value: Any) -> str:
    if not isinstance(value, str):
        return "other"
    low = value.strip().lower()
    low = ALIASES.get(low, low)
    return low if low in CATEGORIES else "other"
