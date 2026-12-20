#include "PlannerApiClient.h"

#include <QDate>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMap>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QSet>
#include <QUrl>

namespace zenflip {

namespace {

bool isLoopbackHost(const QString& host) {
    const QString lower = host.trimmed().toLower();
    return lower == QStringLiteral("127.0.0.1")
        || lower == QStringLiteral("localhost")
        || lower == QStringLiteral("::1")
        || lower == QStringLiteral("[::1]");
}

const QSet<QString>& allowedActionTypes() {
    static const QSet<QString> types = {
        QStringLiteral("add_block"),
        QStringLiteral("update_block"),
        QStringLiteral("delete_block"),
        QStringLiteral("add_task"),
        QStringLiteral("toggle_task"),
        QStringLiteral("delete_task")
    };
    return types;
}

ApiUsageInfo parseUsage(const QJsonObject& obj) {
    ApiUsageInfo u;
    if (obj.contains(QStringLiteral("requests_today"))) {
        u.requestsToday = obj.value(QStringLiteral("requests_today")).toInt(-1);
    }
    if (obj.contains(QStringLiteral("requests_limit_day"))) {
        u.requestsLimitDay = obj.value(QStringLiteral("requests_limit_day")).toInt(-1);
    }
    if (obj.contains(QStringLiteral("tokens_today"))) {
        u.tokensToday = obj.value(QStringLiteral("tokens_today")).toInt(-1);
    }
    if (obj.contains(QStringLiteral("tokens_limit_day"))) {
        u.tokensLimitDay = obj.value(QStringLiteral("tokens_limit_day")).toInt(-1);
    }
    return u;
}

QVariantList renamed(const QVariantList& items, const QMap<QString, QString>& names) {
    QVariantList out;
    for (const QVariant& item : items) {
        const QVariantMap source = item.toMap();
        QVariantMap target;
        for (auto it = names.constBegin(); it != names.constEnd(); ++it) {
            if (source.contains(it.key())) target.insert(it.value(), source.value(it.key()));
        }
        out.append(target);
    }
    return out;
}

const QMap<QString, QString>& blockNames() {
    static const QMap<QString, QString> names = {
        {QStringLiteral("id"), QStringLiteral("id")}, {QStringLiteral("title"), QStringLiteral("title")},
        {QStringLiteral("startMin"), QStringLiteral("start_min")}, {QStringLiteral("endMin"), QStringLiteral("end_min")},
        {QStringLiteral("category"), QStringLiteral("category")}, {QStringLiteral("done"), QStringLiteral("done")},
        {QStringLiteral("notes"), QStringLiteral("notes")}
    };
    return names;
}

const QMap<QString, QString>& eventNames() {
    static const QMap<QString, QString> names = {
        {QStringLiteral("id"), QStringLiteral("id")}, {QStringLiteral("title"), QStringLiteral("title")},
        {QStringLiteral("startMin"), QStringLiteral("start_min")}, {QStringLiteral("endMin"), QStringLiteral("end_min")},
        {QStringLiteral("allDay"), QStringLiteral("all_day")}, {QStringLiteral("calendarName"), QStringLiteral("calendar_name")},
        {QStringLiteral("location"), QStringLiteral("location")}
    };
    return names;
}

const QMap<QString, QString>& taskNames() {
    static const QMap<QString, QString> names = {
        {QStringLiteral("id"), QStringLiteral("id")}, {QStringLiteral("title"), QStringLiteral("title")},
        {QStringLiteral("done"), QStringLiteral("done")}, {QStringLiteral("priority"), QStringLiteral("priority")},
        {QStringLiteral("dueDate"), QStringLiteral("due_date")}, {QStringLiteral("estMin"), QStringLiteral("est_min")}
    };
    return names;
}

}

QString PlannerApiClient::errorMessage(const QByteArray& body, int status, const QString& fallback) {
    const QJsonDocument doc = QJsonDocument::fromJson(body);
    if (doc.isObject()) {
        const QJsonObject obj = doc.object();
        const QString detail = obj.value(QStringLiteral("detail")).toString();
        if (!detail.isEmpty()) return detail.left(240);
        const QString err = obj.value(QStringLiteral("error")).toString();
        if (!err.isEmpty()) return err.left(240);
        const QString msg = obj.value(QStringLiteral("message")).toString();
        if (!msg.isEmpty()) return msg.left(240);
    }
    if (status > 0) {
        return QStringLiteral("Ошибка сервера HTTP %1").arg(status);
    }
    return fallback;
}

PlannerApiClient::PlannerApiClient(QObject* parent)
    : QObject(parent) {
}

bool PlannerApiClient::validateApiBaseUrl(
    const QString& rawUrl,
    QString* normalizedOut,
    QString* errorOut) {
    auto fail = [errorOut](const QString& msg) {
        if (errorOut) *errorOut = msg;
        return false;
    };

    const QString trimmed = rawUrl.trimmed();
    if (trimmed.isEmpty() || trimmed.size() > 1024) {
        return fail(QStringLiteral("Укажите адрес сервера API"));
    }
    const QUrl url(trimmed, QUrl::StrictMode);
    if (!url.isValid() || url.host().isEmpty()) {
        return fail(QStringLiteral("Некорректный адрес сервера API"));
    }
    if (!url.userName().isEmpty() || !url.password().isEmpty()) {
        return fail(QStringLiteral("Адрес API не должен содержать логин или пароль"));
    }
    const QString scheme = url.scheme().toLower();
    if (scheme == QStringLiteral("https")) {
    } else if (scheme == QStringLiteral("http") && isLoopbackHost(url.host())) {
    } else {
        return fail(QStringLiteral("Разрешён только https:// (http:// — лишь для localhost)"));
    }

    QString normalized = url.toString(QUrl::StripTrailingSlash);
    if (normalized.endsWith(QLatin1Char('/'))) {
        normalized.chop(1);
    }
    if (normalizedOut) {
        *normalizedOut = normalized;
    }
    return true;
}

QString PlannerApiClient::buildActionSummary(const QString& type, const QVariantMap& payload) {
    const QString title = payload.value(QStringLiteral("title")).toString().trimmed();
    const int startMin = payload.value(QStringLiteral("start_min"), payload.value(QStringLiteral("startMin"), -1)).toInt();
    const int endMin = payload.value(QStringLiteral("end_min"), payload.value(QStringLiteral("endMin"), -1)).toInt();
    const QDate date = QDate::fromString(payload.value(QStringLiteral("date")).toString(), Qt::ISODate);
    const QString day = date.isValid() ? date.toString(QStringLiteral("dd.MM")) + QLatin1Char(' ') : QString();
    if (type == QStringLiteral("add_block")) {
        if (startMin >= 0 && endMin > startMin) {
            return day + QStringLiteral("%1–%2 · %3")
                .arg(PlannerStore::formatMinutes(startMin), PlannerStore::formatMinutes(endMin), title);
        }
        return day + QStringLiteral("Блок · %1").arg(title);
    }
    if (type == QStringLiteral("update_block")) {
        return day + QStringLiteral("Изменить блок · %1").arg(title.isEmpty() ? payload.value(QStringLiteral("id")).toString() : title);
    }
    if (type == QStringLiteral("delete_block")) {
        return QStringLiteral("Удалить блок · %1").arg(title.isEmpty() ? payload.value(QStringLiteral("id")).toString() : title);
    }
    if (type == QStringLiteral("add_task")) {
        return QStringLiteral("Задача · %1").arg(title);
    }
    if (type == QStringLiteral("toggle_task")) {
        return QStringLiteral("Переключить задачу · %1").arg(title.isEmpty() ? payload.value(QStringLiteral("id")).toString() : title);
    }
    if (type == QStringLiteral("delete_task")) {
        return QStringLiteral("Удалить задачу · %1").arg(title.isEmpty() ? payload.value(QStringLiteral("id")).toString() : title);
    }
    return type;
}

bool PlannerApiClient::parsePlanResponse(const QByteArray& body, ApiPlanResult* out, QString* errorOut) {
    QJsonParseError parseErr;
    const QJsonDocument doc = QJsonDocument::fromJson(body, &parseErr);
    if (parseErr.error != QJsonParseError::NoError || !doc.isObject()) {
        if (errorOut) *errorOut = QStringLiteral("Сервер вернул некорректный JSON");
        return false;
    }
    const QJsonObject obj = doc.object();
    if (!obj.contains(QStringLiteral("reply")) || !obj.value(QStringLiteral("reply")).isString()) {
        if (errorOut) *errorOut = QStringLiteral("В ответе сервера нет поля reply");
        return false;
    }

    ApiPlanResult res;
    res.ok = true;
    res.reply = obj.value(QStringLiteral("reply")).toString();
    res.model = obj.value(QStringLiteral("model")).toString();
    res.fallbackUsed = obj.value(QStringLiteral("fallback_used")).toBool(false);
    if (obj.value(QStringLiteral("usage")).isObject()) {
        res.usage = parseUsage(obj.value(QStringLiteral("usage")).toObject());
    }

    if (obj.value(QStringLiteral("actions")).isArray()) {
        const QJsonArray arr = obj.value(QStringLiteral("actions")).toArray();
        for (const QJsonValue& val : arr) {
            if (!val.isObject()) {
                continue;
            }
            const QJsonObject actObj = val.toObject();
            const QString type = actObj.value(QStringLiteral("type")).toString().trimmed();
            if (!allowedActionTypes().contains(type)) {
                continue;
            }
            ChatAction act;
            act.id = PlannerStore::makeId();
            act.type = type;
            act.payload = actObj.toVariantMap();
            act.payload.remove(QStringLiteral("type"));
            const QString customSummary = actObj.value(QStringLiteral("summary")).toString().trimmed();
            act.summary = customSummary.isEmpty() ? buildActionSummary(type, act.payload) : customSummary;
            res.actions.append(act);
            if (res.actions.size() >= 20) {
                break;
            }
        }
    }

    if (out) {
        *out = res;
    }
    return true;
}

void PlannerApiClient::testConnection(
    const QString& baseUrl,
    const QString& apiKey,
    std::function<void(const ApiHealthResult&)> callback) {
    QString normalized;
    QString err;
    if (!validateApiBaseUrl(baseUrl, &normalized, &err)) {
        ApiHealthResult r;
        r.ok = false;
        r.message = err;
        callback(r);
        return;
    }

    QNetworkRequest req{QUrl(normalized + QStringLiteral("/v1/health"))};
    req.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::NoLessSafeRedirectPolicy);
    req.setTransferTimeout(kHealthTimeoutMs);

