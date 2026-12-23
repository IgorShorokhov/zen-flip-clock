# ZenFlip Planner API Server

Standalone FastAPI + SQLite (WAL) server for ZenFlip: pairs phones by link, keeps each person's plan, answers in the planner chat and gives Claude tools to edit the plan.

## Features

- One-time pairing links `zfl_<32 characters>`, valid for 24 hours, only their SHA-256 is stored
- A separate plan per person, shared by all phones of that person, with undo for edits made on the server
- Bearer device keys in format `zfc_<43-char token_urlsafe(32)>`
- Only `HMAC-SHA256(pepper, key)` is stored in SQLite (`0600` file permissions)
- Role-based atomic quotas and concurrency limits enforced inside SQLite transactions
- Brute-force protection with HMAC-hashed client IPs and temporary bans
- Request size cap (middleware checking both `Content-Length` and actual streamed bytes)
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
- `ZFC_RELEASES_DIR`: folder with published app versions (default: `releases` next to the database)
- `ZFC_AGENT_BACKEND`: `live` or `mock`
- `ZFC_FALLBACK_PROVIDER`: `claude` or `agy`
- `ZFC_GLOBAL_BUDGET_USD_DAY`: global daily budget cap in USD
- `ZFC_GLOBAL_MAX_CONCURRENT`: global concurrent planning calls
- `ZFC_TRUST_PROXY_HEADERS`: set to `1` only behind a local trusted reverse proxy

## Admin CLI

Run with the same environment file used by the server:

```bash
python -m app.admin public-url https://planner.example.com
python -m app.admin link
python -m app.admin link --friend "Alex"
python -m app.admin devices
python -m app.admin create --label "Alex" --role friend --active
python -m app.admin create --label "Owner" --role owner --active
python -m app.admin approve <key_id>
python -m app.admin revoke <key_id>
python -m app.admin list
python -m app.admin limits <key_id> --req-day 200 --tokens-day 250000 --budget 1.00
python -m app.admin stats
python -m app.admin audit --limit 20
```

`public-url` is set once: links start with this address. `link` without `--friend` pairs one more phone with the owner's plan, with `--friend` it creates a person with a separate plan. `create` makes a raw key for scripts, the app does not need it; the key is printed once.

## Tools for Claude

`app/mcp_server.py` is an MCP server over stdin/stdout without dependencies. It works with one person's plan in the same database. The person is chosen by the account email in `ZFC_ACCOUNT`: the first call with a new email creates a person with an empty plan, later calls find it again. `ZFC_OWNER=1` marks the owner's account, which keeps the owner's existing plan. Without `ZFC_ACCOUNT` the server works with the owner's plan, as before.

```json
{"mcpServers": {"planner": {"command": "python3", "args": ["/opt/zfc-planner/app/mcp_server.py"], "env": {"ZFC_DB_PATH": "/var/lib/zfc-planner/planner.db", "ZFC_ACCOUNT": "person@example.com", "ZFC_OWNER": "0"}}}}
```

Tools: `plan_get`, `plan_change`, `plan_undo`, `plan_history`, `planner_link`, `planner_devices`, `planner_device_remove`. Changes apply at once, an open app shows them within seconds, the person can undo them in the app. A link from `planner_link` pairs a phone with the plan of that account. Only the owner's account can make a link for a friend without an account (`friend`) and sees the phones of everyone in `planner_devices`; other accounts see and disconnect only their own phones.

## App updates

The apps paired with this server ask it for new versions. Publish one after the build, for any set of platforms:

```bash
python -m app.releases 1.3.0 --dir /var/lib/zfc-planner/releases --notes "Новый вид" \
  android=ZenFlip-arm64-v8a.apk macos=ZenFlip-macos-arm64.dmg windows=ZenFlip-Setup.exe
```

The command copies the files, counts SHA-256 and switches `latest.json` last, so an app never sees half a release. It keeps the current and the previous version and refuses an older one without `--force`. The APK must be signed with the same key as the installed app, or Android will not update it. For the first install give people the link `<server>/v1/app/get/android`.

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
- `GET /link`, `POST /v1/pair` (no auth, one-time token)
- `GET /v1/app/latest`, `GET /v1/app/files/{name}`, `GET /v1/app/get/{platform}` (no auth)
- `POST /v1/unpair`, `POST /v1/sync`, `GET /v1/changes`, `POST /v1/edits/{id}/undo` (Bearer token)

Clients cannot choose the model, provider, system prompt, or quota limits.

## Tests

```bash
pytest tests
```
