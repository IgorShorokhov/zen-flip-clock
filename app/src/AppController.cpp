#include "AppController.h"

#include "Platform.h"
#include "StageTimeline.h"

#include <QClipboard>
#include <QCoreApplication>
#include <QDate>
#include <QFile>
#include <QGuiApplication>
#include <QSaveFile>
#include <QTimeZone>
#include <QXmlStreamReader>
#include <QXmlStreamWriter>

namespace zenflip {

AppController::AppController(const QString& dataDir, QObject* parent)
    : QObject(parent)
    , m_config(dataDir)
    , m_planner(m_config.storageDir())
    , m_sync(&m_planner)
    , m_updater(QCoreApplication::applicationVersion()) {
    m_config.load();
    m_planner.load();

    const AppSettings& s = m_config.settings();
    m_themes.setSystemPalette(platform::systemPalette());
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
        reloadStages();
        emit plannerChanged();
        emit chatChanged();
    });
    connect(&m_clock, &ClockEngine::timeChanged, this, [this]() {
        if (QDate::currentDate() != m_stageDate) {
            reloadStages();
        } else {
            updateStage(true);
        }
    });

    connect(&m_sync, &PlanSync::stateChanged, this, &AppController::linkChanged);
    connect(&m_sync, &PlanSync::remoteEdited, this, [this](const QString& summary) {
        emit toastRequested(QStringLiteral("Claude: %1").arg(summary), QStringLiteral("info"));
    });
    if (auto* gui = qobject_cast<QGuiApplication*>(QCoreApplication::instance())) {
        connect(gui, &QGuiApplication::applicationStateChanged, this, [this](Qt::ApplicationState state) {
            m_sync.setActive(state == Qt::ApplicationActive || state == Qt::ApplicationInactive);
            if (state == Qt::ApplicationActive) {
                m_themes.setSystemPalette(platform::systemPalette());
                m_updater.resume();
                watchSafeArea();
            }
        });
    }

    m_safeAreaTimer.setInterval(60);
    connect(&m_safeAreaTimer, &QTimer::timeout, this, [this]() {
        refreshSafeArea();
        if (--m_safeAreaChecks <= 0) {
            m_safeAreaTimer.stop();
        }
    });
    connect(&m_updater, &Updater::changed, this, &AppController::updateChanged);
    connect(&m_updater, &Updater::found, this, &AppController::updateFound);

    m_clock.start();
    reloadStages();
    platform::keepScreenOn(s.keepScreenOn);
    if (paired()) {
        connectPlan();
    } else {
        m_updater.setServer(QString());
    }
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
    platform::keepScreenOn(value);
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

QVariantMap AppController::stage() const { return m_stage; }
int AppController::nowSec() const { return m_nowSec; }

void AppController::reloadStages() {
    m_stageDate = QDate::currentDate();
    const QString today = m_stageDate.toString(Qt::ISODate);
    m_todayStages = stages::collect(
        m_planner.dayBlocksForDate(today),
        m_planner.calendarEventsForDate(today, currentTimeZoneId()));
    updateStage(false);
}

void AppController::updateStage(bool announce) {
    const int now = QTime::currentTime().msecsSinceStartOfDay() / 1000;
    const QVariantMap next = stages::evaluate(m_todayStages, now);
    const QString message = announce ? stages::switchMessage(m_stage, next, now - m_nowSec) : QString();
    const bool changed = now != m_nowSec || next != m_stage;
    m_nowSec = now;
    m_stage = next;
    if (changed) {
        emit stageChanged();
    }
    if (!message.isEmpty()) {
        if (m_config.settings().chimeEnabled || m_config.settings().flipSoundEnabled) {
            m_sound.playChime();
        }
        emit toastRequested(message, QStringLiteral("success"));
    }
}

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

bool AppController::paired() const {
    return m_demo || (m_config.hasApiKey() && !m_config.settings().apiBaseUrl.isEmpty() && !m_planner.personId().isEmpty());
}
bool AppController::pairing() const { return m_pairing; }
QString AppController::pairError() const { return m_pairError; }
QString AppController::pendingLinkHost() const { return QUrl(m_pendingLink.baseUrl).host(); }
QString AppController::accountName() const { return m_config.settings().accountName; }
QString AppController::serverHost() const { return QUrl(m_config.settings().apiBaseUrl).host(); }
QString AppController::syncState() const { return m_demo ? QStringLiteral("ok") : m_sync.state(); }
QString AppController::syncMessage() const { return m_sync.message(); }