    QNetworkReply* reply = m_nam.get(req);
    connect(reply, &QNetworkReply::finished, this, [this, reply, normalized, apiKey, callback = std::move(callback)]() mutable {
        const QByteArray body = reply->readAll();
        const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        const auto netErr = reply->error();
        const QString errStr = reply->errorString();
        reply->deleteLater();

        if (netErr != QNetworkReply::NoError || status >= 400) {
            ApiHealthResult r;
            r.ok = false;
            r.message = errorMessage(body, status, errStr);
            callback(r);
            return;
        }
        const QJsonDocument doc = QJsonDocument::fromJson(body);
        if (!doc.isObject() || !doc.object().value(QStringLiteral("ok")).toBool(false)) {
            ApiHealthResult r;
            r.ok = false;
            r.message = QStringLiteral("Некорректный ответ /v1/health");
            callback(r);
            return;
        }
        ApiHealthResult res;
        res.ok = true;
        res.defaultModel = doc.object().value(QStringLiteral("default_model")).toString();
        res.fallbackModel = doc.object().value(QStringLiteral("fallback_model")).toString();
        res.message = res.defaultModel.isEmpty()
            ? QStringLiteral("Сервер доступен")
            : QStringLiteral("Сервер доступен (%1)").arg(res.defaultModel);

        if (apiKey.trimmed().isEmpty()) {
            callback(res);
            return;
        }
        fetchMe(normalized, apiKey.trimmed(), res, std::move(callback));
    });
}

