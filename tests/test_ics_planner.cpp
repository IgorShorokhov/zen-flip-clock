#include "IcsParser.h"
#include "PlannerStore.h"

#include <QTemporaryDir>
#include <QtTest>

using namespace zenflip;

class TestIcsPlanner : public QObject {
    Q_OBJECT

private slots:
    void ssrfUrlValidation() {
        QString normalized;
        QString err;

        QVERIFY(!IcsParser::validateIcsUrl(QStringLiteral("http://example.invalid/cal.ics"), &normalized, &err, false));
        QVERIFY(!IcsParser::validateIcsUrl(QStringLiteral("https://user:pass@example.invalid/cal.ics"), &normalized, &err, false));
        QVERIFY(!IcsParser::validateIcsUrl(QStringLiteral("https://example.invalid:8443/cal.ics"), &normalized, &err, false));
        QVERIFY(!IcsParser::validateIcsUrl(QStringLiteral("https://localhost/cal.ics"), &normalized, &err, false));
        QVERIFY(!IcsParser::validateIcsUrl(QStringLiteral("https://printer.local/cal.ics"), &normalized, &err, false));
        QVERIFY(!IcsParser::validateIcsUrl(QStringLiteral("https://127.0.0.1/cal.ics"), &normalized, &err, false));
        QVERIFY(!IcsParser::validateIcsUrl(QStringLiteral("https://10.0.0.5/cal.ics"), &normalized, &err, false));
        QVERIFY(!IcsParser::validateIcsUrl(QStringLiteral("https://172.16.1.1/cal.ics"), &normalized, &err, false));
        QVERIFY(!IcsParser::validateIcsUrl(QStringLiteral("https://192.168.1.10/cal.ics"), &normalized, &err, false));
        QVERIFY(!IcsParser::validateIcsUrl(QStringLiteral("https://169.254.169.254/latest/meta-data"), &normalized, &err, false));
        QVERIFY(!IcsParser::validateIcsUrl(QStringLiteral("https://[::1]/cal.ics"), &normalized, &err, false));
        QVERIFY(!IcsParser::validateIcsUrl(QStringLiteral("https://[fc00::1]/cal.ics"), &normalized, &err, false));
        QVERIFY(!IcsParser::validateIcsUrl(QStringLiteral("https://[::ffff:127.0.0.1]/cal.ics"), &normalized, &err, false));
        QVERIFY(!IcsParser::validateIcsUrl(QStringLiteral("https://example.invalid/has space.ics"), &normalized, &err, false));

        QVERIFY(IcsParser::validateIcsUrl(QStringLiteral("webcal://calendar.example.invalid/feed.ics"), &normalized, &err, false));
        QCOMPARE(normalized, QStringLiteral("https://calendar.example.invalid/feed.ics"));

        QVERIFY(IcsParser::validateIcsUrl(QStringLiteral("https://calendar.example.invalid/feed.ics?a=1"), &normalized, &err, false));
        QCOMPARE(normalized, QStringLiteral("https://calendar.example.invalid/feed.ics?a=1"));
    }