void AppController::sendChatMessage(const QString& text) {
    const QString cleaned = text.trimmed();
    if (cleaned.isEmpty() || m_chatBusy) {
        return;
    }
    m_chatError.clear();
    if (!paired()) {
        m_chatError = QStringLiteral("Сначала привяжите телефон по ссылке в настройках");
        emit chatChanged();
        emit toastRequested(m_chatError, QStringLiteral("error"));
        return;
    }

    const QVariantList history = m_planner.recentHistoryForApi(12);
    m_planner.appendChatMessage(QStringLiteral("user"), cleaned);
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
        history,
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

void AppController::undoEdit(const QString& editId) {
    m_sync.undoEdit(editId, [this](bool ok, const QString& error) {
        emit toastRequested(ok ? QStringLiteral("Правка отменена") : error, ok ? QStringLiteral("ok") : QStringLiteral("error"));
    });
}

void AppController::pairWithLink(const QString& text) {
    PairLink link;
    QString error;
    if (!PlanSync::parseLink(text, &link, &error)) {
        setPairError(error);
        return;
    }
    pair(link);
}

void AppController::pasteLink() {
    const QString text = QGuiApplication::clipboard()->text();
    if (text.trimmed().isEmpty()) {
        setPairError(QStringLiteral("Буфер обмена пуст. Сначала скопируйте ссылку"));
        return;
    }
    pairWithLink(text);
}

void AppController::openLink(const QUrl& url) {
    PairLink link;
    QString error;
    if (!PlanSync::parseLink(QString::fromUtf8(url.toEncoded()), &link, &error)) {
        emit toastRequested(error, QStringLiteral("error"));
        return;
    }
    m_pendingLink = link;
    emit linkChanged();
}

void AppController::confirmPendingLink() {
    const PairLink link = m_pendingLink;
    m_pendingLink = {};
    if (link.token.isEmpty()) {
        emit linkChanged();
        return;
    }
    pair(link);
}

void AppController::dismissPendingLink() {
    m_pendingLink = {};
    emit linkChanged();
}

void AppController::setPairError(const QString& message) {
    m_pairing = false;
    m_pairError = message;
    emit linkChanged();
    emit toastRequested(message, QStringLiteral("error"));
}

void AppController::pair(const PairLink& link) {
    if (m_pairing) {
        return;
    }
    m_pairing = true;
    m_pairError.clear();
    emit linkChanged();
    m_sync.pair(link, platform::deviceName(), [this](const PairResult& result) {
        if (!result.ok) {
            setPairError(result.error);
            return;
        }
        m_sync.disconnectDevice();
        if (!m_config.setApiKey(result.key)) {
            setPairError(QStringLiteral("Не удалось сохранить привязку на телефоне"));
            return;
        }
        m_pairing = false;
        m_config.mutableSettings().apiBaseUrl = result.baseUrl;
        m_config.mutableSettings().accountName = result.name;
        m_config.save();
        m_planner.linkPerson(result.personId);
        connectPlan();
        emit linkChanged();
        emit toastRequested(QStringLiteral("Телефон привязан: %1").arg(result.name), QStringLiteral("ok"));
    });
}

void AppController::unpair() {
    m_sync.disconnectDevice();
    m_config.clearApiKey();
    m_config.mutableSettings().apiBaseUrl.clear();
    m_config.mutableSettings().accountName.clear();
    m_config.save();
    m_planner.unlinkPerson();
    m_updater.setServer(QString());
    m_quotaRemaining = -1;
    m_quotaLimit = -1;
    m_chatError.clear();
    emit chatChanged();
    emit linkChanged();
    emit toastRequested(QStringLiteral("Телефон отвязан, план остался на нём"), QStringLiteral("info"));
}

void AppController::syncPlanNow() { m_sync.syncNow(); }

QString AppController::appVersion() const { return m_updater.currentVersion(); }
bool AppController::updateAvailable() const { return m_updater.available(); }
QString AppController::updateVersion() const { return m_updater.release().version; }
QString AppController::updateNotes() const { return m_updater.release().notes; }
QString AppController::updateState() const { return m_updater.state(); }
QString AppController::updateMessage() const { return m_updater.message(); }
qreal AppController::updateProgress() const { return m_updater.progress(); }
QVariantMap AppController::safeArea() const { return m_safeArea; }

void AppController::checkUpdate() { m_updater.check(true); }
void AppController::installUpdate() { m_updater.install(); }

void AppController::watchSafeArea() {
    m_safeAreaChecks = 12;
    refreshSafeArea();
    m_safeAreaTimer.start();
}

void AppController::refreshSafeArea() {
    const QVariantMap next = platform::safeArea();
    if (next != m_safeArea) {
        m_safeArea = next;
        emit safeAreaChanged();
    }
}

void AppController::connectPlan() {
    m_sync.configure(m_config.settings().apiBaseUrl, m_config.apiKey(), currentTimeZoneId());
    m_updater.setServer(m_config.settings().apiBaseUrl);
    m_api.testConnection(m_config.settings().apiBaseUrl, m_config.apiKey(), [this](const ApiHealthResult& res) {
        if (res.ok) {
            applyUsage(res.usage);
            emit chatChanged();
        }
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
    const QString server = m_config.settings().apiBaseUrl;
    const QString account = m_config.settings().accountName;
    bool gotSettings = false;
    bool gotPlanner = false;
    while (!xml.atEnd()) {
        if (xml.readNext() != QXmlStreamReader::StartElement) {
            continue;
        }
        if (xml.name() == QLatin1String("settings")) {
            gotSettings = m_config.readSettingsElement(xml);
        } else if (xml.name() == QLatin1String("planner")) {
            gotPlanner = m_planner.importPlannerElement(xml);
        }
    }
    m_config.mutableSettings().apiBaseUrl = server;
    m_config.mutableSettings().accountName = account;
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
        platform::keepScreenOn(m_config.settings().keepScreenOn);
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

void AppController::setScreenshotState(int viewIndex, const QString& scene, bool triggerFlip) {
    emit screenshotStateChanged(viewIndex, scene);
    if (triggerFlip) {
        emit forceFlipRequested();
    }
}

void AppController::populateDemoDataIfEmpty() {
    if (m_planner.isEmpty()) {
        m_planner.populateDemoData(QDate::currentDate());
        m_demo = true;
        reloadStages();
        m_config.mutableSettings().apiBaseUrl = QStringLiteral("https://planner.example.invalid");
        m_config.mutableSettings().accountName = QStringLiteral("Алекс");
        emit linkChanged();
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
