#pragma once

#include "ClockEngine.h"
#include "IcsParser.h"
#include "PlanSync.h"
#include "PlannerApiClient.h"
#include "PlannerStore.h"
#include "PomodoroEngine.h"
#include "SoundEngine.h"
#include "StopwatchEngine.h"
#include "ThemeManager.h"
#include "Updater.h"
#include "XmlConfigStore.h"

#include <QDate>
#include <QObject>
#include <QString>
#include <QUrl>
#include <QVariantList>
#include <QVariantMap>

namespace zenflip {

class AppController : public QObject {
    Q_OBJECT

    Q_PROPERTY(QString hourText READ hourText NOTIFY clockChanged)
    Q_PROPERTY(QString minuteText READ minuteText NOTIFY clockChanged)
    Q_PROPERTY(QString secondText READ secondText NOTIFY clockChanged)
    Q_PROPERTY(QString ampmText READ ampmText NOTIFY clockChanged)
    Q_PROPERTY(QString dateText READ dateText NOTIFY clockChanged)
    Q_PROPERTY(int batteryPercent READ batteryPercent NOTIFY batteryChanged)
    Q_PROPERTY(bool batteryCharging READ batteryCharging NOTIFY batteryChanged)
    Q_PROPERTY(qreal oledOffsetX READ oledOffsetX NOTIFY oledOffsetChanged)
    Q_PROPERTY(qreal oledOffsetY READ oledOffsetY NOTIFY oledOffsetChanged)

    Q_PROPERTY(bool is24Hour READ is24Hour WRITE setIs24Hour NOTIFY settingsChanged)
    Q_PROPERTY(bool showSeconds READ showSeconds WRITE setShowSeconds NOTIFY settingsChanged)
    Q_PROPERTY(bool showDate READ showDate WRITE setShowDate NOTIFY settingsChanged)
    Q_PROPERTY(bool showBattery READ showBattery WRITE setShowBattery NOTIFY settingsChanged)
    Q_PROPERTY(bool flipSoundEnabled READ flipSoundEnabled WRITE setFlipSoundEnabled NOTIFY settingsChanged)
    Q_PROPERTY(bool chimeEnabled READ chimeEnabled WRITE setChimeEnabled NOTIFY settingsChanged)
    Q_PROPERTY(bool oledShiftEnabled READ oledShiftEnabled WRITE setOledShiftEnabled NOTIFY settingsChanged)
    Q_PROPERTY(bool keepScreenOn READ keepScreenOn WRITE setKeepScreenOn NOTIFY settingsChanged)
    Q_PROPERTY(qreal ambientDim READ ambientDim WRITE setAmbientDim NOTIFY settingsChanged)
    Q_PROPERTY(QString themeId READ themeId NOTIFY settingsChanged)
    Q_PROPERTY(QVariantList availableThemes READ availableThemes NOTIFY settingsChanged)
    Q_PROPERTY(QVariantMap theme READ theme NOTIFY settingsChanged)
    Q_PROPERTY(int pomodoroWorkMin READ pomodoroWorkMin NOTIFY settingsChanged)
    Q_PROPERTY(int pomodoroShortBreakMin READ pomodoroShortBreakMin NOTIFY settingsChanged)
    Q_PROPERTY(int pomodoroLongBreakMin READ pomodoroLongBreakMin NOTIFY settingsChanged)
    Q_PROPERTY(int pomodoroRoundsTotal READ pomodoroRoundsTotal NOTIFY settingsChanged)

