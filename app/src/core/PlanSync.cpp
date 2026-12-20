#include "PlanSync.h"

#include "PlannerApiClient.h"

#include <QDateTime>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QUrl>
#include <QUrlQuery>

namespace zenflip {

PlanSync::PlanSync(PlannerStore* store, QObject* parent)
    : QObject(parent)
    , m_store(store) {
    m_push.setSingleShot(true);
    m_push.setInterval(700);
    m_retry.setSingleShot(true);
    connect(&m_push, &QTimer::timeout, this, &PlanSync::syncNow);
    connect(&m_retry, &QTimer::timeout, this, &PlanSync::syncNow);
    connect(m_store, &PlannerStore::locallyChanged, this, [this]() {
        if (configured()) m_push.start();
    });
}

QString PlanSync::state() const { return m_state; }
QString PlanSync::message() const { return m_message; }
bool PlanSync::configured() const { return !m_baseUrl.isEmpty() && !m_key.isEmpty(); }

bool PlanSync::parseLink(const QString& text, PairLink* out, QString* errorOut) {
    auto fail = [errorOut](const QString& message) {
        if (errorOut) *errorOut = message;
        return false;
    };
    QString source = text.trimmed();
    const QUrl opened(source);
    if (opened.scheme() == QStringLiteral("zenflip")) {
        source = QUrlQuery(opened).queryItemValue(QStringLiteral("link"), QUrl::FullyDecoded);
    }
    static const QRegularExpression pattern(QStringLiteral("(https?://[^\\s#?]+)/link#(zfl_[A-Za-z0-9_-]{32})(?![A-Za-z0-9_-])"));
    const QRegularExpressionMatch match = pattern.match(source);
    if (!match.hasMatch()) {
        return fail(QStringLiteral("Это не похоже на ссылку привязки. Вставьте её целиком"));
    }
    PairLink link;
    link.token = match.captured(2);
    QString reason;
    if (!PlannerApiClient::validateApiBaseUrl(match.captured(1), &link.baseUrl, &reason)) {
        return fail(reason);
    }
    if (out) *out = link;
    return true;
}

QVector<PlanChange> PlanSync::parseItems(const QJsonArray& items) {
    QVector<PlanChange> out;
    for (const QJsonValue& value : items) {
        const QJsonObject obj = value.toObject();
        PlanChange item;
        item.kind = obj.value(QStringLiteral("kind")).toString();
        item.id = obj.value(QStringLiteral("id")).toString();
        item.day = obj.value(QStringLiteral("day")).toString();
        item.deleted = !obj.value(QStringLiteral("data")).isObject();
        item.data = obj.value(QStringLiteral("data")).toObject().toVariantMap();
        if (!item.id.isEmpty() && (item.kind == QStringLiteral("block") || item.kind == QStringLiteral("task"))) {
            out.append(item);
        }
    }
    return out;
}

QNetworkRequest PlanSync::request(const QString& path, int timeoutMs) const {
    QNetworkRequest req{QUrl(m_baseUrl + path)};
    req.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/json"));
    req.setRawHeader("Authorization", QByteArray("Bearer ") + m_key.toUtf8());
    req.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::ManualRedirectPolicy);
    req.setTransferTimeout(timeoutMs);
    return req;
}

void PlanSync::pair(const PairLink& link, const QString& device, std::function<void(const PairResult&)> callback) {
    QNetworkRequest req{QUrl(link.baseUrl + QStringLiteral("/v1/pair"))};
    req.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/json"));
    req.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::ManualRedirectPolicy);
    req.setTransferTimeout(kSyncTimeoutMs);
    const QJsonObject body{{QStringLiteral("token"), link.token}, {QStringLiteral("device"), device.left(60)}};
    QNetworkReply* reply = m_nam.post(req, QJsonDocument(body).toJson(QJsonDocument::Compact));
    connect(reply, &QNetworkReply::finished, this, [reply, base = link.baseUrl, callback = std::move(callback)]() {
        reply->deleteLater();
        const QByteArray answer = reply->readAll();
        const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        const QJsonObject obj = QJsonDocument::fromJson(answer).object();
        PairResult result;
        result.baseUrl = base;
        result.key = obj.value(QStringLiteral("key")).toString();
        result.personId = obj.value(QStringLiteral("person_id")).toString();
        result.name = obj.value(QStringLiteral("name")).toString();
        result.ok = status == 200 && !result.key.isEmpty() && !result.personId.isEmpty();
        if (!result.ok) {
            result.error = status == 0
                ? QStringLiteral("Нет связи с сервером. Проверьте интернет")
                : PlannerApiClient::errorMessage(answer, status, reply->errorString());
        }
        callback(result);
    });
}

