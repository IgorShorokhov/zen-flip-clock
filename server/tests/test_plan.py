from __future__ import annotations

import json
import subprocess
import sys
import threading
import time
from pathlib import Path

import pytest
from fastapi.testclient import TestClient

from app import main as main_module
from app.agent import build_prompts
from app.main import create_app
from app.planstore import LINK_TTL_SEC, LinkError, PlanError, PlanStore
from app.schemas import PlanRequest, sanitize_actions
from test_server import TEST_PEPPER, make_plan_payload, make_settings

DAY = "2026-12-21"


def block(title: str = "Линал", start: int = 600, end: int = 690, **more) -> dict:
    return {"title": title, "start_min": start, "end_min": end, "category": "study", "done": False, "notes": "", **more}


def change(item_id: str, data: dict | None, age_ms: int = 0, kind: str = "block", day: str = DAY) -> dict:
    return {"kind": kind, "id": item_id, "day": day if kind == "block" else "", "age_ms": age_ms, "data": data}


class Phone:
    def __init__(self, client: TestClient, token: str, device: str = "Pixel") -> None:
        self.client = client
        resp = client.post("/v1/pair", json={"token": token, "device": device})
        assert resp.status_code == 200, resp.text
        self.info = resp.json()
        self.headers = {"Authorization": f"Bearer {self.info['key']}"}
        self.rev = 0

    def sync(self, *changes: dict, since: int | None = None) -> dict:
        body = {"since": self.rev if since is None else since, "timezone": "Europe/Moscow", "changes": list(changes)}
        resp = self.client.post("/v1/sync", json=body, headers=self.headers)
        assert resp.status_code == 200, resp.text
        self.rev = resp.json()["rev"]
        return resp.json()


@pytest.fixture
def world(tmp_path: Path):
    app = create_app(make_settings(tmp_path))
    client = TestClient(app)
    plans: PlanStore = app.state.plans

    def pair(friend: str = "", device: str = "Pixel") -> Phone:
        return Phone(client, plans.create_link(friend)[0], device)

    return client, plans, pair


def test_link_works_once_and_expires(world) -> None:
    client, plans, _ = world
    token = plans.create_link()[0]
    phone = Phone(client, token)
    assert phone.info["role"] == "owner"
    again = client.post("/v1/pair", json={"token": token, "device": "x"})
    assert again.status_code == 410 and "использована" in again.json()["detail"]
    old = plans.create_link(now=int(time.time()) - LINK_TTL_SEC - 1)[0]
    assert "устарела" in client.post("/v1/pair", json={"token": old}).json()["detail"]
    assert client.post("/v1/pair", json={"token": "zfl_" + "a" * 32}).status_code == 404
    with plans.reading() as conn:
        dump = "\n".join(conn.iterdump())
    assert token not in dump and phone.info["key"] not in dump


def test_guessing_links_bans_the_address(world) -> None:
    client, _, _ = world
    codes = [client.post("/v1/pair", json={"token": "zfl_" + "a" * 32}).status_code for _ in range(12)]
    assert codes[0] == 404 and codes[-1] == 429


def test_two_phones_share_a_plan_and_a_friend_does_not(world) -> None:
    client, plans, pair = world
    first, second, friend = pair(), pair(device="Планшет"), pair("Аня")
    first.sync(change("b1", block()), change("t1", {"title": "Сдать ДЗ", "priority": 3}, kind="task"))
    items = {i["id"]: i for i in second.sync()["items"]}
    assert items["b1"]["data"]["title"] == "Линал" and items["b1"]["day"] == DAY
    assert items["t1"]["data"]["est_min"] == 30
    assert friend.sync()["items"] == []
    friend.sync(change("b1", block("Чужой")))
    assert first.sync()["items"] == []
    assert pair("Аня").info["person_id"] == friend.info["person_id"]


def test_the_later_edit_wins(world) -> None:
    _, _, pair = world
    phone, tablet = pair(), pair()
    phone.sync(change("b1", block("Первое")))
    tablet.sync(change("b1", block("Позже"), age_ms=0))
    stale = phone.sync(change("b1", block("Без сети, раньше"), age_ms=60_000))
    assert [i["data"]["title"] for i in stale["items"]] == ["Позже"]
    tablet.sync(change("b1", None))
    assert phone.sync()["items"] == [{"kind": "block", "id": "b1", "day": "", "data": None}]
    assert phone.sync(change("b1", None))["rev"] == phone.rev
    assert tablet.sync(since=0)["items"] == []


