<img src="app/resources/logo/zenflip.svg" alt="ZenFlip logo" width="128">

# ZenFlip

Minimalist AMOLED flip clock, Pomodoro focus timer, stopwatch, day planner, and optional AI planner chat built with **C++20 + Qt 6 Quick (QML) + XML**.

All application backend logic is written strictly in C++20. The desktop and mobile app works completely offline without any server or subscriptions. The optional `server/` directory keeps a shared copy of the plan, answers in the planner chat and lets Claude on the same machine read and edit the plan.

## Features

- **Pure `#000000` AMOLED background** with 4 XML-defined themes (`amoled`, `carbon`, `amber`, `ink`) and subtle OLED burn-in pixel shift.
- **3D split-flap animation** in both portrait and landscape layouts.
- **Synthesized flip click and hourly chime** generated directly in C++ (no external audio files).
- **Now tab**: countdown to the end of the current block of today's plan, the next blocks, a chime at every switch; the Day timeline marks the current moment with a line.
- **Gesture-first navigation**:
  - Swipe left/right: `Stopwatch` <-> `Clock` <-> `Pomodoro` <-> `Now` <-> `Day` <-> `Planner`
  - Swipe up: open Settings sheet
  - Swipe down: dim screen (on Clock) or close sheets
  - Tap: show/hide HUD on Clock, start/pause on Stopwatch, show/hide the buttons on a running Pomodoro
  - Long press: quick actions pill on Clock, reset on Stopwatch, edit block on Day timeline
- **Day planner & `.ics` calendar sync**: RFC 5545 parser in C++ with `RRULE`, `EXDATE`, `TZID`, all-day events, SSRF validation, and atomic XML persistence.
- **Pairing by link**: the server owner makes a one-time link, the phone opens or pastes it, no keys to type. Every person has a separate plan, several phones of one person share it, edits made offline are sent later.
- **Edits by Claude**: a tool server (`server/app/mcp_server.py`) lets Claude change the owner's plan. The change appears in the app within seconds and has an undo button.
- **Optional AI planner chat**: strict rate and budget limits, proposed action confirmation cards (no silent schedule edits), default `gemini-helium` with fallback to `claude-sonnet-5-5`.
- **Custom vector SVG icons** (24+ minimalist icons bundled in Qt resources).

## Project layout

```
app/        Qt 6 Quick + C++20 application, XML themes, SVG icons, Android manifest
tests/      QtTest unit tests (engines, XML store, ICS parser, API client, plan sync)
installer/  Windows NSIS script and macOS Info.plist
server/     Optional FastAPI + SQLite WAL server: pairing, plan sync, planner chat, tools for Claude
```

## Build (Linux / macOS / Windows)

Requirements: CMake 3.22+, Ninja or Make, C++20 compiler, Qt 6.5+ (`Core`, `Gui`, `Qml`, `Quick`, `Network`, `Svg`, optional `Multimedia`, `Test`).

```bash
cmake -S . -B build -G Ninja -DBUILD_TESTING=ON
cmake --build build --parallel
ctest --test-dir build --output-on-failure
./build/app/ZenFlip
```

Headless UI verification mode:

```bash
./build/app/ZenFlip --screenshot-dir ./screenshots
```

## Cross-platform CI/CD

GitHub Actions workflows in `.github/workflows/`:

- `ci-linux.yml`: builds app, runs `ctest`, checks QML lint on every push/PR.
- `release-windows.yml`: builds Windows release, bundles Qt runtime with `windeployqt`, packages NSIS installer and portable ZIP.
- `release-macos.yml`: builds macOS `.app`, bundles frameworks with `macdeployqt`, packages `.dmg`.
- `release-android.yml`: builds Android `arm64-v8a` APK with Qt 6 for Android and signs it with the key from the repository secrets `ANDROID_KEYSTORE_BASE64` (PKCS12 store, alias `zenflip`) and `ANDROID_KEYSTORE_PASSWORD`. Without the secrets the APK gets a one-time key, so it cannot update an installed app.

Trigger release installers by pushing a tag (`v1.2.0`) or running the workflow manually.

## Security model (AI planner server)

See [server/README.md](server/README.md) for deployment instructions, pairing links, rate limits, brute-force IP ban, and audit log hygiene. Never commit `.env`, `.key`, `.db`, or personal `.ics` URLs.
