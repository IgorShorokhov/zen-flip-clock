from __future__ import annotations

import argparse
import sys
from datetime import datetime, timezone

from .config import load_settings
from .db import Database, effective_limits
from .planstore import PlanStore


def _fmt_ts(ts: int | None) -> str:
    if ts is None:
        return "-"
    return datetime.fromtimestamp(ts, tz=timezone.utc).strftime("%Y-%m-%d %H:%M:%S")


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(prog="python -m app.admin")
    sub = parser.add_subparsers(dest="command", required=True)

    p_create = sub.add_parser("create")
    p_create.add_argument("--label", required=True)
    p_create.add_argument("--role", choices=("owner", "friend"), default="friend")
    p_create.add_argument("--active", action="store_true")

    p_approve = sub.add_parser("approve")
    p_approve.add_argument("key_id")

    p_revoke = sub.add_parser("revoke")
    p_revoke.add_argument("key_id")

    sub.add_parser("list")

    p_link = sub.add_parser("link")
    p_link.add_argument("--friend", default="")

    p_url = sub.add_parser("public-url")
    p_url.add_argument("url")

    sub.add_parser("devices")

    p_limits = sub.add_parser("limits")
    p_limits.add_argument("key_id")
    p_limits.add_argument("--req-min", type=int, default=None)
    p_limits.add_argument("--req-hr", type=int, default=None)
    p_limits.add_argument("--req-day", type=int, default=None)
    p_limits.add_argument("--tokens-day", type=int, default=None)
    p_limits.add_argument("--budget", type=float, default=None)
    p_limits.add_argument("--max-concurrent", type=int, default=None)

    sub.add_parser("stats")

    p_audit = sub.add_parser("audit")
    p_audit.add_argument("--limit", type=int, default=20)
    return parser


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    settings = load_settings()
    db = Database(settings.db_path)

    if args.command == "public-url":
        url = args.url.strip().rstrip("/")
        if not url.startswith("https://"):
            print("The address must start with https://", file=sys.stderr)
            return 1
        PlanStore(db).set_meta("public_url", url)
        print(f"Links will start with {url}/link")
        return 0

    if args.command == "link":
        plans = PlanStore(db)
        base = plans.get_meta("public_url")
        if not base:
            print("Set the server address first: public-url https://...", file=sys.stderr)
            return 1
        token, person, until = plans.create_link(args.friend)
        print(f"{base}/link#{token}")
        print(f"For {person['name']} ({person['role']}), works once, until {_fmt_ts(until)} UTC")
        return 0

    if args.command == "devices":
        for row in PlanStore(db).devices():
            print(f"{row['id']} {row['name']} ({row['role']}) {row['device']} seen={_fmt_ts(row['last_used_at'])}")
        return 0

    if args.command == "create":
        key_id, raw_key, prefix = db.create_key(
            pepper=settings.key_pepper,
            label=args.label,
            role=args.role,
            active=args.active,
        )
        status = "active" if args.active else "pending"
        print(f"key_id={key_id} prefix={prefix} role={args.role} status={status}")
        print(f"API_KEY={raw_key}")
        print("Save this key now; it is not stored and will not be shown again.")
        return 0

    if args.command == "approve":
        ok = db.approve_key(args.key_id)
        if not ok:
            print("Key not found or already revoked.", file=sys.stderr)
            return 1
        print(f"Approved {args.key_id}")
        return 0

    if args.command == "revoke":
        ok = db.revoke_key(args.key_id)
        if not ok:
            print("Key not found.", file=sys.stderr)
            return 1
        print(f"Revoked {args.key_id}")
        return 0

    if args.command == "list":
        rows = db.list_keys()
        if not rows:
            print("No API keys.")
            return 0
        for row in rows:
            lim = effective_limits(row, settings.role_defaults)
            usage = db.get_key_usage_today(row["id"])
            print(
                f"{row['id']} prefix={row['key_prefix']} label={row['label']!r} "
                f"role={row['role']} status={row['status']} "
                f"req_today={usage['requests_today']}/{lim.req_day} "
                f"tok_today={usage['tokens_today']}/{lim.tokens_day} "
                f"cost_today=${usage['cost_today']:.4f}/${lim.budget_usd_day:.2f} "
                f"created={_fmt_ts(row['created_at'])}"
            )
        return 0

    if args.command == "limits":
        ok = db.set_key_limits(
            key_id=args.key_id,
            req_min=args.req_min,
            req_hr=args.req_hr,
            req_day=args.req_day,
            tokens_day=args.tokens_day,
            budget_usd_day=args.budget,
            max_concurrent=args.max_concurrent,
        )
        if not ok:
            print("Key not found or no limits provided.", file=sys.stderr)
            return 1
        print(f"Updated limits for {args.key_id}")
        return 0

    if args.command == "stats":
        data = db.stats()
        for k, v in data.items():
            print(f"{k}={v}")
        return 0

    if args.command == "audit":
        rows = db.recent_audit(args.limit)
        if not rows:
            print("No audit entries.")
            return 0
        for row in rows:
            print(
                f"{_fmt_ts(row['ts'])} action={row['action']} "
                f"key_id={row['key_id'] or '-'} "
                f"ip_hash={(row['ip_hash'][:12] if row['ip_hash'] else '-')} "
                f"detail={row['detail']}"
            )
        return 0

    return 1


if __name__ == "__main__":
    raise SystemExit(main())
