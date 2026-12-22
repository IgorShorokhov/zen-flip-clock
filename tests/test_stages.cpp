#include "StageTimeline.h"

#include <QtTest>

using namespace zenflip;

namespace {

QVariantMap block(const QString& id, int start, int end, bool done = false) {
    return {{QStringLiteral("id"), id}, {QStringLiteral("title"), id}, {QStringLiteral("startMin"), start},
            {QStringLiteral("endMin"), end}, {QStringLiteral("category"), QStringLiteral("study")}, {QStringLiteral("done"), done}};
}

QString titleOf(const QVariantMap& result) {
    return result.value(QStringLiteral("current")).toMap().value(QStringLiteral("title")).toString();
}

QString stateOf(const QVariantMap& result) {
    return result.value(QStringLiteral("state")).toString();
}

}

class TestStages : public QObject {
    Q_OBJECT

private slots:
    void countsDownCurrentStageAndListsNext() {
        const QVariantList list = stages::collect({block("b", 660, 700), block("a", 600, 640)}, {});
        const QVariantMap r = stages::evaluate(list, 610 * 60 + 30);
        QCOMPARE(stateOf(r), QStringLiteral("running"));
        QCOMPARE(titleOf(r), QStringLiteral("a"));
        QCOMPARE(r.value("remainingSec").toInt(), 29 * 60 + 30);
        QCOMPARE(r.value("leftText").toString(), QStringLiteral("29"));
        QCOMPARE(r.value("rightText").toString(), QStringLiteral("30"));
        QCOMPARE(r.value("upcoming").toList().size(), 1);
    }

    void waitsInGapAndFinishes() {
        const QVariantList list = stages::collect({block("a", 600, 640), block("b", 660, 700)}, {});
        const QVariantMap gap = stages::evaluate(list, 650 * 60);
        QCOMPARE(stateOf(gap), QStringLiteral("waiting"));
        QCOMPARE(titleOf(gap), QStringLiteral("b"));
        QCOMPARE(gap.value("progress").toDouble(), 0.5);
        QCOMPARE(stateOf(stages::evaluate(list, 700 * 60)), QStringLiteral("finished"));
        QCOMPARE(stateOf(stages::evaluate({}, 100)), QStringLiteral("empty"));
    }

    void skipsDoneAllDayAndPrefersInnerStage() {
        QVariantMap allDay = block("day", 0, 1440);
        allDay.insert("allDay", true);
        const QVariantList list = stages::collect({block("outer", 600, 800), block("inner", 620, 640), block("done", 630, 660, true)}, {allDay});
        QCOMPARE(list.size(), 3);
        QCOMPARE(titleOf(stages::evaluate(list, 635 * 60)), QStringLiteral("inner"));
        QCOMPARE(titleOf(stages::evaluate(list, 650 * 60)), QStringLiteral("outer"));
    }

    void showsHoursForLongStages() {
        const QVariantMap r = stages::evaluate(stages::collect({block("a", 600, 800)}, {}), 600 * 60);
        QCOMPARE(r.value("leftText").toString(), QStringLiteral("03"));
        QCOMPARE(r.value("rightText").toString(), QStringLiteral("20"));
    }

    void announcesOnlyRealSwitches() {
        const QVariantList list = stages::collect({block("a", 600, 640), block("b", 640, 650), block("c", 660, 700)}, {});
        const auto at = [&list](int sec) { return stages::evaluate(list, sec); };
        QCOMPARE(stages::switchMessage(at(640 * 60 - 1), at(640 * 60), 1), QStringLiteral("Пора: b"));
        QCOMPARE(stages::switchMessage(at(650 * 60 - 1), at(650 * 60), 1), QStringLiteral("Этап закончен: b"));
        QCOMPARE(stages::switchMessage(at(660 * 60 - 1), at(660 * 60), 1), QStringLiteral("Пора: c"));
        QCOMPARE(stages::switchMessage(at(610 * 60), at(610 * 60 + 1), 1), QString());
        QCOMPARE(stages::switchMessage(at(600 * 60 + 5), at(665 * 60), 3600), QString());
    }
};

QTEST_GUILESS_MAIN(TestStages)
#include "test_stages.moc"