def test_phone_learns_that_its_old_edit_lost(world) -> None:
    _, _, pair = world
    first = pair()
    second = pair()
    first.sync(change("a", block()))
    first.sync(change("a", None))
    answer = second.sync(change("a", block(), age_ms=10_000_000))
    assert [(i["id"], i["data"]) for i in answer["items"]] == [("a", None)]


def test_same_content_does_not_raise_the_revision(world) -> None:
    _, _, pair = world
    phone = pair()
    rev = phone.sync(change("b1", block()))["rev"]
    assert phone.sync(change("b1", block()))["rev"] == rev


def test_bad_items_are_refused_and_the_rest_is_kept(world) -> None:
    client, _, pair = world
    phone = pair()
    result = phone.sync(change("bad", block(start=700, end=600)), change("odd", block(), day="2026-02-31"), change("ok", block()))
    assert sorted(result["refused"]) == ["bad", "odd"]
    assert [i["id"] for i in result["items"]] == ["ok"]
    resp = client.post("/v1/sync", json={"changes": [change("../x", block())]}, headers=phone.headers)
    assert resp.status_code == 422


def test_long_plan_comes_in_pages(world) -> None:
    _, _, pair = world
    phone = pair()
    for part in range(5):
        phone.sync(*[change(f"b{part}-{n}", block()) for n in range(90)])
    reader, got, since = pair(), set(), 0
    for _ in range(10):
        page = reader.sync(since=since)
        got |= {i["id"] for i in page["items"]}
        since = page["rev"]
        if not page["more"]:
            break
    assert len(got) == 450


def test_claude_edit_reaches_the_phone_and_can_be_undone(world) -> None:
    client, plans, pair = world
    phone = pair()
    phone.sync(change("b1", block()))
    owner = plans.owner()["id"]
    result = plans.edit(owner, [
        {"type": "update_block", "id": "b1", "start_min": 720},
        {"type": "add_block", "date": DAY, "title": "Бег", "start_min": 1080, "end_min": 1110, "category": "sport"},
    ], "Линал на 12:00, вечером бег")
    got = phone.sync()
    moved = next(i for i in got["items"] if i["id"] == "b1")["data"]
    assert (moved["start_min"], moved["end_min"]) == (720, 810)
    assert got["edits"][-1]["summary"] == "Линал на 12:00, вечером бег" and not got["edits"][-1]["undone"]
    resp = client.post(f"/v1/edits/{result['id']}/undo", headers=phone.headers)
    assert resp.status_code == 200 and resp.json()["kept"] == 0
    after = phone.sync()
    assert next(i for i in after["items"] if i["id"] == "b1")["data"] == block()
    assert any(i["data"] is None for i in after["items"]) and after["edits"][-1]["undone"]
    assert client.post(f"/v1/edits/{result['id']}/undo", headers=phone.headers).status_code == 409


def test_undo_keeps_later_edits_and_steps_back_twice(world) -> None:
    _, plans, pair = world
    phone = pair()
    phone.sync(change("b1", block()), change("b2", block("Физика", 800, 860)))
    owner = plans.owner()["id"]
    plans.edit(owner, [{"type": "update_block", "id": "b1", "title": "А"}, {"type": "delete_block", "id": "b2"}])
    plans.edit(owner, [{"type": "update_block", "id": "b1", "title": "Б"}])
    plans.undo(owner)
    assert plans.days(owner, DAY, 1)[DAY][0]["title"] == "А"
    plans.undo(owner)
    assert [b["title"] for b in plans.days(owner, DAY, 1)[DAY]] == ["Линал", "Физика"]
    plans.edit(owner, [{"type": "update_block", "id": "b1", "title": "В"}])
    phone.sync()
    phone.sync(change("b1", block("С телефона")))
    assert plans.undo(owner)["kept"] == 1
    assert plans.days(owner, DAY, 1)[DAY][0]["title"] == "С телефона"


def test_wrong_edit_changes_nothing(world) -> None:
    _, plans, _ = world
    owner = plans.owner()["id"]
    with pytest.raises(PlanError):
        plans.edit(owner, [{"type": "add_block", "date": DAY, **block()}, {"type": "delete_block", "id": "nope"}])
    assert plans.days(owner, DAY, 1)[DAY] == [] and plans.edits(owner) == [] and plans.rev(owner) == 0


def test_friend_cannot_undo_the_owner(world) -> None:
    client, plans, pair = world
    friend = pair("Аня")
    edit = plans.edit(plans.owner()["id"], [{"type": "add_task", "title": "Моё"}])
    assert client.post(f"/v1/edits/{edit['id']}/undo", headers=friend.headers).status_code == 409


