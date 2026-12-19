#include "AppController.h"

#include <QDate>
#include <QFile>
#include <QSaveFile>
#include <QTimeZone>
#include <QXmlStreamReader>
#include <QXmlStreamWriter>

namespace zenflip {

AppController::AppController(const QString& dataDir, QObject* parent)
    : QObject(parent)
    , m_config(dataDir)
    , m_planner(m_config.storageDir()) {
    m_config.load();
    m_planner.load();

    const AppSettings& s = m_config.settings();
    m_themes.setTheme(s.themeId);
    m_clock.setIs24Hour(s.is24Hour);
    m_clock.setOledShiftEnabled(s.oledShiftEnabled);
    m_pomodoro.setDurations(s.pomodoroWorkMin, s.pomodoroShortBreakMin, s.pomodoroLongBreakMin, s.pomodoroRoundsTotal);

    connect(&m_clock, &ClockEngine::timeChanged, this, &AppController::clockChanged);
    connect(&m_clock, &ClockEngine::batteryChanged, this, &AppController::batteryChanged);
    connect(&m_clock, &ClockEngine::oledOffsetChanged, this, &AppController::oledOffsetChanged);
    connect(&m_clock, &ClockEngine::minuteChanged, this, [this]() {
        if (m_config.settings().flipSoundEnabled) {
            m_sound.playFlip();
        }
    });
    connect(&m_clock, &ClockEngine::hourChanged, this, [this]() {
        if (m_config.settings().chimeEnabled) {
            m_sound.playChime();
            emit hourChimed();
        }
    });

    connect(&m_themes, &ThemeManager::themeChanged, this, &AppController::settingsChanged);
    connect(&m_pomodoro, &PomodoroEngine::stateChanged, this, &AppController::pomodoroChanged);
    connect(&m_pomodoro, &PomodoroEngine::phaseFinished, this, [this](const QString& phase) {
        if (m_config.settings().chimeEnabled || m_config.settings().flipSoundEnabled) {
            m_sound.playChime();
        }
        emit pomodoroPhaseFinished(phase);
    });
    connect(&m_stopwatch, &StopwatchEngine::stateChanged, this, &AppController::stopwatchChanged);
    connect(&m_planner, &PlannerStore::dataChanged, this, [this]() {
        emit plannerChanged();
        emit chatChanged();
    });

    m_clock.start();
}

QString AppController::hourText() const { return m_clock.hourText(); }
QString AppController::minuteText() const { return m_clock.minuteText(); }
QString AppController::secondText() const { return m_clock.secondText(); }
QString AppController::ampmText() const { return m_clock.ampmText(); }
QString AppController::dateText() const { return m_clock.dateText(); }
int AppController::batteryPercent() const { return m_clock.batteryPercent(); }
bool AppController::batteryCharging() const { return m_clock.batteryCharging(); }
qreal AppController::oledOffsetX() const { return m_clock.oledOffsetX(); }
qreal AppController::oledOffsetY() const { return m_clock.oledOffsetY(); }

bool AppController::is24Hour() const { return m_config.settings().is24Hour; }
bool AppController::showSeconds() const { return m_config.settings().showSeconds; }
bool AppController::showDate() const { return m_config.settings().showDate; }
bool AppController::showBattery() const { return m_config.settings().showBattery; }
bool AppController::flipSoundEnabled() const { return m_config.settings().flipSoundEnabled; }
bool AppController::chimeEnabled() const { return m_config.settings().chimeEnabled; }
bool AppController::oledShiftEnabled() const { return m_config.settings().oledShiftEnabled; }
bool AppController::keepScreenOn() const { return m_config.settings().keepScreenOn; }
qreal AppController::ambientDim() const { return m_config.settings().ambientDim; }
QString AppController::themeId() const { return m_themes.themeId(); }
QVariantList AppController::availableThemes() const { return m_themes.availableThemes(); }
QVariantMap AppController::theme() const { return m_themes.currentTheme(); }
QString AppController::apiBaseUrl() const { return m_config.settings().apiBaseUrl; }
bool AppController::hasApiKey() const { return m_config.hasApiKey(); }
QString AppController::apiKeyMasked() const { return m_config.apiKeyMasked(); }
int AppController::pomodoroWorkMin() const { return m_config.settings().pomodoroWorkMin; }
int AppController::pomodoroShortBreakMin() const { return m_config.settings().pomodoroShortBreakMin; }
int AppController::pomodoroLongBreakMin() const { return m_config.settings().pomodoroLongBreakMin; }
int AppController::pomodoroRoundsTotal() const { return m_config.settings().pomodoroRoundsTotal; }

void AppController::setIs24Hour(bool value) {
    if (m_config.settings().is24Hour == value) return;
    m_config.mutableSettings().is24Hour = value;
    m_clock.setIs24Hour(value);
    saveSettingsAndNotify();
}

void AppController::setShowSeconds(bool value) {
    if (m_config.settings().showSeconds == value) return;
    m_config.mutableSettings().showSeconds = value;
    saveSettingsAndNotify();
}

void AppController::setShowDate(bool value) {
    if (m_config.settings().showDate == value) return;
    m_config.mutableSettings().showDate = value;
    saveSettingsAndNotify();
}

void AppController::setShowBattery(bool value) {
    if (m_config.settings().showBattery == value) return;
    m_config.mutableSettings().showBattery = value;
    saveSettingsAndNotify();
}

void AppController::setFlipSoundEnabled(bool value) {
    if (m_config.settings().flipSoundEnabled == value) return;
    m_config.mutableSettings().flipSoundEnabled = value;
    saveSettingsAndNotify();
}

void AppController::setChimeEnabled(bool value) {
    if (m_config.settings().chimeEnabled == value) return;
    m_config.mutableSettings().chimeEnabled = value;
    saveSettingsAndNotify();
}

void AppController::setOledShiftEnabled(bool value) {
    if (m_config.settings().oledShiftEnabled == value) return;
    m_config.mutableSettings().oledShiftEnabled = value;
    m_clock.setOledShiftEnabled(value);
    saveSettingsAndNotify();
}

void AppController::setKeepScreenOn(bool value) {
    if (m_config.settings().keepScreenOn == value) return;
    m_config.mutableSettings().keepScreenOn = value;
    saveSettingsAndNotify();
}

void AppController::setAmbientDim(qreal value) {
    const qreal clamped = qBound(0.0, value, 0.7);
    if (qFuzzyCompare(m_config.settings().ambientDim, clamped)) return;
    m_config.mutableSettings().ambientDim = clamped;
    saveSettingsAndNotify();
}

bool AppController::pomodoroRunning() const { return m_pomodoro.running(); }
QString AppController::pomodoroPhase() const { return m_pomodoro.phase(); }
int AppController::pomodoroRound() const { return m_pomodoro.round(); }
int AppController::pomodoroRemainingSec() const { return m_pomodoro.remainingSec(); }
int AppController::pomodoroTotalSec() const { return m_pomodoro.totalSec(); }
QString AppController::pomodoroMinuteText() const { return m_pomodoro.minuteText(); }
QString AppController::pomodoroSecondText() const { return m_pomodoro.secondText(); }
qreal AppController::pomodoroProgress() const { return m_pomodoro.progress(); }

void AppController::togglePomodoro() { m_pomodoro.toggle(); }
void AppController::resetPomodoro() { m_pomodoro.reset(); }
void AppController::skipPomodoroPhase() { m_pomodoro.skipPhase(); }

void AppController::setPomodoroDurations(int work, int shortB, int longB, int rounds) {
    m_pomodoro.setDurations(work, shortB, longB, rounds);
    auto& s = m_config.mutableSettings();
    s.pomodoroWorkMin = m_pomodoro.workMin();
    s.pomodoroShortBreakMin = m_pomodoro.shortBreakMin();
    s.pomodoroLongBreakMin = m_pomodoro.longBreakMin();
    s.pomodoroRoundsTotal = m_pomodoro.roundsTotal();
    saveSettingsAndNotify();
}

bool AppController::stopwatchRunning() const { return m_stopwatch.running(); }
QString AppController::stopwatchMinuteText() const { return m_stopwatch.minuteText(); }
QString AppController::stopwatchSecondText() const { return m_stopwatch.secondText(); }
QString AppController::stopwatchCentiText() const { return m_stopwatch.centiText(); }
qint64 AppController::stopwatchElapsedMs() const { return m_stopwatch.elapsedMs(); }
QVariantList AppController::stopwatchLaps() const { return m_stopwatch.laps(); }

void AppController::toggleStopwatch() { m_stopwatch.toggle(); }
void AppController::resetStopwatch() { m_stopwatch.reset(); }
void AppController::lapStopwatch() { m_stopwatch.lap(); }

QString AppController::selectedDate() const { return m_planner.selectedDate(); }
QVariantList AppController::dayBlocks() const { return m_planner.dayBlocksForSelected(); }
QVariantList AppController::calendarEvents() const { return m_planner.calendarEventsForSelected(currentTimeZoneId()); }
QVariantList AppController::tasks() const { return m_planner.tasksList(); }
QVariantList AppController::calendars() const { return m_planner.calendarsList(); }
bool AppController::syncingCalendars() const { return m_syncingCalendars; }

void AppController::setSelectedDate(const QString& isoDate) { m_planner.setSelectedDate(isoDate); }
void AppController::shiftSelectedDate(int days) { m_planner.shiftSelectedDate(days); }

void AppController::addBlock(const QString& title, int startMin, int endMin, const QString& category, const QString& notes) {
    if (m_planner.addBlock(title, startMin, endMin, category, notes).isEmpty()) {
        emit toastRequested(QStringLiteral("Укажите название блока"), QStringLiteral("error"));
        return;
    }
    emit toastRequested(QStringLiteral("Блок добавлен"), QStringLiteral("ok"));
}

void AppController::updateBlock(const QString& id, const QString& title, int startMin, int endMin, const QString& category, bool done, const QString& notes) {
    if (!m_planner.updateBlock(id, title, startMin, endMin, category, done, notes)) {
        emit toastRequested(QStringLiteral("Не удалось обновить блок"), QStringLiteral("error"));
    }
}

void AppController::toggleBlockDone(const QString& id) { m_planner.toggleBlockDone(id); }
void AppController::deleteBlock(const QString& id) { m_planner.deleteBlock(id); }

void AppController::addTask(const QString& title, int priority, const QString& dueDate, int estMin) {
    if (m_planner.addTask(title, priority, dueDate, estMin).isEmpty()) {
        emit toastRequested(QStringLiteral("Укажите название задачи"), QStringLiteral("error"));
    }
}

void AppController::toggleTaskDone(const QString& id) { m_planner.toggleTaskDone(id); }
void AppController::deleteTask(const QString& id) { m_planner.deleteTask(id); }

void AppController::addCalendar(const QString& name, const QString& url, const QString& color) {
    QString normalized;
    QString err;
    if (!IcsParser::validateIcsUrl(url, &normalized, &err, false)) {
        emit toastRequested(err, QStringLiteral("error"));
        return;
    }
    const QString id = m_planner.addCalendar(name, normalized, color);
    if (id.isEmpty()) {
        emit toastRequested(QStringLiteral("Укажите название и ссылку календаря"), QStringLiteral("error"));
        return;
    }
    emit toastRequested(QStringLiteral("Календарь добавлен"), QStringLiteral("ok"));
    syncCalendars();
}

void AppController::toggleCalendar(const QString& id) { m_planner.toggleCalendar(id); }
void AppController::removeCalendar(const QString& id) { m_planner.removeCalendar(id); }

void AppController::syncCalendars() {
    const QVector<CalendarSource> sources = m_planner.enabledCalendars();
    if (sources.isEmpty()) {
        emit toastRequested(QStringLiteral("Нет активных календарей"), QStringLiteral("info"));
        return;
    }
    if (m_syncingCalendars) {
        return;
    }
    m_syncingCalendars = true;
    m_pendingCalSyncs = sources.size();
    emit syncingCalendarsChanged();

    const QString tzId = currentTimeZoneId();
    for (const CalendarSource& cal : sources) {
        const QString calId = cal.id;
        m_ics.fetchIcs(cal.url, [this, calId, tzId](bool ok, const QString& body, const QString& error) {
            if (ok) {
                const QVector<IcsEvent> events = IcsParser::parseIcs(body, tzId);
                m_planner.setCalendarSyncResult(calId, true, events, QString());
            } else {
                m_planner.setCalendarSyncResult(calId, false, {}, error);
            }
            --m_pendingCalSyncs;
            if (m_pendingCalSyncs <= 0) {
                m_pendingCalSyncs = 0;
                m_syncingCalendars = false;
                emit syncingCalendarsChanged();
                emit toastRequested(QStringLiteral("Синхронизация завершена"), QStringLiteral("ok"));
            }
        });
    }
}

QVariantList AppController::chatMessages() const { return m_planner.chatMessagesList(); }
bool AppController::chatBusy() const { return m_chatBusy; }
QString AppController::chatError() const { return m_chatError; }
int AppController::quotaRemaining() const { return m_quotaRemaining; }
int AppController::quotaLimit() const { return m_quotaLimit; }
QString AppController::lastModelUsed() const { return m_lastModelUsed; }
QString AppController::connectionStatus() const { return m_connectionStatus; }
QString AppController::connectionMessage() const { return m_connectionMessage; }

void AppController::sendChatMessage(const QString& text) {
    const QString cleaned = text.trimmed();
    if (cleaned.isEmpty() || m_chatBusy) {
        return;
    }
    m_chatError.clear();
    m_planner.appendChatMessage(QStringLiteral("user"), cleaned);

    if (m_config.settings().apiBaseUrl.isEmpty() || !m_config.hasApiKey()) {
        m_chatError = QStringLiteral("Настройте адрес сервера и API-ключ в настройках");
        emit chatChanged();
        emit toastRequested(m_chatError, QStringLiteral("error"));
        return;
    }

    m_chatBusy = true;
    emit chatChanged();

    m_api.sendPlan(
        m_config.settings().apiBaseUrl,
        m_config.apiKey(),
        cleaned,
        m_planner.selectedDate(),
        currentTimeZoneId(),
        m_planner.dayBlocksForSelected(),
        m_planner.calendarEventsForSelected(currentTimeZoneId()),
        m_planner.tasksList(),
        m_planner.recentHistoryForApi(12),
        [this](const ApiPlanResult& res) {
            m_chatBusy = false;
            if (!res.ok) {
                m_chatError = res.error;
                emit chatChanged();
                emit toastRequested(res.error, QStringLiteral("error"));
                return;
            }
            m_chatError.clear();
            m_lastModelUsed = res.model;
            applyUsage(res.usage);
            const QString state = res.actions.isEmpty() ? QStringLiteral("none") : QStringLiteral("pending");
            m_planner.appendChatMessage(
                QStringLiteral("assistant"),
                res.reply,
                res.model,
                res.fallbackUsed,
                res.actions,
                state);
            emit chatChanged();
        });
}

void AppController::applyProposal(const QString& messageId) {
    if (m_planner.applyProposal(messageId)) {
        emit toastRequested(QStringLiteral("Предложение применено"), QStringLiteral("ok"));
    }
}

void AppController::dismissProposal(const QString& messageId) {
    if (m_planner.dismissProposal(messageId)) {
        emit toastRequested(QStringLiteral("Предложение отклонено"), QStringLiteral("info"));
    }
}

void AppController::clearChatHistory() {
    m_planner.clearChatHistory();
    m_chatError.clear();
    emit chatChanged();
}

void AppController::setApiConfig(const QString& baseUrl, const QString& apiKey) {
    const QString trimmedUrl = baseUrl.trimmed();
    if (!trimmedUrl.isEmpty()) {
        QString normalized;
        QString err;
        if (!PlannerApiClient::validateApiBaseUrl(trimmedUrl, &normalized, &err)) {
            m_connectionStatus = QStringLiteral("error");
            m_connectionMessage = err;
            emit connectionChanged();
            emit toastRequested(err, QStringLiteral("error"));
            return;
        }
        m_config.mutableSettings().apiBaseUrl = normalized;
    } else {
        m_config.mutableSettings().apiBaseUrl.clear();
    }

    const QString trimmedKey = apiKey.trimmed();
    if (!trimmedKey.isEmpty()) {
        if (!m_config.setApiKey(trimmedKey)) {
            emit toastRequested(QStringLiteral("Не удалось сохранить API-ключ"), QStringLiteral("error"));
            return;
        }
    }
    m_config.save();
    emit settingsChanged();
    emit toastRequested(QStringLiteral("Настройки API сохранены"), QStringLiteral("ok"));
}

void AppController::clearApiKey() {
    m_config.clearApiKey();
    m_quotaRemaining = -1;
    m_quotaLimit = -1;
    m_connectionStatus.clear();
    m_connectionMessage.clear();
    emit settingsChanged();
    emit chatChanged();
    emit connectionChanged();
    emit toastRequested(QStringLiteral("API-ключ удалён"), QStringLiteral("info"));
}

void AppController::testApiConnection() {
    m_connectionStatus = QStringLiteral("checking");
    m_connectionMessage = QStringLiteral("Проверка соединения...");
    emit connectionChanged();

    m_api.testConnection(
        m_config.settings().apiBaseUrl,
        m_config.apiKey(),
        [this](const ApiHealthResult& res) {
            m_connectionStatus = res.ok ? QStringLiteral("ok") : QStringLiteral("error");
            m_connectionMessage = res.message;
            if (res.ok) {
                if (!res.defaultModel.isEmpty() && m_lastModelUsed.isEmpty()) {
                    m_lastModelUsed = res.defaultModel;
                }
                applyUsage(res.usage);
            }
            emit connectionChanged();
            emit chatChanged();
        });
}

void AppController::playFlipSound() {
    if (m_config.settings().flipSoundEnabled) {
        m_sound.playFlip();
    }
}

void AppController::playChime() {
    m_sound.playChime();
}

void AppController::setTheme(const QString& themeId) {
    if (!m_themes.setTheme(themeId)) {
        return;
    }
    m_config.mutableSettings().themeId = m_themes.themeId();
    m_config.save();
    emit settingsChanged();
}

bool AppController::exportXml(const QString& path) {
    const QString localPath = XmlConfigStore::normalizeFilePath(path);
    if (localPath.isEmpty()) {
        return false;
    }
    QSaveFile file(localPath);
    if (!file.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        emit toastRequested(QStringLiteral("Не удалось экспортировать XML"), QStringLiteral("error"));
        return false;
    }
    QXmlStreamWriter xml(&file);
    xml.setAutoFormatting(true);
    xml.setAutoFormattingIndent(2);
    xml.writeStartDocument();
    xml.writeStartElement(QStringLiteral("zenflipExport"));
    xml.writeAttribute(QStringLiteral("version"), QStringLiteral("1"));
    m_config.writeSettingsElement(xml);
    m_planner.writePlannerElement(xml);
    xml.writeEndElement();
    xml.writeEndDocument();
    if (!file.commit()) {
        emit toastRequested(QStringLiteral("Не удалось записать XML"), QStringLiteral("error"));
        return false;
    }
    emit toastRequested(QStringLiteral("XML экспортирован"), QStringLiteral("ok"));
    return true;
}

bool AppController::importXml(const QString& path) {
    const QString localPath = XmlConfigStore::normalizeFilePath(path);
    QFile file(localPath);
    if (localPath.isEmpty() || !file.open(QIODevice::ReadOnly)) {
        emit toastRequested(QStringLiteral("Не удалось открыть XML"), QStringLiteral("error"));
        return false;
    }
    QXmlStreamReader xml(&file);
    bool gotSettings = false;
    bool gotPlanner = false;
    while (!xml.atEnd()) {
        if (xml.readNext() != QXmlStreamReader::StartElement) {
            continue;
        }
        if (xml.name() == QLatin1String("settings")) {
            gotSettings = m_config.readSettingsElement(xml);
        } else if (xml.name() == QLatin1String("planner")) {
            gotPlanner = m_planner.readPlannerElement(xml);
        }
    }
    if (xml.hasError() || (!gotSettings && !gotPlanner)) {
        emit toastRequested(QStringLiteral("Некорректный формат XML"), QStringLiteral("error"));
        return false;
    }
    if (gotSettings) {
        m_themes.setTheme(m_config.settings().themeId);
        m_clock.setIs24Hour(m_config.settings().is24Hour);
        m_clock.setOledShiftEnabled(m_config.settings().oledShiftEnabled);
        m_pomodoro.setDurations(
            m_config.settings().pomodoroWorkMin,
            m_config.settings().pomodoroShortBreakMin,
            m_config.settings().pomodoroLongBreakMin,
            m_config.settings().pomodoroRoundsTotal);
        m_config.save();
        emit settingsChanged();
    }
    if (gotPlanner) {
        m_planner.save();
        emit plannerChanged();
        emit chatChanged();
    }
    emit toastRequested(QStringLiteral("XML импортирован"), QStringLiteral("ok"));
    return true;
}

void AppController::setScreenshotState(int viewIndex, bool settingsOpen, bool triggerFlip) {
    emit screenshotStateChanged(viewIndex, settingsOpen);
    if (triggerFlip) {
        emit forceFlipRequested();
    }
}

void AppController::populateDemoDataIfEmpty() {
    if (m_planner.isEmpty()) {
        m_planner.populateDemoData(QDate::currentDate());
        m_lastModelUsed = QStringLiteral("gemini-helium");
        m_quotaRemaining = 116;
        m_quotaLimit = 120;
        emit plannerChanged();
        emit chatChanged();
    }
}

void AppController::saveSettingsAndNotify() {
    m_config.save();
    emit settingsChanged();
}

void AppController::applyUsage(const ApiUsageInfo& usage) {
    if (usage.requestsLimitDay > 0 && usage.requestsToday >= 0) {
        m_quotaLimit = usage.requestsLimitDay;
        m_quotaRemaining = qMax(0, usage.requestsLimitDay - usage.requestsToday);
    }
}

QString AppController::currentTimeZoneId() const {
    const QTimeZone tz = QTimeZone::systemTimeZone();
    if (tz.isValid() && !tz.id().isEmpty()) {
        return QString::fromUtf8(tz.id());
    }
    return QStringLiteral("Europe/Moscow");
}

}