    Q_PROPERTY(bool pomodoroRunning READ pomodoroRunning NOTIFY pomodoroChanged)
    Q_PROPERTY(QString pomodoroPhase READ pomodoroPhase NOTIFY pomodoroChanged)
    Q_PROPERTY(int pomodoroRound READ pomodoroRound NOTIFY pomodoroChanged)
    Q_PROPERTY(int pomodoroRemainingSec READ pomodoroRemainingSec NOTIFY pomodoroChanged)
    Q_PROPERTY(int pomodoroTotalSec READ pomodoroTotalSec NOTIFY pomodoroChanged)
    Q_PROPERTY(QString pomodoroMinuteText READ pomodoroMinuteText NOTIFY pomodoroChanged)
    Q_PROPERTY(QString pomodoroSecondText READ pomodoroSecondText NOTIFY pomodoroChanged)
    Q_PROPERTY(qreal pomodoroProgress READ pomodoroProgress NOTIFY pomodoroChanged)

    Q_PROPERTY(bool stopwatchRunning READ stopwatchRunning NOTIFY stopwatchChanged)
    Q_PROPERTY(QString stopwatchMinuteText READ stopwatchMinuteText NOTIFY stopwatchChanged)
    Q_PROPERTY(QString stopwatchSecondText READ stopwatchSecondText NOTIFY stopwatchChanged)
    Q_PROPERTY(QString stopwatchCentiText READ stopwatchCentiText NOTIFY stopwatchChanged)
    Q_PROPERTY(qint64 stopwatchElapsedMs READ stopwatchElapsedMs NOTIFY stopwatchChanged)
    Q_PROPERTY(QVariantList stopwatchLaps READ stopwatchLaps NOTIFY stopwatchChanged)

    Q_PROPERTY(QVariantMap stage READ stage NOTIFY stageChanged)
    Q_PROPERTY(int nowSec READ nowSec NOTIFY stageChanged)

    Q_PROPERTY(QString selectedDate READ selectedDate NOTIFY plannerChanged)
    Q_PROPERTY(QVariantList dayBlocks READ dayBlocks NOTIFY plannerChanged)
    Q_PROPERTY(QVariantList calendarEvents READ calendarEvents NOTIFY plannerChanged)
    Q_PROPERTY(QVariantList tasks READ tasks NOTIFY plannerChanged)
    Q_PROPERTY(QVariantList calendars READ calendars NOTIFY plannerChanged)
    Q_PROPERTY(bool syncingCalendars READ syncingCalendars NOTIFY syncingCalendarsChanged)

    Q_PROPERTY(QVariantList chatMessages READ chatMessages NOTIFY chatChanged)
    Q_PROPERTY(bool chatBusy READ chatBusy NOTIFY chatChanged)
    Q_PROPERTY(QString chatError READ chatError NOTIFY chatChanged)
    Q_PROPERTY(int quotaRemaining READ quotaRemaining NOTIFY chatChanged)
    Q_PROPERTY(int quotaLimit READ quotaLimit NOTIFY chatChanged)
    Q_PROPERTY(QString lastModelUsed READ lastModelUsed NOTIFY chatChanged)

    Q_PROPERTY(bool paired READ paired NOTIFY linkChanged)
    Q_PROPERTY(bool pairing READ pairing NOTIFY linkChanged)
    Q_PROPERTY(QString pairError READ pairError NOTIFY linkChanged)
    Q_PROPERTY(QString pendingLinkHost READ pendingLinkHost NOTIFY linkChanged)
    Q_PROPERTY(QString accountName READ accountName NOTIFY linkChanged)
    Q_PROPERTY(QString serverHost READ serverHost NOTIFY linkChanged)
    Q_PROPERTY(QString syncState READ syncState NOTIFY linkChanged)
    Q_PROPERTY(QString syncMessage READ syncMessage NOTIFY linkChanged)

    Q_PROPERTY(QString appVersion READ appVersion CONSTANT)
    Q_PROPERTY(bool updateAvailable READ updateAvailable NOTIFY updateChanged)
    Q_PROPERTY(QString updateVersion READ updateVersion NOTIFY updateChanged)
    Q_PROPERTY(QString updateNotes READ updateNotes NOTIFY updateChanged)
    Q_PROPERTY(QString updateState READ updateState NOTIFY updateChanged)
    Q_PROPERTY(QString updateMessage READ updateMessage NOTIFY updateChanged)
    Q_PROPERTY(qreal updateProgress READ updateProgress NOTIFY updateChanged)
    Q_PROPERTY(QVariantMap safeArea READ safeArea NOTIFY safeAreaChanged)

public:
    explicit AppController(const QString& dataDir = QString(), QObject* parent = nullptr);

