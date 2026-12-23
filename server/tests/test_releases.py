from __future__ import annotations

import hashlib
from pathlib import Path

import pytest
from fastapi.testclient import TestClient

from app.config import Settings
from app.main import create_app
from app.releases import ReleaseError, Releases


@pytest.fixture
def folder(tmp_path: Path) -> Path:
    return tmp_path / "releases"


@pytest.fixture
def client(tmp_path: Path, folder: Path) -> TestClient:
    settings = Settings(key_pepper="p" * 40, db_path=tmp_path / "planner.db", releases_dir=folder, agent_backend="mock")
    return TestClient(create_app(settings))


@pytest.fixture
def apk(tmp_path: Path) -> Path:
    path = tmp_path / "built.apk"
    path.write_bytes(b"apk" * 5000)
    return path


def test_no_release_yet(client: TestClient) -> None:
    assert client.get("/v1/app/latest").status_code == 404
    assert client.get("/v1/app/get/android").status_code == 404


def test_published_file_matches_manifest(client: TestClient, folder: Path, apk: Path) -> None:
    Releases(folder).publish("1.3.0", " Новый вид ", {"android": apk})
    release = client.get("/v1/app/latest").json()
    entry = release["files"]["android"]
    assert (release["version"], release["notes"]) == ("1.3.0", "Новый вид")
    got = client.get(f"/v1/app/files/{entry['name']}")
    assert got.status_code == 200
    assert got.headers["content-type"] == "application/vnd.android.package-archive"
    assert len(got.content) == entry["size"]
    assert hashlib.sha256(got.content).hexdigest() == entry["sha256"]


def test_short_link_leads_to_the_file(client: TestClient, folder: Path, apk: Path) -> None:
    Releases(folder).publish("1.3.0", "", {"android": apk})
    answer = client.get("/v1/app/get/android", follow_redirects=False)
    assert (answer.status_code, answer.headers["location"]) == (302, "../files/ZenFlip-1.3.0.apk")
    assert client.get("/v1/app/get/android").content == apk.read_bytes()
    assert client.get("/v1/app/get/linux").status_code == 404


@pytest.mark.parametrize("name", ["latest.json", "..%2Fplanner.db", "%2E%2E%2Fplanner.db", "ZenFlip-9.9.9.apk", ".latest.json.part"])
def test_other_files_are_closed(client: TestClient, folder: Path, apk: Path, name: str) -> None:
    Releases(folder).publish("1.3.0", "", {"android": apk})
    assert client.get(f"/v1/app/files/{name}").status_code == 404


def test_keeps_current_and_previous(folder: Path, apk: Path) -> None:
    store = Releases(folder)
    for version in ("1.3.0", "1.3.1", "1.4.0"):
        store.publish(version, "", {"android": apk})
    assert sorted(p.name for p in folder.iterdir()) == ["ZenFlip-1.3.1.apk", "ZenFlip-1.4.0.apk", "latest.json"]


def test_refuses_wrong_input(folder: Path, apk: Path, tmp_path: Path) -> None:
    store = Releases(folder)
    store.publish("1.10.0", "", {"android": apk})
    for version, files in [
        ("1.9.0", {"android": apk}),
        ("1.11", {"android": apk}),
        ("1.11.0", {}),
        ("1.11.0", {"macos": apk}),
        ("1.11.0", {"ios": apk}),
        ("1.11.0", {"android": tmp_path / "missing.apk"}),
    ]:
        with pytest.raises(ReleaseError):
            store.publish(version, "", files)
    assert store.latest()["version"] == "1.10.0"
    assert store.publish("1.9.0", "", {"android": apk}, force=True)["version"] == "1.9.0"
