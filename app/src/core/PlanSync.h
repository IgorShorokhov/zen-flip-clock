#pragma once

#include "PlannerStore.h"

#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QObject>
#include <QPointer>
#include <QTimer>
#include <functional>

namespace zenflip {

struct PairLink {
    QString baseUrl;
    QString token;
};

struct PairResult {
    bool ok = false;
    QString baseUrl;
    QString key;
    QString personId;
    QString name;
    QString error;
};

class PlanSync : public QObject {
    Q_OBJECT
public:
    explicit PlanSync(PlannerStore* store, QObject* parent = nullptr);

    static bool parseLink(const QString& text, PairLink* out, QString* errorOut = nullptr);
    static QVector<PlanChange> parseItems(const QJsonArray& items);

    void pair(const PairLink& link, const QString& device, std::function<void(const PairResult&)> callback);
    void configure(const QString& baseUrl, const QString& key, const QString& timezone);
    void disconnectDevice();
    void setActive(bool active);
    void syncNow();
    void undoEdit(const QString& editId, std::function<void(bool, const QString&)> callback);

    QString state() const;
    QString message() const;

    static constexpr int kBatchItems = 40;
    static constexpr int kBatchBytes = 20 * 1024;
    static constexpr int kSyncTimeoutMs = 20000;
    static constexpr int kWaitTimeoutMs = 45000;

signals:
    void stateChanged();
    void remoteEdited(const QString& summary);

private:
    QNetworkRequest request(const QString& path, int timeoutMs) const;
    bool configured() const;
    void send();
    void finishSync(QNetworkReply* reply, const QVector<PlanChange>& sent);
    void wait();
    void stopWaiting();
    void failed(int status, const QString& message, int retryAfter);
    void setState(const QString& state, const QString& message = QString());

    PlannerStore* m_store;
    QNetworkAccessManager m_nam;
    QString m_baseUrl;
    QString m_key;
    QString m_timezone;
    QString m_state = QStringLiteral("off");
    QString m_message;
    bool m_active = true;
    bool m_again = false;
    int m_failures = 0;
    quint64 m_session = 0;
    QPointer<QNetworkReply> m_sync;
    QPointer<QNetworkReply> m_wait;
    QTimer m_push;
    QTimer m_retry;
};

}
