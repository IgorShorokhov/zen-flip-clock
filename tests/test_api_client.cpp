#include "PlannerApiClient.h"

#include <QTcpServer>
#include <QTcpSocket>
#include <QtTest>

using namespace zenflip;

class MockApiServer : public QObject {
    Q_OBJECT
public:
    explicit MockApiServer(QObject* parent = nullptr)
        : QObject(parent) {
        connect(&m_server, &QTcpServer::newConnection, this, &MockApiServer::handleConnection);
    }

    bool listen() {
        return m_server.listen(QHostAddress::LocalHost, 0);
    }

    QString baseUrl() const {
        return QStringLiteral("http://127.0.0.1:%1").arg(m_server.serverPort());
    }

    QByteArray lastAuthHeader;
    QByteArray lastPlanBody;

private:
    void handleConnection() {
        while (QTcpSocket* sock = m_server.nextPendingConnection()) {
            connect(sock, &QTcpSocket::readyRead, this, [this, sock]() {
                const QByteArray raw = sock->readAll();
                const int headerEnd = raw.indexOf("\r\n\r\n");
                if (headerEnd < 0) {
                    return;
                }
                const QByteArray header = raw.left(headerEnd);
                const QByteArray body = raw.mid(headerEnd + 4);
                const QList<QByteArray> lines = header.split('\n');
                const QByteArray reqLine = lines.isEmpty() ? QByteArray() : lines.first().trimmed();

                for (const QByteArray& line : lines) {
                    if (line.toLower().startsWith("authorization:")) {
                        lastAuthHeader = line.mid(14).trimmed();
                    }
                }

                QByteArray respJson;
                if (reqLine.startsWith("GET /v1/health")) {
                    respJson = R"({"ok":true,"default_model":"gemini-helium","fallback_model":"claude-sonnet-5-5"})";
                } else if (reqLine.startsWith("GET /v1/me")) {
                    respJson = R"({"key_id":"k1","label":"test","status":"active","requests_today":3,"requests_limit_day":120,"tokens_today":4200,"tokens_limit_day":150000})";
                } else if (reqLine.startsWith("POST /v1/plan")) {
                    lastPlanBody = body;
                    respJson = R"({"reply":"Предлагаю добавить блок","model":"gemini-helium","fallback_used":false,"actions":[{"type":"add_block","title":"Фокус","start_min":600,"end_min":660,"category":"deep"}],"usage":{"requests_today":4,"requests_limit_day":120,"tokens_today":5100,"tokens_limit_day":150000}})";
                } else {
                    const QByteArray nf = "HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n";
                    sock->write(nf);
                    sock->disconnectFromHost();
                    return;
                }

                const QByteArray resp = "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: "
                                        + QByteArray::number(respJson.size())
                                        + "\r\nConnection: close\r\n\r\n" + respJson;
                sock->write(resp);
                sock->disconnectFromHost();
            });
            connect(sock, &QTcpSocket::disconnected, sock, &QObject::deleteLater);
        }
    }

    QTcpServer m_server;
};

class TestApiClient : public QObject {
    Q_OBJECT

private slots:
    void baseUrlValidation() {
        QString normalized;
        QString err;

        QVERIFY(PlannerApiClient::validateApiBaseUrl(QStringLiteral("https://planner.example.invalid/"), &normalized, &err));
        QCOMPARE(normalized, QStringLiteral("https://planner.example.invalid"));

        QVERIFY(PlannerApiClient::validateApiBaseUrl(QStringLiteral("http://127.0.0.1:8080/"), &normalized, &err));
        QCOMPARE(normalized, QStringLiteral("http://127.0.0.1:8080"));

        QVERIFY(PlannerApiClient::validateApiBaseUrl(QStringLiteral("http://localhost:9000"), &normalized, &err));
        QVERIFY(!PlannerApiClient::validateApiBaseUrl(QStringLiteral("http://planner.example.invalid"), &normalized, &err));
        QVERIFY(!PlannerApiClient::validateApiBaseUrl(QStringLiteral("https://user:pass@planner.example.invalid"), &normalized, &err));
        QVERIFY(!PlannerApiClient::validateApiBaseUrl(QStringLiteral("ftp://planner.example.invalid"), &normalized, &err));
    }

    void strictJsonParsing() {
        ApiPlanResult res;
        QString err;

        QVERIFY(!PlannerApiClient::parsePlanResponse("not json", &res, &err));
        QVERIFY(!PlannerApiClient::parsePlanResponse(R"({"model":"x"})", &res, &err));

        const QByteArray valid = R"({
            "reply": "Готово",
            "model": "gemini-helium",
            "fallback_used": true,
            "actions": [
                {"type": "add_block", "title": "Чтение", "start_min": 600, "end_min": 660, "category": "study"},
                {"type": "eval_script", "code": "bad"}
            ],
            "usage": {"requests_today": 5, "requests_limit_day": 100}
        })";
        QVERIFY(PlannerApiClient::parsePlanResponse(valid, &res, &err));
        QCOMPARE(res.reply, QStringLiteral("Готово"));
        QCOMPARE(res.fallbackUsed, true);
        QCOMPARE(res.actions.size(), 1);
        QCOMPARE(res.actions[0].type, QStringLiteral("add_block"));
        QCOMPARE(res.actions[0].summary, QStringLiteral("10:00–11:00 · Чтение"));
        QCOMPARE(res.usage.requestsToday, 5);
        QCOMPARE(res.usage.requestsLimitDay, 100);
    }

    void loopbackEndToEnd() {
        MockApiServer server;
        QVERIFY(server.listen());

        PlannerApiClient client;
        const QString fakeToken = QStringLiteral("zfc_localtesttoken0001");

        bool healthDone = false;
        ApiHealthResult healthRes;
        client.testConnection(server.baseUrl(), fakeToken, [&](const ApiHealthResult& r) {
            healthRes = r;
            healthDone = true;
        });
        QTRY_VERIFY_WITH_TIMEOUT(healthDone, 5000);
        QVERIFY(healthRes.ok);
        QCOMPARE(healthRes.defaultModel, QStringLiteral("gemini-helium"));
        QCOMPARE(healthRes.usage.requestsToday, 3);
        QCOMPARE(healthRes.usage.requestsLimitDay, 120);
        QCOMPARE(server.lastAuthHeader, QByteArray("Bearer ") + fakeToken.toUtf8());

        bool planDone = false;
        ApiPlanResult planRes;
        client.sendPlan(
            server.baseUrl(),
            fakeToken,
            QStringLiteral("Составь план"),
            QStringLiteral("2026-12-19"),
            QStringLiteral("Europe/Moscow"),
            {}, {}, {}, {},
            [&](const ApiPlanResult& r) {
                planRes = r;
                planDone = true;
            });
        QTRY_VERIFY_WITH_TIMEOUT(planDone, 5000);
        QVERIFY(planRes.ok);
        QCOMPARE(planRes.actions.size(), 1);
        QCOMPARE(planRes.usage.requestsToday, 4);
        QVERIFY(server.lastPlanBody.contains("Europe/Moscow"));
    }
};

QTEST_MAIN(TestApiClient)
#include "test_api_client.moc"
