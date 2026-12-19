# ZenFlip Planner API Server

Standalone FastAPI + SQLite (WAL) API server that powers AI day planning for ZenFlip.

## Features

- Bearer API keys in format `zfc_<43-char token_urlsafe(32)>`
- Only `HMAC-SHA256(pepper, key)` is stored in SQLite (`0600` file permissions)
- Role-based atomic quotas and concurrency limits enforced inside SQLite transactions
- Brute-force protection with HMAC-hashed client IPs and temporary bans
- Request size cap (32 KB middleware checking both `Content-Length` and actual streamed bytes)
- Security headers on all responses (`Cache-Control: no-store`, `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY`, `Referrer-Policy: no-referrer`)
- OpenAPI/Swagger disabled by default (`ZFC_DEBUG=0`)
- Strict JSON action validation and sanitization via Pydantic
- Primary model `gemini-helium` (`agy acp`), automatic fallback to `claude-sonnet-5-5` (`claude` stream-json CLI with tools disabled or `agy acp`)
- Deterministic mock backend (`ZFC_AGENT_BACKEND=mock`) for testing

## Default Limits

| Scope | req/min | req/hr | req/day | tokens/day | budget/day | max concurrent |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `friend` | 6 | 40 | 120 | 150,000 | $0.50 | 1 |
| `owner` | 15 | 120 | 400 | 600,000 | $3.00 | 2 |
| global | - | - | - | - | $2.50 | 2 |

Pricing estimates (per 1M tokens in / out):
- `gemini-helium`: `$1.50 / $7.50`
- `claude-sonnet-5-5`: `$3.00 / $15.00`

Token estimate uses a conservative ratio of ~3.5 characters per token for Cyrillic and JSON text.

## Configuration

Copy `.env.example` to your environment file (outside git) and generate a random pepper:

```bash
python3 -c "import secrets; print(secrets.token_hex(32))"
```

Key variables:
- `ZFC_KEY_PEPPER`: required random secret (at least 32 characters)
- `ZFC_DB_PATH`: SQLite path (example: `./data/zfc_planner.db`)
- `ZFC_AGENT_BACKEND`: `live` or `mock`
- `ZFC_FALLBACK_PROVIDER`: `claude` or `agy`
- `ZFC_GLOBAL_BUDGET_USD_DAY`: global daily budget cap in USD
- `ZFC_GLOBAL_MAX_CONCURRENT`: global concurrent planning calls
- `ZFC_TRUST_PROXY_HEADERS`: set to `1` only behind a local trusted reverse proxy

## Admin CLI

Run with the same environment file used by the server:

```bash
python -m app.admin create --label "Alex" --role friend --active
python -m app.admin create --label "Owner" --role owner --active
python -m app.admin approve <key_id>
python -m app.admin revoke <key_id>
python -m app.admin list
python -m app.admin limits <key_id> --req-day 200 --tokens-day 250000 --budget 1.00
python -m app.admin stats
python -m app.admin audit --limit 20
```

The raw API key is printed exactly once at creation time.

## Running

```bash
uvicorn app.main:get_app --factory --host 127.0.0.1 --port 8094 --no-access-log --workers 1
```

Example systemd unit and Caddy config templates are in `deploy/`:
- `deploy/zfc-planner.service.example`
- `deploy/caddy-snippet.example`

## Endpoints

- `GET /v1/health` (no auth)
- `GET /v1/me` (Bearer token)
- `POST /v1/plan` (Bearer token)

Clients cannot choose the model, provider, system prompt, or quota limits.

## Tests

```bash
pytest tests/test_server.py
```