    void parseAndExpandIcs() {
        const QString ics = QStringLiteral(
            "BEGIN:VCALENDAR\r\n"
            "VERSION:2.0\r\n"
            "X-WR-TIMEZONE:Russian Standard Time\r\n"
            "BEGIN:VEVENT\r\n"
            "UID:ev-weekly\r\n"
            "SUMMARY:Лекция по\r\n"
            "  математике\\, часть 1\r\n"
            "LOCATION:Ауд. 201\r\n"
            "DTSTART;TZID=Russian Standard Time:20261201T100000\r\n"
            "DURATION:PT1H30M\r\n"
            "RRULE:FREQ=WEEKLY;BYDAY=TU,TH;COUNT=6\r\n"
            "EXDATE;TZID=Russian Standard Time:20261203T100000\r\n"
            "END:VEVENT\r\n"
            "BEGIN:VEVENT\r\n"
            "UID:ev-allday\r\n"
            "SUMMARY:Контрольная неделя\r\n"
            "DTSTART;VALUE=DATE:20261208\r\n"
            "DTEND;VALUE=DATE:20261210\r\n"
            "END:VEVENT\r\n"
            "BEGIN:VEVENT\r\n"
            "UID:ev-cancelled\r\n"
            "SUMMARY:Отменено\r\n"
            "STATUS:CANCELLED\r\n"
            "DTSTART:20261208T140000Z\r\n"
            "DTEND:20261208T150000Z\r\n"
            "END:VEVENT\r\n"
            "END:VCALENDAR\r\n");

        const QVector<IcsEvent> events = IcsParser::parseIcs(ics);
        QCOMPARE(events.size(), 2);

        IcsCalendarMeta meta{QStringLiteral("c1"), QStringLiteral("Курс"), QStringLiteral("#4C8DF6")};

        const QVariantList dec01 = IcsParser::eventsForDate(events, QDate(2026, 12, 1), QStringLiteral("Europe/Moscow"), meta);
        QCOMPARE(dec01.size(), 1);
        QCOMPARE(dec01[0].toMap().value(QStringLiteral("title")).toString(), QStringLiteral("Лекция по математике, часть 1"));
        QCOMPARE(dec01[0].toMap().value(QStringLiteral("startMin")).toInt(), 600);
        QCOMPARE(dec01[0].toMap().value(QStringLiteral("endMin")).toInt(), 690);
        QCOMPARE(dec01[0].toMap().value(QStringLiteral("location")).toString(), QStringLiteral("Ауд. 201"));

        const QVariantList dec03 = IcsParser::eventsForDate(events, QDate(2026, 12, 3), QStringLiteral("Europe/Moscow"), meta);
        QVERIFY(dec03.isEmpty());

        const QVariantList dec08 = IcsParser::eventsForDate(events, QDate(2026, 12, 8), QStringLiteral("Europe/Moscow"), meta);
        QCOMPARE(dec08.size(), 2);
        QCOMPARE(dec08[0].toMap().value(QStringLiteral("allDay")).toBool(), true);
        QCOMPARE(dec08[0].toMap().value(QStringLiteral("title")).toString(), QStringLiteral("Контрольная неделя"));
        QCOMPARE(dec08[1].toMap().value(QStringLiteral("allDay")).toBool(), false);

        const QVariantList dec09 = IcsParser::eventsForDate(events, QDate(2026, 12, 9), QStringLiteral("Europe/Moscow"), meta);
        QCOMPARE(dec09.size(), 1);
        QCOMPARE(dec09[0].toMap().value(QStringLiteral("allDay")).toBool(), true);
    }

    void plannerStoreXmlRoundTripAndProposals() {
        QTemporaryDir dir;
        QVERIFY(dir.isValid());

        QString blockId;
        QString taskId;
        QString msgId;

        {
            PlannerStore store(dir.path());
            store.setSelectedDate(QStringLiteral("2026-12-19"));
            blockId = store.addBlock(QStringLiteral("Утренний блок"), 540, 630, QStringLiteral("deep"), QStringLiteral("Заметка"));
            QVERIFY(!blockId.isEmpty());
            taskId = store.addTask(QStringLiteral("Подготовить отчёт"), 4, QStringLiteral("2026-12-20"), 60);
            QVERIFY(!taskId.isEmpty());

            ChatAction addBlockAction;
            addBlockAction.id = PlannerStore::makeId();
            addBlockAction.type = QStringLiteral("add_block");
            addBlockAction.summary = QStringLiteral("14:00–15:00 · Практика");
            addBlockAction.payload = {
                {QStringLiteral("title"), QStringLiteral("Практика")},
                {QStringLiteral("start_min"), 840},
                {QStringLiteral("end_min"), 900},
                {QStringLiteral("category"), QStringLiteral("study")}
            };
            msgId = store.appendChatMessage(
                QStringLiteral("assistant"),
                QStringLiteral("Добавим практику?"),
                QStringLiteral("gemini-helium"),
                false,
                {addBlockAction},
                QStringLiteral("pending"));

            QCOMPARE(store.dayBlocksForSelected().size(), 1);
            QVERIFY(store.save());
        }

        {
            PlannerStore loaded(dir.path());
            QVERIFY(loaded.load());
            loaded.setSelectedDate(QStringLiteral("2026-12-19"));
            QCOMPARE(loaded.dayBlocksForSelected().size(), 1);
            QCOMPARE(loaded.tasksList().size(), 1);
            QCOMPARE(loaded.chatMessagesList().size(), 1);
            QCOMPARE(loaded.chatMessagesList()[0].toMap().value(QStringLiteral("appliedState")).toString(), QStringLiteral("pending"));

            QVERIFY(loaded.applyProposal(msgId));
            QCOMPARE(loaded.dayBlocksForSelected().size(), 2);
            QCOMPARE(loaded.chatMessagesList()[0].toMap().value(QStringLiteral("appliedState")).toString(), QStringLiteral("applied"));
            QVERIFY(!loaded.applyProposal(msgId));

            QVERIFY(loaded.toggleTaskDone(taskId));
            QCOMPARE(loaded.tasksList()[0].toMap().value(QStringLiteral("done")).toBool(), true);
            QVERIFY(loaded.deleteBlock(blockId));
            QCOMPARE(loaded.dayBlocksForSelected().size(), 1);
        }
    }
};

QTEST_MAIN(TestIcsPlanner)
#include "test_ics_planner.moc"
