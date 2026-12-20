#include "PlanSync.h"

#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSignalSpy>
#include <QTcpServer>
#include <QTcpSocket>
#include <QTemporaryDir>
#include <QtTest>

using namespace zenflip;

namespace {

const QString kToken = QStringLiteral("zfl_") + QString(32, QLatin1Char('a'));

struct Request {
    QByteArray line;
    QByteArray auth;
    QJsonObject body;
};

class FakeServer : public QObject {
public:
    FakeServer() {
        connect(&m_server, &QTcpServer::newConnection, this, [this]() {
            while (QTcpSocket* sock = m_server.nextPendingConnection()) {
                connect(sock, &QTcpSocket::readyRead, this, [this, sock]() { read(sock); });
                connect(sock, &QTcpSocket::disconnected, sock, &QObject::deleteLater);
            }
        });
        m_server.listen(QHostAddress::LocalHost, 0);
    }

    QString url() const { return QStringLiteral("http://127.0.0.1:%1").arg(m_server.serverPort()); }

    QVector<Request> synced() const {
        QVector<Request> out;
        for (const Request& r : requests) {
            if (r.line.startsWith("POST /v1/sync")) out.append(r);
        }
        return out;
    }

    void publish(qint64 newRev, const QJsonArray& newItems, const QJsonArray& newEdits = {}) {
        rev = newRev;
        items = newItems;
        edits = newEdits;
        for (const QPointer<QTcpSocket>& sock : std::as_const(m_waiting)) {
            if (sock) answer(sock, 200, {{QStringLiteral("rev"), rev}});
        }
        m_waiting.clear();
    }

    QVector<Request> requests;
    int status = 200;
    qint64 rev = 1;
    QJsonArray items;
    QJsonArray edits;

private:
    void read(QTcpSocket* sock) {
        QByteArray& raw = m_raw[sock];
        raw += sock->readAll();
        const int end = raw.indexOf("\r\n\r\n");
        if (end < 0) return;
        Request r;
        int length = 0;
        for (const QByteArray& line : raw.left(end).split('\n')) {
            const QByteArray clean = line.trimmed();
            if (r.line.isEmpty()) r.line = clean;
            if (clean.toLower().startsWith("content-length:")) length = clean.mid(15).trimmed().toInt();
            if (clean.toLower().startsWith("authorization:")) r.auth = clean.mid(14).trimmed();
        }
        if (raw.size() < end + 4 + length) return;
        r.body = QJsonDocument::fromJson(raw.mid(end + 4, length)).object();
        m_raw.remove(sock);
        requests.append(r);
        if (r.line.startsWith("POST /v1/pair")) {
            const bool known = r.body.value(QStringLiteral("token")).toString() == kToken;
            answer(sock, known ? 200 : 404, known
                ? QJsonObject{{QStringLiteral("key"), QStringLiteral("zfc_key")}, {QStringLiteral("person_id"), QStringLiteral("p1")}, {QStringLiteral("name"), QStringLiteral("Алекс")}}
                : QJsonObject{{QStringLiteral("error"), QStringLiteral("Ссылка уже использована")}});
        } else if (status != 200) {
            answer(sock, status, {{QStringLiteral("error"), QStringLiteral("нет")}});
        } else if (r.line.startsWith("POST /v1/sync")) {
            answer(sock, 200, {{QStringLiteral("rev"), rev}, {QStringLiteral("more"), false}, {QStringLiteral("items"), items}, {QStringLiteral("edits"), edits}});
        } else if (r.line.startsWith("GET /v1/changes")) {
            if (r.line.startsWith("GET /v1/changes?since=" + QByteArray::number(rev) + " ")) m_waiting.append(sock);
            else answer(sock, 200, {{QStringLiteral("rev"), rev}});
        } else {
            answer(sock, 200, {{QStringLiteral("ok"), true}});
        }
    }

    void answer(QTcpSocket* sock, int code, const QJsonObject& body) {
        const QByteArray json = QJsonDocument(body).toJson(QJsonDocument::Compact);
        sock->write("HTTP/1.1 " + QByteArray::number(code) + " X\r\nContent-Type: application/json\r\nContent-Length: "
                    + QByteArray::number(json.size()) + "\r\nConnection: close\r\n\r\n" + json);
        sock->disconnectFromHost();
    }

    QTcpServer m_server;
    QMap<QTcpSocket*, QByteArray> m_raw;
    QVector<QPointer<QTcpSocket>> m_waiting;
};

QJsonObject blockItem(const QString& id, const QString& title, int start) {
    return {{QStringLiteral("kind"), QStringLiteral("block")}, {QStringLiteral("id"), id}, {QStringLiteral("day"), QStringLiteral("2026-12-21")},
            {QStringLiteral("data"), QJsonObject{{QStringLiteral("title"), title}, {QStringLiteral("start_min"), start}, {QStringLiteral("end_min"), start + 60},
                                                  {QStringLiteral("category"), QStringLiteral("study")}, {QStringLiteral("done"), false}, {QStringLiteral("notes"), QString()}}}};
}

}

