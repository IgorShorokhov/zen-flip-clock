#include "Updater.h"

#include "Platform.h"
#include "PlannerApiClient.h"

#include <QDesktopServices>
#include <QDir>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QStandardPaths>
#include <QVersionNumber>

#ifndef ZENFLIP_UPDATE_SERVER
#define ZENFLIP_UPDATE_SERVER ""
#endif

namespace zenflip {

namespace {

constexpr int kCheckEveryMs = 6 * 60 * 60 * 1000;
constexpr int kTimeoutMs = 20000;
constexpr qint64 kMaxSize = 400LL * 1024 * 1024;
constexpr int kStatusPending = -1;
constexpr int kStatusSuccess = 0;
constexpr int kStatusAborted = 3;

QNetworkRequest request(const QUrl& url) {
    QNetworkRequest req(url);
    req.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::NoLessSafeRedirectPolicy);
    req.setTransferTimeout(kTimeoutMs);
    return req;
}

QString sizeText(qint64 bytes) {
    return QStringLiteral("%1 МБ").arg(qMax<qint64>(1, (bytes + 512 * 1024) / (1024 * 1024)));
}

}

Updater::Updater(const QString& currentVersion, QObject* parent)
    : QObject(parent)
    , m_current(currentVersion)
    , m_server(QStringLiteral(ZENFLIP_UPDATE_SERVER))
    , m_platform(platformKey())
    , m_dir(QStandardPaths::writableLocation(QStandardPaths::CacheLocation) + QStringLiteral("/update")) {
    m_message = QStringLiteral("Обновления приходят с сервера планировщика");
    m_timer.setInterval(kCheckEveryMs);
    connect(&m_timer, &QTimer::timeout, this, [this]() { check(false); });
}

int Updater::compareVersions(const QString& a, const QString& b) {
    return QVersionNumber::compare(QVersionNumber::fromString(a), QVersionNumber::fromString(b));
}

QString Updater::platformKey() {
#if defined(Q_OS_ANDROID)
    return QStringLiteral("android");
#elif defined(Q_OS_MACOS)
    return QStringLiteral("macos");
#elif defined(Q_OS_WIN)
    return QStringLiteral("windows");
#else
    return QStringLiteral("linux");
#endif
}

bool Updater::parseManifest(const QByteArray& body, const QString& baseUrl, const QString& platform, ReleaseInfo* out) {
    const QJsonObject root = QJsonDocument::fromJson(body).object();
    const QJsonObject file = root.value(QStringLiteral("files")).toObject().value(platform).toObject();
    const QString version = root.value(QStringLiteral("version")).toString();
    const QString name = file.value(QStringLiteral("name")).toString();
    const QByteArray sha = QByteArray::fromHex(file.value(QStringLiteral("sha256")).toString().toLatin1());
    const qint64 size = file.value(QStringLiteral("size")).toInteger();
    if (QVersionNumber::fromString(version).segmentCount() < 2 || name.isEmpty()
        || name.contains(QLatin1Char('/')) || name.contains(QLatin1String(".."))
        || sha.size() != 32 || size <= 0 || size > kMaxSize) {
        return false;
    }
    out->version = version;
    out->notes = root.value(QStringLiteral("notes")).toString();
    out->url = QUrl(baseUrl + QStringLiteral("/v1/app/files/") + QString::fromLatin1(QUrl::toPercentEncoding(name)));
    out->sha256 = sha;
    out->size = size;
    return out->url.isValid();
}

void Updater::setServer(const QString& baseUrl) {
    QString normalized;
    const QString wanted = baseUrl.isEmpty() ? QStringLiteral(ZENFLIP_UPDATE_SERVER) : baseUrl;
    if (!wanted.isEmpty() && !PlannerApiClient::validateApiBaseUrl(wanted, &normalized)) {
        return;
    }
    if (normalized == m_server && m_timer.isActive()) {
        return;
    }
    m_server = normalized;
    if (m_server.isEmpty()) {
        m_timer.stop();
        setState(QStringLiteral("idle"), QStringLiteral("Подключите планировщик, и обновления будут приходить с его сервера"));
        return;
    }
    m_timer.start();
    check(false);
}

void Updater::setPlatform(const QString& key) { m_platform = key; }
void Updater::setDownloadDir(const QString& dir) { m_dir = dir; }

void Updater::setState(const QString& state, const QString& message) {
    m_state = state;
    m_message = message;
    emit changed();
}

bool Updater::busy() const {
    return m_state == QLatin1String("downloading") || m_state == QLatin1String("installing");
}

