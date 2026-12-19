#pragma once

#include "IcsParser.h"

#include <QDate>
#include <QMap>
#include <QObject>
#include <QString>
#include <QVariantList>
#include <QVariantMap>
#include <QVector>
#include <QXmlStreamReader>
#include <QXmlStreamWriter>

namespace zenflip {

struct DayBlock {
    QString id;
    QString title;
    int startMin = 540;
    int endMin = 600;
    QString category = QStringLiteral("other");
    bool done = false;
    QString notes;
};

struct PlannerTask {
    QString id;
    QString title;
    bool done = false;
    int priority = 3;
    QString dueDate;
    int estMin = 45;
};

struct CalendarSource {
    QString id;
    QString name;
    QString url;
    QString color = QStringLiteral("#4C8DF6");
    bool enabled = true;
    QString lastSync;
    QString lastError;
    int eventCount = 0;
};

struct ChatAction {
    QString id;
    QString type;
    QString summary;
    QVariantMap payload;
};

struct ChatMessage {
    QString id;
    QString role;
    QString text;
    QString timestamp;
    QString model;
    bool fallbackUsed = false;
    QVector<ChatAction> actions;
    QString appliedState = QStringLiteral("none");
};

class PlannerStore : public QObject {
    Q_OBJECT
public:
    explicit PlannerStore(const QString& storageDir = QString(), QObject* parent = nullptr);

    QString plannerPath() const;
    bool load();
    bool save() const;

    void writePlannerElement(QXmlStreamWriter& xml) const;
    bool readPlannerElement(QXmlStreamReader& xml);

    QString selectedDate() const;
    void setSelectedDate(const QString& isoDate);
    void shiftSelectedDate(int days);

    QVariantList dayBlocksForSelected() const;
    QVariantList dayBlocksForDate(const QString& isoDate) const;
    QVariantList calendarEventsForSelected(const QString& tzName = QStringLiteral("Europe/Moscow")) const;
    QVariantList tasksList() const;
    QVariantList calendarsList() const;
    QVariantList chatMessagesList() const;
    QVariantList recentHistoryForApi(int maxItems = 12) const;

    QString addBlock(const QString& title, int startMin, int endMin, const QString& category, const QString& notes, const QString& isoDate = QString());
    bool updateBlock(const QString& id, const QString& title, int startMin, int endMin, const QString& category, bool done, const QString& notes, const QString& isoDate = QString());
    bool toggleBlockDone(const QString& id, const QString& isoDate = QString());
    bool deleteBlock(const QString& id, const QString& isoDate = QString());

    QString addTask(const QString& title, int priority, const QString& dueDate, int estMin);
    bool toggleTaskDone(const QString& id);
    bool deleteTask(const QString& id);

    QString addCalendar(const QString& name, const QString& url, const QString& color);
    bool toggleCalendar(const QString& id);
    bool removeCalendar(const QString& id);
    QVector<CalendarSource> enabledCalendars() const;
    void setCalendarSyncResult(const QString& id, bool ok, const QVector<IcsEvent>& events, const QString& error);

    QString appendChatMessage(
        const QString& role,
        const QString& text,
        const QString& model = QString(),
        bool fallbackUsed = false,
        const QVector<ChatAction>& actions = {},
        const QString& appliedState = QStringLiteral("none"));

    bool applyProposal(const QString& messageId);
    bool dismissProposal(const QString& messageId);
    void clearChatHistory();

    bool isEmpty() const;
    void populateDemoData(const QDate& date);

    static QString makeId();
    static QString formatMinutes(int minutes);

signals:
    void dataChanged();

private:
    bool executeAction(const ChatAction& action);
    void pruneOldDays();

    QString m_storageDir;
    QString m_selectedDate;
    QMap<QString, QVector<DayBlock>> m_days;
    QVector<PlannerTask> m_tasks;
    QVector<CalendarSource> m_calendars;
    QMap<QString, QVector<IcsEvent>> m_calendarCache;
    QVector<ChatMessage> m_chatMessages;
};

}
