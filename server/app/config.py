from __future__ import annotations

import os
from dataclasses import dataclass, field
from pathlib import Path


@dataclass(frozen=True)
class RoleLimits:
    req_min: int
    req_hr: int
    req_day: int
    tokens_day: int
    budget_usd_day: float
    max_concurrent: int


@dataclass(frozen=True)
class ModelPrice:
    input_per_1m: float
    output_per_1m: float


ROLE_DEFAULTS: dict[str, RoleLimits] = {
    "friend": RoleLimits(
        req_min=6,
        req_hr=40,
        req_day=120,
        tokens_day=150_000,
        budget_usd_day=0.50,
        max_concurrent=1,
    ),
    "owner": RoleLimits(
        req_min=15,
        req_hr=120,
        req_day=400,
        tokens_day=600_000,
        budget_usd_day=3.00,
        max_concurrent=2,
    ),
}

MODEL_PRICING: dict[str, ModelPrice] = {
    "gemini-helium": ModelPrice(input_per_1m=1.50, output_per_1m=7.50),
    "claude-sonnet-5-5": ModelPrice(input_per_1m=3.00, output_per_1m=15.00),
}

MAX_BODY_BYTES = 32 * 1024
MAX_CONTEXT_BYTES = 16 * 1024
MAX_MESSAGE_CHARS = 4000
MAX_HISTORY_ITEMS = 20
MAX_HISTORY_CONTENT_CHARS = 2000
MAX_BLOCKS = 50
MAX_EVENTS = 50
MAX_TASKS = 80
MAX_ACTIONS = 20
CHARS_PER_TOKEN = 3.5
RESERVED_OUTPUT_TOKENS = 800
INFLIGHT_TTL_SEC = 120


def _env_bool(name: str, default: bool = False) -> bool:
    raw = os.environ.get(name)
    if raw is None:
        return default
    return raw.strip().lower() in ("1", "true", "yes", "on")


def _env_int(name: str, default: int, minimum: int = 1) -> int:
    raw = os.environ.get(name)
    if raw is None or not raw.strip():
        return default
    val = int(raw.strip())
    return max(minimum, val)


def _env_float(name: str, default: float, minimum: float = 0.0) -> float:
    raw = os.environ.get(name)
    if raw is None or not raw.strip():
        return default
    val = float(raw.strip())
    return max(minimum, val)


def _env_list(name: str, default: tuple[str, ...]) -> tuple[str, ...]:
    raw = os.environ.get(name)
    if raw is None or not raw.strip():
        return default
    items = tuple(p.strip() for p in raw.split(",") if p.strip())
    return items or default


@dataclass(frozen=True)
class Settings:
    key_pepper: str
    db_path: Path
    releases_dir: Path | None = None
    debug: bool = False
    trust_proxy_headers: bool = False
    trusted_proxies: tuple[str, ...] = ("127.0.0.1", "::1")
    agent_backend: str = "live"
    default_model: str = "gemini-helium"
    fallback_model: str = "claude-sonnet-5-5"
    fallback_provider: str = "claude"
    model_effort: str = "low"
    provider_timeout_sec: float = 40.0
    agy_bin: str = "agy"
    claude_bin: str = "claude"
    https_proxy: str = ""
    http_proxy: str = ""
    no_proxy: str = "localhost,127.0.0.1,::1"
    ag_ls_proxy: str = ""
    global_max_concurrent: int = 2
    global_budget_usd_day: float = 2.50
    auth_max_failures: int = 10
    auth_window_sec: int = 300
    auth_ban_sec: int = 900
    role_defaults: dict[str, RoleLimits] = field(default_factory=lambda: dict(ROLE_DEFAULTS))
    model_pricing: dict[str, ModelPrice] = field(default_factory=lambda: dict(MODEL_PRICING))

    def __post_init__(self) -> None:
        if len(self.key_pepper) < 32:
            raise ValueError("ZFC_KEY_PEPPER must be at least 32 characters")
        if self.agent_backend not in ("live", "mock"):
            raise ValueError("ZFC_AGENT_BACKEND must be 'live' or 'mock'")
        if self.fallback_provider not in ("claude", "agy"):
            raise ValueError("ZFC_FALLBACK_PROVIDER must be 'claude' or 'agy'")
        if self.provider_timeout_sec <= 0 or self.provider_timeout_sec > 120:
            raise ValueError("ZFC_PROVIDER_TIMEOUT_SEC must be between 1 and 120")


def load_settings() -> Settings:
    pepper = os.environ.get("ZFC_KEY_PEPPER", "").strip()
    db_path = Path(os.environ.get("ZFC_DB_PATH", "./data/zfc_planner.db")).expanduser()
    return Settings(
        key_pepper=pepper,
        db_path=db_path,
        releases_dir=Path(os.environ["ZFC_RELEASES_DIR"]).expanduser() if os.environ.get("ZFC_RELEASES_DIR", "").strip() else None,
        debug=_env_bool("ZFC_DEBUG", False),
        trust_proxy_headers=_env_bool("ZFC_TRUST_PROXY_HEADERS", False),
        trusted_proxies=_env_list("ZFC_TRUSTED_PROXIES", ("127.0.0.1", "::1")),
        agent_backend=os.environ.get("ZFC_AGENT_BACKEND", "live").strip().lower() or "live",
        default_model=os.environ.get("ZFC_DEFAULT_MODEL", "gemini-helium").strip() or "gemini-helium",
        fallback_model=os.environ.get("ZFC_FALLBACK_MODEL", "claude-sonnet-5-5").strip() or "claude-sonnet-5-5",
        fallback_provider=os.environ.get("ZFC_FALLBACK_PROVIDER", "claude").strip().lower() or "claude",
        model_effort=os.environ.get("ZFC_MODEL_EFFORT", "low").strip().lower() or "low",
        provider_timeout_sec=_env_float("ZFC_PROVIDER_TIMEOUT_SEC", 40.0, minimum=0.5),
        agy_bin=os.environ.get("ZFC_AGY_BIN", "agy").strip() or "agy",
        claude_bin=os.environ.get("ZFC_CLAUDE_BIN", "claude").strip() or "claude",
        https_proxy=os.environ.get("ZFC_HTTPS_PROXY", "").strip(),
        http_proxy=os.environ.get("ZFC_HTTP_PROXY", "").strip(),
        no_proxy=os.environ.get("ZFC_NO_PROXY", "localhost,127.0.0.1,::1").strip(),
        ag_ls_proxy=os.environ.get("ZFC_AG_LS_PROXY", "").strip(),
        global_max_concurrent=_env_int("ZFC_GLOBAL_MAX_CONCURRENT", 2, minimum=1),
        global_budget_usd_day=_env_float("ZFC_GLOBAL_BUDGET_USD_DAY", 2.50, minimum=0.01),
        auth_max_failures=_env_int("ZFC_AUTH_MAX_FAILURES", 10, minimum=1),
        auth_window_sec=_env_int("ZFC_AUTH_WINDOW_SEC", 300, minimum=10),
        auth_ban_sec=_env_int("ZFC_AUTH_BAN_SEC", 900, minimum=10),
    )
