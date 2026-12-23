#pragma once

#include <QCryptographicHash>
#include <QElapsedTimer>
#include <QFile>
#include <QNetworkAccessManager>
#include <QObject>
#include <QPointer>
#include <QString>
#include <QTimer>
#include <QUrl>

namespace zenflip {

struct ReleaseInfo {
    QString version;
    QString notes;
    QUrl url;
    QByteArray sha256;
    qint64 size = 0;
};

class Updater : public QObject {
    Q_OBJECT
public:
    explicit Updater(const QString& currentVersion, QObject* parent = nullptr);

    static int compareVersions(const QString& a, const QString& b);
    static QString platformKey();
    static bool parseManifest(const QByteArray& body, const QString& baseUrl, const QString& platform, ReleaseInfo* out);

    void setServer(const QString& baseUrl);
    void setPlatform(const QString& key);
    void setDownloadDir(const QString& dir);
    void check(bool byHand);
    void install();
    void resume();

    QString state() const { return m_state; }
    QString message() const { return m_message; }
    QString currentVersion() const { return m_current; }
    bool available() const { return !m_release.version.isEmpty(); }
    const ReleaseInfo& release() const { return m_release; }
    qreal progress() const { return m_progress; }

signals:
    void changed();
    void found(const QString& version);
    void downloaded(const QString& path);

private:
    bool busy() const;
    void setState(const QString& state, const QString& message);
    void download();
    void finishDownload();
    void runInstaller(const QString& path);

    QString m_current;
    QString m_server;
    QString m_platform;
    QString m_dir;
    QString m_state = QStringLiteral("idle");
    QString m_message;
    QString m_announced;
    QString m_readyPath;
    ReleaseInfo m_release;
    qreal m_progress = 0;
    QNetworkAccessManager m_nam;
    QPointer<QNetworkReply> m_reply;
    QFile m_file;
    QCryptographicHash m_hash{QCryptographicHash::Sha256};
    QTimer m_timer;
    QElapsedTimer m_lastCheck;
};

}
