#include <QCryptographicHash>
#include <QFile>
#include <QSignalSpy>
#include <QTcpServer>
#include <QTcpSocket>
#include <QTemporaryDir>
#include <QTest>

#include "core/Updater.h"

using zenflip::ReleaseInfo;
using zenflip::Updater;

namespace {

class FakeServer : public QTcpServer {
public:
    QByteArray manifest;
    QByteArray file;
    QList<QByteArray> asked;

    FakeServer() {
        listen(QHostAddress::LocalHost);
        connect(this, &QTcpServer::newConnection, this, [this]() {
            QTcpSocket* socket = nextPendingConnection();
            connect(socket, &QTcpSocket::readyRead, this, [this, socket]() {
                const QByteArray path = socket->readAll().split(' ').value(1);
                asked.append(path);
                const QByteArray body = path == "/v1/app/latest" ? manifest : file;
                const QByteArray status = body.isEmpty() ? "404 Not Found" : "200 OK";
                socket->write("HTTP/1.1 " + status + "\r\nContent-Length: " + QByteArray::number(body.size())
                    + "\r\nConnection: close\r\n\r\n" + body);
                socket->disconnectFromHost();
            });
        });
    }

    QString url() const { return QStringLiteral("http://127.0.0.1:%1").arg(serverPort()); }
};

QByteArray manifestFor(const QByteArray& version, const QByteArray& file, const QByteArray& name = "ZenFlip.apk") {
    return R"({"version":")" + version + R"(","notes":"Новый вид","files":{"android":{"name":")" + name
        + R"(","sha256":")" + QCryptographicHash::hash(file, QCryptographicHash::Sha256).toHex()
        + R"(","size":)" + QByteArray::number(file.size()) + "}}}";
}

}

class TestUpdater : public QObject {
    Q_OBJECT

private slots:
    void comparesVersionsByNumbers() {
        QVERIFY(Updater::compareVersions("1.10.0", "1.9.9") > 0);
        QVERIFY(Updater::compareVersions("1.3.0", "1.3.0") == 0);
        QVERIFY(Updater::compareVersions("1.2.9", "1.3.0") < 0);
    }

    void readsManifest() {
        ReleaseInfo info;
        QVERIFY(Updater::parseManifest(manifestFor("1.4.0", "apk"), "https://host/api", "android", &info));
        QCOMPARE(info.version, QString("1.4.0"));
        QCOMPARE(info.notes, QString("Новый вид"));
        QCOMPARE(info.url, QUrl("https://host/api/v1/app/files/ZenFlip.apk"));
        QCOMPARE(info.size, 3);
        QVERIFY(!Updater::parseManifest(manifestFor("1.4.0", "apk"), "https://host/api", "windows", &info));
    }

    void refusesBadManifest_data() {
        QTest::addColumn<QByteArray>("body");
        QTest::newRow("not json") << QByteArray("<html>");
        QTest::newRow("no version") << manifestFor("", "apk");
        QTest::newRow("path in name") << manifestFor("1.4.0", "apk", "../evil.apk");
        QTest::newRow("empty file") << manifestFor("1.4.0", "");
        QTest::newRow("short hash") << QByteArray(R"({"version":"1.4.0","files":{"android":{"name":"a.apk","sha256":"abcd","size":3}}})");
    }

    void refusesBadManifest() {
        QFETCH(QByteArray, body);
        ReleaseInfo info;
        QVERIFY(!Updater::parseManifest(body, "https://host/api", "android", &info));
    }

    void announcesNewVersionOnce() {
        FakeServer server;
        server.manifest = manifestFor("1.4.0", "apk");
        Updater updater("1.3.0");
        updater.setPlatform("android");
        QSignalSpy found(&updater, &Updater::found);
        updater.setServer(server.url());
        QTRY_COMPARE(updater.state(), QString("available"));
        QVERIFY(updater.available());
        updater.check(false);
        QTRY_COMPARE(server.asked.size(), 2);
        QTest::qWait(50);
        QCOMPARE(found.count(), 1);
    }

    void staysQuietOnSameVersion() {
        FakeServer server;
        server.manifest = manifestFor("1.3.0", "apk");
        Updater updater("1.3.0");
        updater.setPlatform("android");
        QSignalSpy found(&updater, &Updater::found);
        updater.setServer(server.url());
        QTRY_COMPARE(updater.message(), QString("Стоит последняя версия"));
        QVERIFY(!updater.available());
        QCOMPARE(found.count(), 0);
    }

    void downloadsAndChecksFile() {
        FakeServer server;
        QTemporaryDir dir;
        server.file = QByteArray(700000, 'z');
        server.manifest = manifestFor("1.4.0", server.file);
        Updater updater("1.3.0");
        updater.setPlatform("android");
        updater.setDownloadDir(dir.path() + "/update");
        updater.setServer(server.url());
        QTRY_VERIFY(updater.available());
        QSignalSpy downloaded(&updater, &Updater::downloaded);
        updater.install();
        QTRY_COMPARE(downloaded.count(), 1);
        QFile saved(downloaded.first().first().toString());
        QVERIFY(saved.open(QIODevice::ReadOnly));
        QCOMPARE(saved.readAll(), server.file);
        QCOMPARE(updater.progress(), 1.0);
    }

    void dropsBrokenFile() {
        FakeServer server;
        QTemporaryDir dir;
        server.manifest = manifestFor("1.4.0", "good");
        server.file = "evil";
        Updater updater("1.3.0");
        updater.setPlatform("android");
        updater.setDownloadDir(dir.path() + "/update");
        updater.setServer(server.url());
        QTRY_VERIFY(updater.available());
        QSignalSpy downloaded(&updater, &Updater::downloaded);
        updater.install();
        QTRY_COMPARE(updater.state(), QString("error"));
        QCOMPARE(downloaded.count(), 0);
        QVERIFY(!QFile::exists(dir.path() + "/update/zenflip.apk"));
    }

    void saysWhenServerIsSilent() {
        Updater updater("1.3.0");
        updater.setServer("http://127.0.0.1:1");
        updater.check(true);
        QTRY_COMPARE(updater.state(), QString("error"));
    }
};

QTEST_GUILESS_MAIN(TestUpdater)
#include "test_updater.moc"