def test_waiting_ends_when_the_plan_changes(world, monkeypatch) -> None:
    client, plans, pair = world
    monkeypatch.setattr(main_module, "WAIT_STEP_SEC", 0.05)
    phone = pair()
    owner = plans.owner()["id"]
    timer = threading.Timer(0.3, lambda: plans.edit(owner, [{"type": "add_task", "title": "Срочно"}]))
    timer.start()
    began = time.monotonic()
    resp = client.get(f"/v1/changes?since={phone.rev}", headers=phone.headers)
    assert resp.json()["rev"] == phone.rev + 1 and 0.2 < time.monotonic() - began < 5


def test_disconnected_phone_is_refused(world) -> None:
    client, plans, pair = world
    phone = pair()
    assert client.post("/v1/unpair", headers=phone.headers).json() == {"ok": True}
    assert client.post("/v1/sync", json={}, headers=phone.headers).status_code == 401
    assert plans.devices() == []


def test_old_key_gets_a_person(world, tmp_path) -> None:
    client, plans, _ = world
    raw = plans.db.create_key(TEST_PEPPER, "Owner", role="owner", active=True)[1]
    resp = client.post("/v1/sync", json={}, headers={"Authorization": f"Bearer {raw}"})
    assert resp.status_code == 200 and resp.json()["person_id"] == plans.owner()["id"]


def test_link_page_has_no_secrets_and_a_strict_policy(world) -> None:
    resp = world[0].get("/link")
    policy = resp.headers["content-security-policy"]
    nonce = policy.split("script-src 'nonce-")[1].split("'")[0]
    assert resp.status_code == 200 and "default-src 'none'" in policy and resp.text.count(nonce) == 2
    assert resp.headers["referrer-policy"] == "no-referrer"


def test_app_field_names_reach_the_model() -> None:
    payload = make_plan_payload(context={
        "blocks": [{"id": "b", "title": "Линал", "startMin": 600, "endMin": 690, "category": "study", "done": False, "notes": "x" * 900}],
        "calendar_events": [{"id": "e", "title": "Пара", "startMin": 480, "endMin": 570, "allDay": False, "calendarName": "ВШЭ"}],
        "tasks": [{"id": "t", "title": "ДЗ", "done": False, "priority": 5, "dueDate": "2026-12-22", "estMin": 45}],
    })
    req = PlanRequest(**payload)
    assert (req.context.blocks[0].start_min, req.context.blocks[0].end_min) == (600, 690)
    assert req.context.calendar_events[0].start_min == 480 and req.context.tasks[0].priority == 3
    req._upcoming = [{"date": DAY, "title": "Экзамен"}]
    assert "Экзамен" in build_prompts(req)[1]


def test_actions_may_name_another_day() -> None:
    raw = [
        {"type": "add_block", "date": DAY, "title": "Экзамен", "start_min": 600, "end_min": 700, "category": "admin"},
        {"type": "add_block", "date": "завтра", "title": "Сон", "start_min": 0, "end_min": 60, "category": "break"},
        {"type": "update_block", "id": "b1", "date": DAY},
    ]
    got = sanitize_actions(raw)
    assert got[0]["date"] == DAY and got[0]["category"] == "routine"
    assert "date" not in got[1] and got[1]["category"] == "rest"
    assert got[2] == {"type": "update_block", "id": "b1", "date": DAY}


def test_model_sees_the_following_days(tmp_path: Path) -> None:
    app = create_app(make_settings(tmp_path))
    client, plans, seen = TestClient(app), app.state.plans, []
    inner = app.state.agent.plan

    async def spy(req):
        seen.append(req)
        return await inner(req)

    app.state.agent.plan = spy
    phone = Phone(client, plans.create_link()[0])
    phone.sync(change("b1", block(), day="2026-12-20"))
    assert client.post("/v1/plan", json=make_plan_payload(), headers=phone.headers).status_code == 200
    assert seen[0]._upcoming[0]["title"] == "Линал"


def rpc(db: Path, *calls: tuple[str, dict], account: str = "", owner: bool | None = None) -> list[dict]:
    lines = [{"jsonrpc": "2.0", "id": 0, "method": "initialize", "params": {}}]
    lines += [{"jsonrpc": "2.0", "id": n, "method": "tools/call", "params": {"name": name, "arguments": args}} for n, (name, args) in enumerate(calls, 1)]
    server = Path(__file__).resolve().parent.parent / "app" / "mcp_server.py"
    done = subprocess.run(
        [sys.executable, str(server)], input="\n".join(map(json.dumps, lines)), capture_output=True, text=True, timeout=30,
        env={"ZFC_DB_PATH": str(db), "PATH": "/usr/bin:/bin", **({"ZFC_ACCOUNT": account} if account else {}),
             **({} if owner is None else {"ZFC_OWNER": "1" if owner else "0"})},
    )
    assert done.returncode == 0, done.stderr
    return [json.loads(line)["result"] for line in done.stdout.splitlines()][1:]


