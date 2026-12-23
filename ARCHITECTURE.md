# ZenFlip Architecture & QML/C++ Contract

All application backend logic is pure C++20 with Qt 6. QML handles rendering, GPU-accelerated animations, and gesture navigation. XML is used for settings, themes, presets, planner state persistence (`QXmlStreamReader` / `QXmlStreamWriter`), and all vector icons (SVG).

## AppController (`contextProperty: "app"`)

### Clock properties
- `hourText` (QString, `"09"` or `"14"`), `minuteText` (QString, `"05"`), `secondText` (QString, `"37"`)
- `ampmText` (QString, `""` in 24h mode, `"AM"` / `"PM"` in 12h mode)
- `dateText` (QString, e.g. `"Сб, 19 дек"` or localized short date)
- `batteryPercent` (int, `-1` if unavailable, else `0..100`)
- `batteryCharging` (bool)
- `oledOffsetX` (qreal), `oledOffsetY` (qreal) — micro-shift in `[-4, 4]` px every 60 s when `oledShiftEnabled` is true

### Settings properties (all read/write via XML store)
- `is24Hour` (bool, default `true`)
- `showSeconds` (bool, default `false`)
- `showDate` (bool, default `true`)
- `showBattery` (bool, default `true`)
- `flipSoundEnabled` (bool, default `true`)
- `chimeEnabled` (bool, default `false`)
- `oledShiftEnabled` (bool, default `true`)
- `keepScreenOn` (bool, default `true`)
- `ambientDim` (qreal, `0.0..0.7`, default `0.0`)
- `themeId` (QString, default `"amoled"`)
- `availableThemes` (QVariantList of `{id, name, bg, cardTop, cardBottom, cardBorder, text, muted, accent, danger}` plus Material 3 roles `primary`, `onPrimary`, `surfaceContainer`, ...); on Android 12+ the first one is `wallpaper` with the system palette
- `theme` (QVariantMap of active theme colors)
- `pomodoroWorkMin` (int, default `25`)
- `pomodoroShortBreakMin` (int, default `5`)
- `pomodoroLongBreakMin` (int, default `15`)
- `pomodoroRoundsTotal` (int, default `4`)

### Pomodoro properties & methods
- `pomodoroRunning` (bool)
- `pomodoroPhase` (QString: `"work"` | `"short_break"` | `"long_break"`)
- `pomodoroRound` (int, `1..pomodoroRoundsTotal`)
- `pomodoroRemainingSec` (int)
- `pomodoroTotalSec` (int)
- `pomodoroMinuteText` (QString, 2 digits)
- `pomodoroSecondText` (QString, 2 digits)
- `pomodoroProgress` (qreal, `0.0..1.0`)
- `togglePomodoro()`, `resetPomodoro()`, `skipPomodoroPhase()`, `setPomodoroDurations(int work, int shortB, int longB, int rounds)`

### Stopwatch properties & methods
- `stopwatchRunning` (bool)
- `stopwatchMinuteText` (QString)
- `stopwatchSecondText` (QString)
- `stopwatchCentiText` (QString)
- `stopwatchElapsedMs` (qint64)
- `stopwatchLaps` (QVariantList of `{index, lapMs, totalMs, lapText, totalText}`)
- `toggleStopwatch()`, `resetStopwatch()`, `lapStopwatch()`

### Now tab (countdown through today's plan)
- `stage` (QVariantMap `{state, current, upcoming, remainingSec, progress, leftText, rightText, unitText}`), `state` is `"running" | "waiting" | "finished" | "empty"`
- `nowSec` (int, seconds since local midnight), also drives the current-time line on the Day tab
- Logic lives in `app/src/core/StageTimeline.*`: today's blocks and timed calendar events, done blocks are skipped; a chime and a toast mark every switch while the app is open