void PlannerApiClient::fetchMe(
    const QString& normalizedBaseUrl,
    const QString& apiKey,
    ApiHealthResult partial,
    std::function<void(const ApiHealthResult&)> callback) {
    QNetworkRequest req{QUrl(normalizedBaseUrl + QStringLiteral("/v1/me"))};
    req.setRawHeader("Authorization", QByteArray("Bearer ") + apiKey.toUtf8());
    req.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::NoLessSafeRedirectPolicy);
    req.setTransferTimeout(kHealthTimeoutMs);

    QNetworkReply* reply = m_nam.get(req);
    connect(reply, &QNetworkReply::finished, this, [reply, partial = std::move(partial), callback = std::move(callback)]() mutable {
        const QByteArray body = reply->readAll();
        const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        const auto netErr = reply->error();
        const QString errStr = reply->errorString();
        reply->deleteLater();

        if (netErr != QNetworkReply::NoError || status >= 400) {
            partial.ok = false;
            partial.message = errorMessage(body, status, errStr);
            callback(partial);
            return;
        }
        const QJsonDocument doc = QJsonDocument::fromJson(body);
        if (!doc.isObject()) {
            partial.ok = false;
            partial.message = QStringLiteral("Некорректный ответ /v1/me");
            callback(partial);
            return;
        }
        partial.usage = parseUsage(doc.object());
        if (partial.usage.requestsLimitDay > 0 && partial.usage.requestsToday >= 0) {
            const int rem = qMax(0, partial.usage.requestsLimitDay - partial.usage.requestsToday);
            partial.message = QStringLiteral("Подключено · осталось %1/%2 запросов").arg(rem).arg(partial.usage.requestsLimitDay);
        } else {
            partial.message = QStringLiteral("Подключено");
        }
        callback(partial);
    });
}

