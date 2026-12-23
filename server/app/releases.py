from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import shutil
from pathlib import Path
from typing import Any

PLATFORMS = {"android": ".apk", "macos": ".dmg", "windows": ".exe"}
MEDIA_TYPES = {
    ".apk": "application/vnd.android.package-archive",
    ".dmg": "application/x-apple-diskimage",
    ".exe": "application/vnd.microsoft.portable-executable",
}
VERSION = re.compile(r"\d{1,4}\.\d{1,4}\.\d{1,4}")
FILE_NAME = re.compile(r"ZenFlip-\d{1,4}\.\d{1,4}\.\d{1,4}\.(apk|dmg|exe)")
MAX_NOTES = 2000


class ReleaseError(ValueError):
    pass


def version_key(version: str) -> tuple[int, ...]:
    return tuple(int(part) for part in version.split("."))


class Releases:
    def __init__(self, folder: Path) -> None:
        self.folder = folder
        self.manifest = folder / "latest.json"

    def latest(self) -> dict[str, Any] | None:
        try:
            return json.loads(self.manifest.read_text("utf-8"))
        except FileNotFoundError:
            return None

    def file(self, name: str) -> Path | None:
        if not FILE_NAME.fullmatch(name):
            return None
        path = self.folder / name
        return path if path.is_file() else None

    def file_for(self, platform: str) -> str | None:
        release = self.latest() or {}
        return release.get("files", {}).get(platform, {}).get("name")

    def publish(self, version: str, notes: str, sources: dict[str, Path], force: bool = False) -> dict[str, Any]:
        if not VERSION.fullmatch(version):
            raise ReleaseError("Версия нужна в виде 1.3.0")
        if not sources:
            raise ReleaseError("Нужен хотя бы один файл")
        current = self.latest()
        if current and not force and version_key(version) < version_key(current["version"]):
            raise ReleaseError(f"На сервере уже версия {current['version']}")
        for platform, source in sources.items():
            if platform not in PLATFORMS:
                raise ReleaseError(f"Неизвестная платформа {platform}")
            if source.suffix != PLATFORMS[platform]:
                raise ReleaseError(f"Для {platform} нужен файл {PLATFORMS[platform]}")
            if not source.is_file():
                raise ReleaseError(f"Нет файла {source}")

        self.folder.mkdir(parents=True, exist_ok=True)
        files: dict[str, Any] = {}
        for platform, source in sources.items():
            name = f"ZenFlip-{version}{PLATFORMS[platform]}"
            part = self.folder / f".{name}.part"
            shutil.copyfile(source, part)
            with part.open("rb") as copied:
                digest = hashlib.file_digest(copied, "sha256").hexdigest()
            files[platform] = {"name": name, "sha256": digest, "size": part.stat().st_size}
            os.replace(part, self.folder / name)

        release = {"version": version, "notes": notes.strip()[:MAX_NOTES], "files": files}
        draft = self.folder / ".latest.json.part"
        draft.write_text(json.dumps(release, ensure_ascii=False, indent=1), "utf-8")
        os.replace(draft, self.manifest)
        self._drop_old(current, release)
        return release

    def _drop_old(self, *kept: dict[str, Any] | None) -> None:
        names = {file["name"] for release in kept if release for file in release["files"].values()}
        for path in self.folder.iterdir():
            if FILE_NAME.fullmatch(path.name) and path.name not in names:
                path.unlink()


def main() -> None:
    parser = argparse.ArgumentParser(prog="python -m app.releases", description="Выложить новую версию ZenFlip для приложений")
    parser.add_argument("version")
    parser.add_argument("files", nargs="+", metavar="platform=path", help="android=ZenFlip.apk macos=ZenFlip.dmg windows=ZenFlip-Setup.exe")
    parser.add_argument("--dir", type=Path, required=True, help="папка с выпусками")
    parser.add_argument("--notes", default="", help="что нового, одной-двумя фразами")
    parser.add_argument("--force", action="store_true", help="разрешить вернуть старую версию")
    args = parser.parse_args()
    sources = {}
    for pair in args.files:
        platform, _, path = pair.partition("=")
        sources[platform] = Path(path)
    try:
        release = Releases(args.dir).publish(args.version, args.notes, sources, args.force)
    except ReleaseError as exc:
        parser.error(str(exc))
    print(json.dumps(release, ensure_ascii=False, indent=1))


if __name__ == "__main__":
    main()