void Updater::check(bool byHand) {
    if (m_state == QLatin1String("checking") || busy()) {
        return;
    }
    if (m_server.isEmpty()) {
        setState(QStringLiteral("idle"), QStringLiteral("Подключите планировщик, и обновления будут приходить с его сервера"));
        return;
    }
    if (byHand) {
        setState(QStringLiteral("checking"), QStringLiteral("Спрашиваю сервер"));
    }
    m_lastCheck.start();
    const QString server = m_server;
    QNetworkReply* reply = m_nam.get(request(QUrl(server + QStringLiteral("/v1/app/latest"))));
    connect(reply, &QNetworkReply::finished, this, [this, reply, server, byHand]() {
        reply->deleteLater();
        if (busy() || server != m_server) {
            return;
        }
        const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        if (reply->error() != QNetworkReply::NoError && status != 404) {
            if (byHand) {
                setState(QStringLiteral("error"), QStringLiteral("Сервер не отвечает. Проверьте интернет"));
            }
            return;
        }
        ReleaseInfo info;
        const bool fresh = status == 200 && parseManifest(reply->readAll(), server, m_platform, &info)
            && compareVersions(info.version, m_current) > 0;
        if (!fresh) {
            m_release = {};
            setState(QStringLiteral("idle"), QStringLiteral("Стоит последняя версия"));
            return;
        }
        if (info.version != m_release.version) {
            m_readyPath.clear();
        }
        m_release = info;
        setState(QStringLiteral("available"), QStringLiteral("Можно обновить, %1").arg(sizeText(info.size)));
        if (!byHand && m_announced != info.version) {
            m_announced = info.version;
            emit found(info.version);
        }
    });
}

void Updater::install() {
    if (!available() || busy()) {
        return;
    }
    if (m_platform != QLatin1String("android")) {
        QDesktopServices::openUrl(m_release.url);
        setState(QStringLiteral("available"), QStringLiteral("Файл скачивается в браузере, откройте его после загрузки"));
        return;
    }
    if (!m_readyPath.isEmpty() && QFile::exists(m_readyPath)) {
        runInstaller(m_readyPath);
        return;
    }
    download();
}

void Updater::download() {
    QDir(m_dir).removeRecursively();
    QDir().mkpath(m_dir);
    m_file.setFileName(m_dir + QStringLiteral("/zenflip.apk"));
    if (!m_file.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        setState(QStringLiteral("error"), QStringLiteral("На телефоне не хватает места для обновления"));
        return;
    }
    m_hash.reset();
    m_progress = 0;
    setState(QStringLiteral("downloading"), QStringLiteral("Скачиваю %1").arg(sizeText(m_release.size)));
    m_reply = m_nam.get(request(m_release.url));
    connect(m_reply, &QNetworkReply::readyRead, this, [this]() {
        const QByteArray part = m_reply->readAll();
        if (m_file.size() + part.size() > m_release.size || m_file.write(part) != part.size()) {
            m_reply->abort();
            return;
        }
        m_hash.addData(part);
        m_progress = qreal(m_file.pos()) / m_release.size;
        emit changed();
    });
    connect(m_reply, &QNetworkReply::finished, this, &Updater::finishDownload);
}

void Updater::finishDownload() {
    const bool ok = m_reply->error() == QNetworkReply::NoError
        && m_reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt() == 200;
    m_reply->deleteLater();
    m_reply = nullptr;
    const bool whole = m_file.pos() == m_release.size;
    m_file.close();
    if (!ok || !whole) {
        m_file.remove();
        setState(QStringLiteral("error"), QStringLiteral("Загрузка прервалась. Нажмите, чтобы попробовать ещё раз"));
        return;
    }
    if (m_hash.result() != m_release.sha256) {
        m_file.remove();
        setState(QStringLiteral("error"), QStringLiteral("Файл повреждён при загрузке. Попробуйте ещё раз"));
        return;
    }
    m_readyPath = m_file.fileName();
    emit downloaded(m_readyPath);
    runInstaller(m_readyPath);
}

void Updater::runInstaller(const QString& path) {
    if (!platform::canInstall()) {
        setState(QStringLiteral("permission"), QStringLiteral("Разрешите ZenFlip устанавливать обновления и вернитесь сюда"));
        platform::askInstallPermission();
        return;
    }
    setState(QStringLiteral("installing"), QStringLiteral("Приложение закроется, потом откройте его снова"));
    const QString error = platform::installPackage(path, [this](int status, const QString& text) {
        if (status == kStatusPending || status == kStatusSuccess) {
            return;
        }
        setState(QStringLiteral("error"), status == kStatusAborted
            ? QStringLiteral("Установка отменена")
            : QStringLiteral("Android не установил обновление: %1").arg(text));
    });
    if (!error.isEmpty()) {
        setState(QStringLiteral("error"), error);
    }
}

void Updater::resume() {
    if (m_state == QLatin1String("permission") && platform::canInstall()) {
        runInstaller(m_readyPath);
        return;
    }
    if (m_timer.isActive() && m_lastCheck.hasExpired(kCheckEveryMs)) {
        check(false);
    }
}

}