void PlannerApiClient::sendPlan(
    const QString& baseUrl,
    const QString& apiKey,
    const QString& message,
    const QString& isoDate,
    const QString& timezone,
    const QVariantList& blocks,
    const QVariantList& calendarEvents,
    const QVariantList& tasks,
    const QVariantList& history,
    std::function<void(const ApiPlanResult&)> callback) {
    QString normalized;
    QString err;
    if (!validateApiBaseUrl(baseUrl, &normalized, &err)) {
        ApiPlanResult r;
        r.error = err;
        callback(r);
        return;
    }
    const QString key = apiKey.trimmed();
    if (key.isEmpty()) {
        ApiPlanResult r;
        r.error = QStringLiteral("Сначала привяжите телефон по ссылке");
        callback(r);
        return;
    }
    const QString trimmedMsg = message.trimmed();
    if (trimmedMsg.isEmpty() || trimmedMsg.size() > 4000) {
        ApiPlanResult r;
        r.error = QStringLiteral("Сообщение должно быть от 1 до 4000 символов");
        callback(r);
        return;
    }

    QJsonObject context;
    context.insert(QStringLiteral("blocks"), QJsonArray::fromVariantList(renamed(blocks, blockNames())));
    context.insert(QStringLiteral("calendar_events"), QJsonArray::fromVariantList(renamed(calendarEvents, eventNames())));
    context.insert(QStringLiteral("tasks"), QJsonArray::fromVariantList(renamed(tasks, taskNames())));

    QJsonObject payload;
    payload.insert(QStringLiteral("message"), trimmedMsg);
    payload.insert(QStringLiteral("date"), isoDate);
    payload.insert(QStringLiteral("timezone"), timezone);
    payload.insert(QStringLiteral("context"), context);
    payload.insert(QStringLiteral("history"), QJsonArray::fromVariantList(history));

    QNetworkRequest req{QUrl(normalized + QStringLiteral("/v1/plan"))};
    req.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/json"));
    req.setRawHeader("Authorization", QByteArray("Bearer ") + key.toUtf8());
    req.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::NoLessSafeRedirectPolicy);
    req.setTransferTimeout(kPlanTimeoutMs);

    const QByteArray jsonBytes = QJsonDocument(payload).toJson(QJsonDocument::Compact);
    QNetworkReply* reply = m_nam.post(req, jsonBytes);
    connect(reply, &QNetworkReply::finished, this, [reply, callback = std::move(callback)]() mutable {
        const QByteArray body = reply->readAll();
        const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        const auto netErr = reply->error();
        const QString errStr = reply->errorString();
        reply->deleteLater();

        if (netErr != QNetworkReply::NoError || status >= 400) {
            ApiPlanResult r;
            r.ok = false;
            r.error = errorMessage(body, status, errStr);
            callback(r);
            return;
        }
        ApiPlanResult parsed;
        QString parseError;
        if (!parsePlanResponse(body, &parsed, &parseError)) {
            parsed.ok = false;
            parsed.error = parseError;
        }
        callback(parsed);
    });
}

}