class TestPlanSync : public QObject {
    Q_OBJECT

private slots:
    void readsLinks() {
        PairLink link;
        QString error;
        QVERIFY(PlanSync::parseLink(QStringLiteral("  https://plan.example.invalid/zfc-api/link#") + kToken, &link, &error));
        QCOMPARE(link.baseUrl, QStringLiteral("https://plan.example.invalid/zfc-api"));
        QCOMPARE(link.token, kToken);

        QVERIFY(PlanSync::parseLink(QStringLiteral("Вот ссылка: https://plan.example.invalid/link#") + kToken + QStringLiteral(" открой"), &link, &error));
        QCOMPARE(link.baseUrl, QStringLiteral("https://plan.example.invalid"));

        const QString inner = QString::fromLatin1(QUrl::toPercentEncoding(QStringLiteral("https://plan.example.invalid/zfc-api/link#") + kToken));
        QVERIFY(PlanSync::parseLink(QStringLiteral("zenflip://pair?link=") + inner, &link, &error));
        QCOMPARE(link.baseUrl, QStringLiteral("https://plan.example.invalid/zfc-api"));
        QCOMPARE(link.token, kToken);

        QVERIFY(!PlanSync::parseLink(QStringLiteral("http://plan.example.invalid/link#") + kToken, &link, &error));
        QVERIFY(!PlanSync::parseLink(QStringLiteral("https://plan.example.invalid/link#zfl_short"), &link, &error));
        QVERIFY(!PlanSync::parseLink(QStringLiteral("https://plan.example.invalid/link#") + kToken + QStringLiteral("b"), &link, &error));
        QVERIFY(!PlanSync::parseLink(QString(), &link, &error));
        QVERIFY(!error.isEmpty());
    }

    void pairsOnce() {
        FakeServer server;
        PlannerStore store(m_dir.filePath(QStringLiteral("pair")));
        PlanSync sync(&store);
        PairResult result;
        bool done = false;
        auto keep = [&](const PairResult& r) { result = r; done = true; };
        sync.pair({server.url(), kToken}, QStringLiteral("Pixel"), keep);
        QTRY_VERIFY(done);
        QVERIFY(result.ok);
        QCOMPARE(result.personId, QStringLiteral("p1"));
        QCOMPARE(server.requests.first().body.value(QStringLiteral("device")).toString(), QStringLiteral("Pixel"));

        done = false;
        sync.pair({server.url(), QStringLiteral("zfl_other")}, QStringLiteral("Pixel"), keep);
        QTRY_VERIFY(done);
        QVERIFY(!result.ok);
        QVERIFY(!result.error.isEmpty());
    }

    void sendsAndReceives() {
        FakeServer server;
        PlannerStore store(m_dir.filePath(QStringLiteral("sync")));
        store.setSelectedDate(QStringLiteral("2026-12-21"));
        const QString mine = store.addBlock(QStringLiteral("Линал"), 600, 660, QStringLiteral("study"), QString());
        QVERIFY(!store.hasPendingChanges());
        store.linkPerson(QStringLiteral("p1"));
        QVERIFY(store.hasPendingChanges());

        PlanSync sync(&store);
        QSignalSpy edited(&sync, &PlanSync::remoteEdited);
        sync.configure(server.url(), QStringLiteral("zfc_key"), QStringLiteral("Europe/Moscow"));
        QTRY_COMPARE(sync.state(), QStringLiteral("ok"));
        QVERIFY(!store.hasPendingChanges());
        const Request first = server.synced().first();
        QCOMPARE(first.auth, QByteArray("Bearer zfc_key"));
        const QJsonObject change = first.body.value(QStringLiteral("changes")).toArray().first().toObject();
        QCOMPARE(change.value(QStringLiteral("id")).toString(), mine);
        QCOMPARE(change.value(QStringLiteral("data")).toObject().value(QStringLiteral("start_min")).toInt(), 600);

        server.publish(2, {blockItem(QStringLiteral("srv1"), QStringLiteral("Физика"), 720)},
                       {QJsonObject{{QStringLiteral("seq"), 1}, {QStringLiteral("id"), QStringLiteral("e1")}, {QStringLiteral("summary"), QStringLiteral("Добавил физику")}, {QStringLiteral("undone"), false}}});
        QTRY_COMPARE(store.dayBlocksForSelected().size(), 2);
        QCOMPARE(edited.size(), 1);
        QCOMPARE(store.chatMessagesList().last().toMap().value(QStringLiteral("appliedState")).toString(), QStringLiteral("remote"));
        QCOMPARE(store.syncRev(), 2);

        server.publish(3, {QJsonObject{{QStringLiteral("kind"), QStringLiteral("block")}, {QStringLiteral("id"), QStringLiteral("srv1")}, {QStringLiteral("day"), QString()}, {QStringLiteral("data"), QJsonValue::Null}}},
                       {QJsonObject{{QStringLiteral("seq"), 1}, {QStringLiteral("id"), QStringLiteral("e1")}, {QStringLiteral("summary"), QStringLiteral("Добавил физику")}, {QStringLiteral("undone"), true}}});
        QTRY_COMPARE(store.dayBlocksForSelected().size(), 1);
        QCOMPARE(store.chatMessagesList().last().toMap().value(QStringLiteral("appliedState")).toString(), QStringLiteral("undone"));
        QCOMPARE(edited.size(), 1);

        const int before = server.synced().size();
        server.items = {};
        QVERIFY(store.deleteBlock(mine));
        QTRY_VERIFY(server.synced().size() > before);
        const QJsonObject removed = server.synced().last().body.value(QStringLiteral("changes")).toArray().first().toObject();
        QCOMPARE(removed.value(QStringLiteral("id")).toString(), mine);
        QVERIFY(removed.value(QStringLiteral("data")).isNull());
    }