    QString hourText() const;
    QString minuteText() const;
    QString secondText() const;
    QString ampmText() const;
    QString dateText() const;
    int batteryPercent() const;
    bool batteryCharging() const;
    qreal oledOffsetX() const;
    qreal oledOffsetY() const;

    bool is24Hour() const;
    void setIs24Hour(bool value);
    bool showSeconds() const;
    void setShowSeconds(bool value);
    bool showDate() const;
    void setShowDate(bool value);
    bool showBattery() const;
    void setShowBattery(bool value);
    bool flipSoundEnabled() const;
    void setFlipSoundEnabled(bool value);
    bool chimeEnabled() const;
    void setChimeEnabled(bool value);
    bool oledShiftEnabled() const;
    void setOledShiftEnabled(bool value);
    bool keepScreenOn() const;
    void setKeepScreenOn(bool value);
    qreal ambientDim() const;
    void setAmbientDim(qreal value);
    QString themeId() const;
    QVariantList availableThemes() const;
    QVariantMap theme() const;
    int pomodoroWorkMin() const;
    int pomodoroShortBreakMin() const;
    int pomodoroLongBreakMin() const;
    int pomodoroRoundsTotal() const;

    bool pomodoroRunning() const;
    QString pomodoroPhase() const;
    int pomodoroRound() const;
    int pomodoroRemainingSec() const;
    int pomodoroTotalSec() const;
    QString pomodoroMinuteText() const;
    QString pomodoroSecondText() const;
    qreal pomodoroProgress() const;

    bool stopwatchRunning() const;
    QString stopwatchMinuteText() const;
    QString stopwatchSecondText() const;
    QString stopwatchCentiText() const;
    qint64 stopwatchElapsedMs() const;
    QVariantList stopwatchLaps() const;

    QVariantMap stage() const;
    int nowSec() const;

    QString selectedDate() const;
    QVariantList dayBlocks() const;
    QVariantList calendarEvents() const;
    QVariantList tasks() const;
    QVariantList calendars() const;
    bool syncingCalendars() const;

    QVariantList chatMessages() const;
    bool chatBusy() const;
    QString chatError() const;
    int quotaRemaining() const;
    int quotaLimit() const;
    QString lastModelUsed() const;

    bool paired() const;
    bool pairing() const;
    QString pairError() const;
    QString pendingLinkHost() const;
    QString accountName() const;
    QString serverHost() const;
    QString syncState() const;
    QString syncMessage() const;

    QString appVersion() const;
    bool updateAvailable() const;
    QString updateVersion() const;
    QString updateNotes() const;
    QString updateState() const;
    QString updateMessage() const;
    qreal updateProgress() const;
    QVariantMap safeArea() const;

    Q_INVOKABLE void togglePomodoro();
    Q_INVOKABLE void resetPomodoro();
    Q_INVOKABLE void skipPomodoroPhase();
    Q_INVOKABLE void setPomodoroDurations(int work, int shortB, int longB, int rounds);

    Q_INVOKABLE void toggleStopwatch();
    Q_INVOKABLE void resetStopwatch();
    Q_INVOKABLE void lapStopwatch();

    Q_INVOKABLE void setSelectedDate(const QString& isoDate);
    Q_INVOKABLE void shiftSelectedDate(int days);
    Q_INVOKABLE void addBlock(const QString& title, int startMin, int endMin, const QString& category, const QString& notes);
    Q_INVOKABLE void updateBlock(const QString& id, const QString& title, int startMin, int endMin, const QString& category, bool done, const QString& notes);
    Q_INVOKABLE void toggleBlockDone(const QString& id);
    Q_INVOKABLE void deleteBlock(const QString& id);