### Day Planner & ICS Calendar properties & methods
- `selectedDate` (QString, `"YYYY-MM-DD"`)
- `dayBlocks` (QVariantList of `{id, title, startMin, endMin, category, done, notes}`)
- `calendarEvents` (QVariantList of `{id, title, startMin, endMin, allDay, calendarName, color, location}`)
- `tasks` (QVariantList of `{id, title, done, priority, dueDate, estMin}`)
- `calendars` (QVariantList of `{id, name, url, color, enabled, lastSync, lastError, eventCount}`)
- `syncingCalendars` (bool)
- `setSelectedDate(QString isoDate)`, `shiftSelectedDate(int days)`
- `addBlock(QString title, int startMin, int endMin, QString category, QString notes)`
- `updateBlock(QString id, QString title, int startMin, int endMin, QString category, bool done, QString notes)`
- `toggleBlockDone(QString id)`, `deleteBlock(QString id)`
- `addTask(QString title, int priority, QString dueDate, int estMin)`
- `toggleTaskDone(QString id)`, `deleteTask(QString id)`
- `addCalendar(QString name, QString url, QString color)`, `toggleCalendar(QString id)`, `removeCalendar(QString id)`, `syncCalendars()`

### AI Planner Chat properties & methods
- `chatMessages` (QVariantList of `{id, role, text, timestamp, model, fallbackUsed, actions, appliedState}`)
  - `actions` is a list of `{id, type, summary, payload}` where `type` is `"add_block" | "update_block" | "delete_block" | "add_task" | "toggle_task" | "delete_task"`
  - `appliedState` is `"none" | "pending" | "applied" | "dismissed"`, and for edits made on the server `"remote" | "undone"` (`id` is the edit id)
- `chatBusy` (bool)
- `chatError` (QString)
- `quotaRemaining` (int, `-1` if unknown)
- `quotaLimit` (int, `-1` if unknown)
- `lastModelUsed` (QString)
- `sendChatMessage(QString text)`
- `applyProposal(QString messageId)`, `dismissProposal(QString messageId)`
- `clearChatHistory()`
- `undoEdit(QString editId)`

### Pairing and plan sync
- `paired` (bool), `pairing` (bool), `pairError` (QString), `accountName` (QString), `serverHost` (QString)
- `syncState` (QString: `"off" | "syncing" | "ok" | "offline" | "revoked"`), `syncMessage` (QString)
- `pairWithLink(QString text)`, `pasteLink()` (from the clipboard), `unpair()`, `syncPlanNow()`
- `pendingLinkHost` (QString): host of a link opened from outside the app; nothing is sent until `confirmPendingLink()`, `dismissPendingLink()` drops it
- The device key lives only in `api_key.secret` (0600) and is never exposed to QML

`PlanSync` (`app/src/core/PlanSync.*`) sends local edits 0.7 s after the last one, then waits on `GET /v1/changes`. `PlannerStore` keeps the list of unsent edits in `planner.xml`, so they survive a restart. Every edit carries its age, the later edit wins, the phone clock does not matter. In the background the app stops waiting and syncs again when it returns. Calendar subscriptions and the chat stay on the phone.

Block categories: `deep`, `study`, `meeting`, `sport`, `health`, `routine`, `rest`, `other`. Task priority: `1..3`, 3 is the most important.

### Audio, XML & Utility methods
- `playFlipSound()`, `playChime()`, `setTheme(QString themeId)`
- `exportXml(QString path)` (bool), `importXml(QString path)` (bool)
- `setScreenshotState(int viewIndex, QString scene, bool triggerFlip)` — helper for headless visual verification (also invocable from CLI `--screenshot-dir`)
- Signals: `settingsChanged()`, `toastRequested(QString message, QString kind)`, `hourChimed()`, `pomodoroPhaseFinished(QString phase)`, `forceFlipRequested()`