def said(result: dict) -> str:
    return result["content"][0]["text"]


def test_tools_for_claude(world, tmp_path: Path) -> None:
    client, plans, pair = world
    db = plans.db.path
    assert rpc(db, ("planner_link", {}))[0]["isError"]
    plans.set_meta("public_url", "https://planner.example.invalid/api")
    link = said(rpc(db, ("planner_link", {}))[0]).splitlines()[0]
    assert link.startswith("https://planner.example.invalid/api/link#zfl_")
    phone = Phone(client, link.split("#")[1])
    added, shown, wrong = rpc(
        db,
        ("plan_change", {"summary": "Добавил линал", "changes": [
            {"type": "add_block", "date": DAY, "title": "Линал", "start": "10:00", "end": "11:30", "category": "study"},
            {"type": "add_block", "date": DAY, "title": "Обед", "start": "11:00", "end": "12:00"}]}),
        ("plan_get", {"date": DAY, "days": 1}),
        ("plan_change", {"summary": "x", "changes": [{"type": "add_block", "date": DAY, "title": "x", "start": "25:00", "end": "26:00"}]}),
    )
    assert not added["isError"] and "overlap" in said(added)
    assert "10:00-11:30 Линал (study)" in said(shown) and "Local time" in said(shown)
    assert wrong["isError"]
    got = phone.sync()
    assert len(got["items"]) == 2 and got["edits"][0]["summary"] == "Добавил линал"
    pair("Аня", "Телефон Ани").sync(change("a1", block("Секрет Ани")))
    undone, listed, devices = rpc(db, ("plan_undo", {}), ("plan_get", {"date": DAY, "days": 1}), ("planner_devices", {}))
    assert "Undone" in said(undone) and "Линал" not in said(listed) and "Секрет" not in said(listed)
    assert "Телефон Ани" in said(devices)
    device = said(devices).splitlines()[0].rsplit("id ", 1)[1]
    assert said(rpc(db, ("planner_device_remove", {"id": device}))[0]) == "Disconnected."


def test_each_account_has_its_own_plan(world) -> None:
    client, plans, pair = world
    db = plans.db.path
    plans.set_meta("public_url", "https://planner.example.invalid/api")
    me = dict(account="Owner@Example.invalid", owner=True)
    ann = dict(account="ann@example.invalid", owner=False)
    own_link = said(rpc(db, ("planner_link", {}), **me)[0])
    assert "owner@example.invalid" in own_link
    owner_phone = Phone(client, own_link.split("#")[1].split()[0])
    ann_link = said(rpc(db, ("planner_link", {"friend": "Хакер"}), **ann)[0])
    assert "ann@example.invalid" in ann_link
    ann_phone = Phone(client, ann_link.split("#")[1].split()[0])
    add = lambda title: ("plan_change", {"summary": "x", "changes": [{"type": "add_block", "date": DAY, "title": title, "start": "10:00", "end": "11:00"}]})
    assert not rpc(db, add("Бег"), **me)[0]["isError"]
    assert not rpc(db, add("Йога"), **ann)[0]["isError"]
    mine, hers = said(rpc(db, ("plan_get", {"date": DAY, "days": 1}), **me)[0]), said(rpc(db, ("plan_get", {"date": DAY, "days": 1}), **ann)[0])
    assert "Бег" in mine and "Йога" not in mine and "Йога" in hers and "Бег" not in hers
    assert [i["data"]["title"] for i in owner_phone.sync()["items"]] == ["Бег"]
    assert [i["data"]["title"] for i in ann_phone.sync()["items"]] == ["Йога"]
    assert said(rpc(db, ("plan_get", {"date": DAY, "days": 1}))[0]) == mine
    seen_by_ann = said(rpc(db, ("planner_devices", {}), **ann)[0])
    assert "ann@example.invalid" in seen_by_ann and "owner@example.invalid" not in seen_by_ann
    owner_device = [l for l in said(rpc(db, ("planner_devices", {}), **me)[0]).splitlines() if "owner@" in l][0].rsplit("id ", 1)[1]
    assert rpc(db, ("planner_device_remove", {"id": owner_device}), **ann)[0]["isError"]
    assert rpc(db, ("plan_undo", {}), **ann)[0]["content"][0]["text"].startswith("Undone")
    assert "Бег" in said(rpc(db, ("plan_get", {"date": DAY, "days": 1}), **me)[0])


def test_unknown_link_token_shape(world) -> None:
    with pytest.raises(LinkError):
        world[1].redeem_link(TEST_PEPPER, "zfc_" + "a" * 43, "x")