    Q_INVOKABLE void addTask(const QString& title, int priority, const QString& dueDate, int estMin);
    Q_INVOKABLE void toggleTaskDone(const QString& id);
    Q_INVOKABLE void deleteTask(const QString& id);

    Q_INVOKABLE void addCalendar(const QString& name, const QString& url, const QString& color);
    Q_INVOKABLE void toggleCalendar(const QString& id);
    Q_INVOKABLE void removeCalendar(const QString& id);
    Q_INVOKABLE void syncCalendars();

    Q_INVOKABLE void sendChatMessage(const QString& text);
    Q_INVOKABLE void applyProposal(const QString& messageId);
    Q_INVOKABLE void dismissProposal(const QString& messageId);
    Q_INVOKABLE void clearChatHistory();
    Q_INVOKABLE void undoEdit(const QString& editId);

    Q_INVOKABLE void pairWithLink(const QString& text);
    Q_INVOKABLE void pasteLink();
    Q_INVOKABLE void confirmPendingLink();
    Q_INVOKABLE void dismissPendingLink();
    Q_INVOKABLE void unpair();
    Q_INVOKABLE void syncPlanNow();

    Q_INVOKABLE void checkUpdate();
    Q_INVOKABLE void installUpdate();
    Q_INVOKABLE void refreshSafeArea();
    void watchSafeArea();

    Q_INVOKABLE void playFlipSound();
    Q_INVOKABLE void playChime();
    Q_INVOKABLE void setTheme(const QString& themeId);
    Q_INVOKABLE bool exportXml(const QString& path);
    Q_INVOKABLE bool importXml(const QString& path);
    Q_INVOKABLE void setScreenshotState(int viewIndex, const QString& scene, bool triggerFlip);

    void populateDemoDataIfEmpty();

public slots:
    void openLink(const QUrl& url);

signals:
    void clockChanged();
    void batteryChanged();
    void oledOffsetChanged();
    void settingsChanged();
    void pomodoroChanged();
    void stopwatchChanged();
    void plannerChanged();
    void stageChanged();
    void syncingCalendarsChanged();
    void chatChanged();
    void linkChanged();
    void updateChanged();
    void updateFound(const QString& version);
    void safeAreaChanged();
    void toastRequested(const QString& message, const QString& kind);
    void hourChimed();
    void pomodoroPhaseFinished(const QString& phase);
    void forceFlipRequested();
    void screenshotStateChanged(int viewIndex, const QString& scene);

private:
    void saveSettingsAndNotify();
    void reloadStages();
    void updateStage(bool announce);
    void applyUsage(const ApiUsageInfo& usage);
    void pair(const PairLink& link);
    void setPairError(const QString& message);
    void connectPlan();
    QString currentTimeZoneId() const;

    XmlConfigStore m_config;
    ThemeManager m_themes;
    ClockEngine m_clock;
    PomodoroEngine m_pomodoro;
    StopwatchEngine m_stopwatch;
    SoundEngine m_sound;
    IcsParser m_ics;
    PlannerStore m_planner;
    PlannerApiClient m_api;
    PlanSync m_sync;
    Updater m_updater;
    QVariantMap m_safeArea;
    QTimer m_safeAreaTimer;
    int m_safeAreaChecks = 0;

    QVariantList m_todayStages;
    QVariantMap m_stage;
    QDate m_stageDate;
    int m_nowSec = 0;

    bool m_syncingCalendars = false;
    int m_pendingCalSyncs = 0;

    bool m_chatBusy = false;
    QString m_chatError;
    int m_quotaRemaining = -1;
    int m_quotaLimit = -1;
    QString m_lastModelUsed;

    bool m_demo = false;
    bool m_pairing = false;
    QString m_pairError;
    PairLink m_pendingLink;
};

}