### Screen and updates
- `safeArea` (QVariantMap `{left, top, right, bottom, bar, keyboard}`, dp): cutouts, system bar height and the on-screen keyboard; empty on desktop
- `appVersion`, `updateAvailable`, `updateVersion`, `updateNotes`, `updateState` (`"idle" | "checking" | "available" | "downloading" | "permission" | "installing" | "error"`), `updateMessage`, `updateProgress`
- `checkUpdate()`, `installUpdate()`, signal `updateFound(QString version)`
- Logic: `app/src/core/Updater.*`; Android side: `app/src/core/Platform.*` and `app/android/src/io/zenflip/app/Device.java`

## QML layout
- `Main.qml`: pager with 7 pages (`Stopwatch`, `Clock`, `Pomodoro`, `Now`, `Day`, `Tasks`, `Chat`), navigation bar or rail, sheets, snackbar. Pages get `insetLeft/Top/Right/Bottom` and never look at the bars themselves.
- `Theme.qml`: colour roles, type scale, corners, motion curves. Text roles are called `textOnSurface`, `textOnPrimary` and so on: QML reads names like `onSurface` as signal handlers and returns nothing for them.
- `components/`: `AppText`, `AppButton`, `AppField`, `ListRow`, `Segments`, `SheetDrawer` and others; screens use only these, without own fonts or colours.
- Icons: `AmbientIcon` asks for `image://icon/<name>/<AARRGGBB>`, `IconProvider` (`src/IconProvider.cpp`) paints the SVG in that colour. Shader effects are avoided, on Android they drew nothing. Icons go to the GPU as separate RGBA textures: Qt's shared atlas is BGRA, and some drivers (the Android emulator on a Mac GPU) show it as black squares.
- Page gestures switch off while a sheet is open (`covered`), otherwise the page takes the finger from the sheet's list.

## Planner API Server Contract (HTTPS JSON, Bearer token)
- `GET /v1/health` -> `{"ok": true, "default_model": "gemini-helium", "fallback_model": "claude-sonnet-5-5"}` (no auth, no internals)
- `GET /link` -> page that opens `zenflip://pair?link=...`; the token stays after `#` and never reaches the server log
- `POST /v1/pair` `{"token": "zfl_...", "device": "Pixel"}` -> `{"key", "person_id", "name", "role"}` (no auth, the link works once within 24 hours)
- `POST /v1/unpair` (Bearer key)
- `POST /v1/sync` (Bearer key) `{"since": 12, "timezone": "Europe/Moscow", "changes": [{"kind": "block|task", "id", "day", "age_ms", "data": {...} | null}]}` -> `{"rev", "more", "refused", "items", "edits"}`; `data: null` means deleted
- `GET /v1/changes?since=12` (Bearer key) -> `{"rev"}`, answers as soon as the plan changes or after 25 s
- `POST /v1/edits/{id}/undo` (Bearer key)
- `GET /v1/me` (Bearer key) -> `{"key_id": "...", "label": "...", "status": "active", "requests_today": 3, "requests_limit_day": 120, "tokens_today": 4200, "tokens_limit_day": 150000}`
- `GET /v1/app/latest` -> `{"version", "notes", "files": {"android|macos|windows": {"name", "sha256", "size"}}}`, 404 when nothing is published (no auth)
- `GET /v1/app/files/{name}` -> the file; `GET /v1/app/get/{android|macos|windows}` -> redirect to the current file (no auth)
- `POST /v1/plan` (Bearer key)
  - Request JSON:
    ```json
    {
      "message": "string (1..4000)",
      "date": "YYYY-MM-DD",
      "timezone": "Europe/Moscow",
      "context": {
        "blocks": [...],
        "calendar_events": [...],
        "tasks": [...]
      },
      "history": [{"role": "user|assistant", "content": "..."}]
    }
    ```
  - Response JSON:
    ```json
    {
      "reply": "string",
      "model": "gemini-helium",
      "fallback_used": false,
      "actions": [
        {"type": "add_block", "title": "...", "start_min": 600, "end_min": 690, "category": "deep", "notes": ""}
      ],
      "usage": {"requests_today": 4, "requests_limit_day": 120, "tokens_today": 5100, "tokens_limit_day": 150000}
    }
    ```
