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
- `availableThemes` (QVariantList of `{id, name, bg, cardTop, cardBottom, cardBorder, text, muted, accent, danger}`)
- `theme` (QVariantMap of active theme colors)
- `apiBaseUrl` (QString, default `""`)
- `hasApiKey` (bool — never exposes raw key to QML logs!)
- `apiKeyMasked` (QString, e.g. `"zfc_ab12...••••"`)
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
  - `appliedState` is `"none" | "pending" | "applied" | "dismissed"`
- `chatBusy` (bool)
- `chatError` (QString)
- `quotaRemaining` (int, `-1` if unknown)
- `quotaLimit` (int, `-1` if unknown)
- `lastModelUsed` (QString)
- `sendChatMessage(QString text)`
- `applyProposal(QString messageId)`, `dismissProposal(QString messageId)`
- `clearChatHistory()`
- `setApiConfig(QString baseUrl, QString apiKey)` (if `apiKey` is empty, keeps existing key)
- `clearApiKey()`
- `testApiConnection()`
- `connectionStatus` (QString: `"" | "ok" | "error" | "checking"`), `connectionMessage` (QString)

### Audio, XML & Utility methods
- `playFlipSound()`, `playChime()`, `setTheme(QString themeId)`
- `exportXml(QString path)` (bool), `importXml(QString path)` (bool)
- `setScreenshotState(int viewIndex, bool settingsOpen, bool triggerFlip)` — helper for headless visual verification (also invocable from CLI `--screenshot-dir`)
- Signals: `settingsChanged()`, `toastRequested(QString message, QString kind)`, `hourChimed()`, `pomodoroPhaseFinished(QString phase)`, `forceFlipRequested()`

## Planner API Server Contract (HTTPS JSON, Bearer token)
- `GET /v1/health` -> `{"ok": true, "default_model": "gemini-helium", "fallback_model": "claude-sonnet-5-5"}` (no auth, no internals)
- `GET /v1/me` (Bearer key) -> `{"key_id": "...", "label": "...", "status": "active", "requests_today": 3, "requests_limit_day": 120, "tokens_today": 4200, "tokens_limit_day": 150000}`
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