void PlanSync::configure(const QString& baseUrl, const QString& key, const QString& timezone) {
    ++m_session;
    stopWaiting();
    if (m_sync) m_sync->abort();
    m_push.stop();
    m_retry.stop();
    m_baseUrl = baseUrl;
    m_key = key;
    m_timezone = timezone;
    m_failures = 0;
    m_again = false;
    if (!configured()) {
        setState(QStringLiteral("off"));
        return;
    }
    syncNow();
}

void PlanSync::disconnectDevice() {
    if (configured()) {
        QNetworkReply* reply = m_nam.post(request(QStringLiteral("/v1/unpair"), kSyncTimeoutMs), QByteArray("{}"));
        connect(reply, &QNetworkReply::finished, reply, &QObject::deleteLater);
    }
    configure(QString(), QString(), QString());
}

void PlanSync::setActive(bool active) {
    if (m_active == active) {
        return;
    }
    m_active = active;
    if (active) {
        m_failures = 0;
        syncNow();
        return;
    }
    stopWaiting();
    m_retry.stop();
    if (m_push.isActive()) {
        m_push.stop();
        send();
    }
}

void PlanSync::syncNow() {
    if (!configured() || m_state == QStringLiteral("revoked")) {
        return;
    }
    m_push.stop();
    m_retry.stop();
    if (m_sync) {
        m_again = true;
        return;
    }
    send();
}

void PlanSync::send() {
    if (!configured() || m_sync) {
        return;
    }
    stopWaiting();
    const qint64 now = QDateTime::currentMSecsSinceEpoch();
    QVector<PlanChange> sent;
    QJsonArray changes;
    int bytes = 0;
    const QVector<PlanChange> pending = m_store->pendingChanges(kBatchItems);
    for (const PlanChange& change : pending) {
        QJsonObject obj{
            {QStringLiteral("kind"), change.kind},
            {QStringLiteral("id"), change.id},
            {QStringLiteral("day"), change.day},
            {QStringLiteral("age_ms"), qMax<qint64>(0, now - change.editedMs)},
            {QStringLiteral("data"), change.deleted ? QJsonValue(QJsonValue::Null) : QJsonValue(QJsonObject::fromVariantMap(change.data))}
        };
        bytes += QJsonDocument(obj).toJson(QJsonDocument::Compact).size();
        if (bytes > kBatchBytes && !sent.isEmpty()) {
            break;
        }
        changes.append(obj);
        sent.append(change);
    }
    const QJsonObject body{
        {QStringLiteral("since"), m_store->syncRev()},
        {QStringLiteral("timezone"), m_timezone},
        {QStringLiteral("changes"), changes}
    };
    setState(QStringLiteral("syncing"));
    QNetworkReply* reply = m_nam.post(request(QStringLiteral("/v1/sync"), kSyncTimeoutMs), QJsonDocument(body).toJson(QJsonDocument::Compact));
    m_sync = reply;
    connect(reply, &QNetworkReply::finished, this, [this, reply, sent, session = m_session]() {
        reply->deleteLater();
        if (m_sync == reply) m_sync = nullptr;
        if (session == m_session) finishSync(reply, sent);
    });
}

