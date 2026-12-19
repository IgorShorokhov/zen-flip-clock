from __future__ import annotations

import hashlib
import hmac
import re
import secrets

KEY_PREFIX = "zfc_"
KEY_RE = re.compile(r"^zfc_[A-Za-z0-9_-]{43}$")
KEY_ID_PREFIX = "key_"
CONTROL_RE = re.compile(r"[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]")
BEARER_RE = re.compile(r"^Bearer\s+(\S+)$", re.IGNORECASE)
URL_RE = re.compile(r"https?://\S+", re.IGNORECASE)


def generate_api_key() -> tuple[str, str, str]:
    raw = KEY_PREFIX + secrets.token_urlsafe(32)
    if not KEY_RE.fullmatch(raw):
        raise RuntimeError("Generated API key failed format check")
    key_id = KEY_ID_PREFIX + secrets.token_hex(8)
    return key_id, raw, raw[:10]


def hmac_digest(pepper: str, value: str) -> str:
    return hmac.new(pepper.encode("utf-8"), value.encode("utf-8"), hashlib.sha256).hexdigest()


def hash_api_key(pepper: str, raw_key: str) -> str:
    return hmac_digest(pepper, "key:" + raw_key)


def hash_ip(pepper: str, ip: str) -> str:
    return hmac_digest(pepper, "ip:" + (ip.strip() or "unknown"))


def verify_digest(expected: str, provided: str) -> bool:
    return hmac.compare_digest(expected, provided)


def parse_bearer_token(header_value: str | None) -> str | None:
    if not header_value:
        return None
    match = BEARER_RE.match(header_value.strip())
    if not match:
        return None
    token = match.group(1)
    if not KEY_RE.fullmatch(token):
        return None
    return token


def sanitize_text(value: str, max_len: int) -> str:
    cleaned = CONTROL_RE.sub("", value)
    if len(cleaned) > max_len:
        cleaned = cleaned[:max_len]
    return cleaned.strip()


def sanitize_audit_detail(detail: str, max_len: int = 240) -> str:
    cleaned = CONTROL_RE.sub(" ", detail)
    cleaned = KEY_RE.sub("[redacted-key]", cleaned)
    cleaned = re.sub(r"zfc_[A-Za-z0-9_-]{4,}", "[redacted-key]", cleaned)
    cleaned = URL_RE.sub("[redacted-url]", cleaned)
    if len(cleaned) > max_len:
        cleaned = cleaned[:max_len]
    return cleaned.strip()


def extract_client_ip(
    direct_host: str | None,
    x_real_ip: str | None,
    x_forwarded_for: str | None,
    trust_proxy_headers: bool,
    trusted_proxies: tuple[str, ...],
) -> str:
    host = (direct_host or "").strip() or "unknown"
    if not trust_proxy_headers or host not in trusted_proxies:
        return host
    if x_real_ip and x_real_ip.strip():
        return x_real_ip.strip()[:64]
    if x_forwarded_for:
        parts = [p.strip() for p in x_forwarded_for.split(",") if p.strip()]
        if parts:
            return parts[-1][:64]
    return host


SECURITY_HEADERS: dict[str, str] = {
    "Cache-Control": "no-store",
    "X-Content-Type-Options": "nosniff",
    "X-Frame-Options": "DENY",
    "Referrer-Policy": "no-referrer",
}