    void keepsChangesWhenOffline() {
        FakeServer server;
        server.status = 500;
        const QString path = m_dir.filePath(QStringLiteral("offline"));
        {
            PlannerStore store(path);
            store.linkPerson(QStringLiteral("p1"));
            store.addTask(QStringLiteral("Сдать отчёт"), 2, QString(), 30);
            PlanSync sync(&store);
            sync.configure(server.url(), QStringLiteral("zfc_key"), QStringLiteral("UTC"));
            QTRY_COMPARE(sync.state(), QStringLiteral("offline"));
            QVERIFY(store.hasPendingChanges());
        }
        PlannerStore again(path);
        QVERIFY(again.load());
        QVERIFY(again.hasPendingChanges());
        QCOMPARE(again.personId(), QStringLiteral("p1"));
    }

    void stopsWhenRemoved() {
        FakeServer server;
        server.status = 401;
        PlannerStore store(m_dir.filePath(QStringLiteral("removed")));
        store.linkPerson(QStringLiteral("p1"));
        PlanSync sync(&store);
        sync.configure(server.url(), QStringLiteral("zfc_key"), QStringLiteral("UTC"));
        QTRY_COMPARE(sync.state(), QStringLiteral("revoked"));
        const int count = server.requests.size();
        store.addTask(QStringLiteral("Тихо"), 2, QString(), 30);
        sync.syncNow();
        QTest::qWait(900);
        QCOMPARE(server.requests.size(), count);
    }

    void ownNewerChangeWins() {
        PlannerStore store(m_dir.filePath(QStringLiteral("own")));
        store.setSelectedDate(QStringLiteral("2026-12-21"));
        store.linkPerson(QStringLiteral("p1"));
        const QString id = store.addBlock(QStringLiteral("Моё"), 600, 660, QStringLiteral("deep"), QString());
        const QVector<PlanChange> sent = store.pendingChanges(10);
        QTest::qWait(5);
        QVERIFY(store.updateBlock(id, QStringLiteral("Моё новое"), 600, 660, QStringLiteral("deep"), false, QString()));
        store.confirmChanges(sent);
        QVERIFY(store.hasPendingChanges());
        store.applyRemote(PlanSync::parseItems({blockItem(id, QStringLiteral("Чужое"), 600)}), 5);
        QCOMPARE(store.dayBlocksForSelected().first().toMap().value(QStringLiteral("title")).toString(), QStringLiteral("Моё новое"));
    }

    void realServer() {
        const QString text = qEnvironmentVariable("ZENFLIP_TEST_LINK");
        if (text.isEmpty()) QSKIP("ZENFLIP_TEST_LINK is not set");
        PairLink link;
        QVERIFY(PlanSync::parseLink(text, &link));
        PlannerStore store(m_dir.filePath(QStringLiteral("real")));
        store.setSelectedDate(QDate::currentDate().toString(Qt::ISODate));
        store.addBlock(QStringLiteral("Проверка связи"), 600, 660, QStringLiteral("study"), QString());
        PlanSync sync(&store);
        PairResult result;
        bool done = false;
        sync.pair(link, QStringLiteral("test"), [&](const PairResult& r) { result = r; done = true; });
        QTRY_VERIFY_WITH_TIMEOUT(done, 20000);
        QVERIFY2(result.ok, qPrintable(result.error));
        store.linkPerson(result.personId);
        QSignalSpy edited(&sync, &PlanSync::remoteEdited);
        sync.configure(result.baseUrl, result.key, QStringLiteral("Europe/Moscow"));
        QTRY_COMPARE_WITH_TIMEOUT(sync.state(), QStringLiteral("ok"), 20000);
        QVERIFY(!store.hasPendingChanges());
        qInfo("ready");
        if (!qEnvironmentVariableIsSet("ZENFLIP_TEST_WAIT")) return;
        QTRY_COMPARE_WITH_TIMEOUT(edited.size(), 1, 60000);
        const QString id = store.chatMessagesList().last().toMap().value(QStringLiteral("id")).toString();
        const int before = store.dayBlocksForSelected().size();
        bool undone = false;
        sync.undoEdit(id, [&](bool ok, const QString&) { undone = ok; });
        QTRY_VERIFY_WITH_TIMEOUT(undone, 20000);
        QTRY_COMPARE_WITH_TIMEOUT(store.dayBlocksForSelected().size(), before - 1, 20000);
    }

private:
    QTemporaryDir m_dir;
};

QTEST_MAIN(TestPlanSync)
#include "test_plan_sync.moc"