void PlanSync::finishSync(QNetworkReply* reply, const QVector<PlanChange>& sent) {
    const QByteArray answer = reply->readAll();
    const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
    const QJsonObject obj = QJsonDocument::fromJson(answer).object();
    if (status != 200 || !obj.value(QStringLiteral("items")).isArray()) {
        m_again = false;
        failed(status, PlannerApiClient::errorMessage(answer, status, reply->errorString()), reply->rawHeader("Retry-After").toInt());
        return;
    }
    m_failures = 0;
    m_store->confirmChanges(sent);
    m_store->applyRemote(parseItems(obj.value(QStringLiteral("items")).toArray()), obj.value(QStringLiteral("rev")).toInteger());

    QVector<RemoteEdit> edits;
    const QJsonArray list = obj.value(QStringLiteral("edits")).toArray();
    for (const QJsonValue& value : list) {
        const QJsonObject e = value.toObject();
        edits.append({e.value(QStringLiteral("seq")).toInteger(), e.value(QStringLiteral("id")).toString(),
                      e.value(QStringLiteral("summary")).toString(), e.value(QStringLiteral("undone")).toBool()});
    }
    const QStringList fresh = m_store->applyRemoteEdits(edits);
    for (const QString& summary : fresh) {
        emit remoteEdited(summary);
    }

    if (obj.value(QStringLiteral("more")).toBool() || m_store->hasPendingChanges() || m_again) {
        m_again = false;
        send();
        return;
    }
    setState(QStringLiteral("ok"));
    wait();
}

void PlanSync::wait() {
    if (!m_active || !configured() || m_wait) {
        return;
    }
    const qint64 since = m_store->syncRev();
    QNetworkReply* reply = m_nam.get(request(QStringLiteral("/v1/changes?since=%1").arg(since), kWaitTimeoutMs));
    m_wait = reply;
    connect(reply, &QNetworkReply::finished, this, [this, reply, since]() {
        reply->deleteLater();
        if (m_wait != reply) {
            return;
        }
        m_wait = nullptr;
        const QByteArray answer = reply->readAll();
        const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        const QJsonValue rev = QJsonDocument::fromJson(answer).object().value(QStringLiteral("rev"));
        if (status != 200 || !rev.isDouble()) {
            failed(status, PlannerApiClient::errorMessage(answer, status, reply->errorString()), reply->rawHeader("Retry-After").toInt());
            return;
        }
        m_failures = 0;
        if (rev.toInteger() != since) send();
        else wait();
    });
}

void PlanSync::stopWaiting() {
    if (QNetworkReply* reply = m_wait) {
        m_wait = nullptr;
        reply->abort();
    }
}

void PlanSync::failed(int status, const QString& message, int retryAfter) {
    if (status == 401 || status == 403) {
        stopWaiting();
        setState(QStringLiteral("revoked"), QStringLiteral("Устройство отвязано. Попросите новую ссылку"));
        return;
    }
    ++m_failures;
    setState(QStringLiteral("offline"), status == 0 ? QStringLiteral("Нет связи. Изменения сохранены и уйдут позже") : message);
    if (m_active) {
        const int pause = qMin(60, 5 << qMin(4, m_failures - 1));
        m_retry.start(qMax(pause, qMin(900, retryAfter)) * 1000);
    }
}

void PlanSync::undoEdit(const QString& editId, std::function<void(bool, const QString&)> callback) {
    if (!configured()) {
        callback(false, QStringLiteral("Телефон не привязан"));
        return;
    }
    const QString path = QStringLiteral("/v1/edits/%1/undo").arg(QString::fromLatin1(QUrl::toPercentEncoding(editId)));
    QNetworkReply* reply = m_nam.post(request(path, kSyncTimeoutMs), QByteArray("{}"));
    connect(reply, &QNetworkReply::finished, this, [this, reply, callback = std::move(callback)]() {
        reply->deleteLater();
        const QByteArray answer = reply->readAll();
        const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        const bool ok = status == 200;
        callback(ok, ok ? QString() : (status == 0 ? QStringLiteral("Нет связи, отменить не получилось")
                                                   : PlannerApiClient::errorMessage(answer, status, reply->errorString())));
        syncNow();
    });
}

void PlanSync::setState(const QString& state, const QString& message) {
    if (m_state == state && m_message == message) {
        return;
    }
    m_state = state;
    m_message = message;
    emit stateChanged();
}

}
