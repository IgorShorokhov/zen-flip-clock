#pragma once

#include <QDate>
#include <QDateTime>
#include <QHostAddress>
#include <QNetworkAccessManager>
#include <QObject>
#include <QString>
#include <QStringList>
#include <QTimeZone>
#include <QVariantList>
#include <QVector>
#include <functional>

namespace zenflip {

struct IcsEvent {
    QString uid;
    QString title;
    QString location;
    QDateTime start;
    QDateTime end;
    bool allDay = false;
    QString rrule;
    QStringList exdates;
};

struct IcsCalendarMeta {
    QString id;
    QString name;
    QString color;
};

class IcsParser : public QObject {
    Q_OBJECT
public:
    explicit IcsParser(QObject* parent = nullptr);

    static bool isPublicAddress(const QHostAddress& address);
    static bool validateIcsUrl(
        const QString& rawUrl,
        QString* normalizedOut = nullptr,
        QString* errorOut = nullptr,
        bool resolveDns = true);

    static QTimeZone resolveTimeZone(const QString& name);
    static QVector<IcsEvent> parseIcs(const QString& text, const QString& defaultTz = QStringLiteral("Europe/Moscow"));
    static QVariantList eventsForDate(
        const QVector<IcsEvent>& events,
        const QDate& targetDate,
        const QString& tzName,
        const IcsCalendarMeta& meta);

    using FetchCallback = std::function<void(bool ok, const QString& body, const QString& error)>;
    void fetchIcs(const QString& url, FetchCallback callback);

    static constexpr int kMaxBytes = 2 * 1024 * 1024;
    static constexpr int kTimeoutMs = 15000;
    static constexpr int kMaxRedirects = 4;
    static constexpr int kMaxEvents = 400;

private:
    void fetchHop(const QString& url, int redirectsLeft, FetchCallback callback);

    QNetworkAccessManager m_nam;
};

}
