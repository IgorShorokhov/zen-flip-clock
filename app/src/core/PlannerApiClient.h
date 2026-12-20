#pragma once

#include "PlannerStore.h"

#include <QNetworkAccessManager>
#include <QObject>
#include <QString>
#include <QVariantList>
#include <QVariantMap>
#include <QVector>
#include <functional>

namespace zenflip {

struct ApiUsageInfo {
    int requestsToday = -1;
    int requestsLimitDay = -1;
    int tokensToday = -1;
    int tokensLimitDay = -1;
};

struct ApiHealthResult {
    bool ok = false;
    QString defaultModel;
    QString fallbackModel;
    QString message;
    ApiUsageInfo usage;
};

struct ApiPlanResult {
    bool ok = false;
    QString reply;
    QString model;
    bool fallbackUsed = false;
    QVector<ChatAction> actions;
    ApiUsageInfo usage;
    QString error;
};

class PlannerApiClient : public QObject {
    Q_OBJECT
public:
    explicit PlannerApiClient(QObject* parent = nullptr);

    static bool validateApiBaseUrl(
        const QString& rawUrl,
        QString* normalizedOut = nullptr,
        QString* errorOut = nullptr);

    static QString buildActionSummary(const QString& type, const QVariantMap& payload);
    static QString errorMessage(const QByteArray& body, int status, const QString& fallback);
    static bool parsePlanResponse(const QByteArray& body, ApiPlanResult* out, QString* errorOut = nullptr);

    void testConnection(
        const QString& baseUrl,
        const QString& apiKey,
        std::function<void(const ApiHealthResult&)> callback);

    void sendPlan(
        const QString& baseUrl,
        const QString& apiKey,
        const QString& message,
        const QString& isoDate,
        const QString& timezone,
        const QVariantList& blocks,
        const QVariantList& calendarEvents,
        const QVariantList& tasks,
        const QVariantList& history,
        std::function<void(const ApiPlanResult&)> callback);

    static constexpr int kHealthTimeoutMs = 15000;
    static constexpr int kPlanTimeoutMs = 45000;

private:
    void fetchMe(
        const QString& normalizedBaseUrl,
        const QString& apiKey,
        ApiHealthResult partial,
        std::function<void(const ApiHealthResult&)> callback);

    QNetworkAccessManager m_nam;
};

}
