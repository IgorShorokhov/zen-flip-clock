#include "StageTimeline.h"

#include <algorithm>

namespace zenflip::stages {

namespace {

constexpr int maxSilentGapSec = 90;

int startOf(const QVariantMap& stage) { return stage.value(QStringLiteral("startMin")).toInt(); }
int endOf(const QVariantMap& stage) { return stage.value(QStringLiteral("endMin")).toInt(); }

QString clockText(int minutes) {
    return QStringLiteral("%1:%2")
        .arg(minutes / 60, 2, 10, QLatin1Char('0'))
        .arg(minutes % 60, 2, 10, QLatin1Char('0'));
}

QString twoDigits(int value) {
    return QStringLiteral("%1").arg(value, 2, 10, QLatin1Char('0'));
}

QVariantMap describe(QVariantMap stage) {
    stage.insert(QStringLiteral("startText"), clockText(startOf(stage)));
    stage.insert(QStringLiteral("endText"), clockText(endOf(stage)));
    stage.insert(QStringLiteral("durationMin"), endOf(stage) - startOf(stage));
    return stage;
}

}

QVariantList collect(const QVariantList& blocks, const QVariantList& events) {
    QVariantList out;
    const auto add = [&out](const QVariantMap& source, const QString& category, const QString& color) {
        if (source.value(QStringLiteral("allDay")).toBool() || endOf(source) <= startOf(source)) {
            return;
        }
        QVariantMap stage;
        stage.insert(QStringLiteral("id"), source.value(QStringLiteral("id")).toString());
        stage.insert(QStringLiteral("title"), source.value(QStringLiteral("title")).toString());
        stage.insert(QStringLiteral("startMin"), startOf(source));
        stage.insert(QStringLiteral("endMin"), endOf(source));
        stage.insert(QStringLiteral("category"), category);
        stage.insert(QStringLiteral("color"), color);
        stage.insert(QStringLiteral("done"), source.value(QStringLiteral("done")).toBool());
        out.append(stage);
    };
    for (const QVariant& item : blocks) {
        const QVariantMap block = item.toMap();
        add(block, block.value(QStringLiteral("category")).toString(), QString());
    }
    for (const QVariant& item : events) {
        const QVariantMap event = item.toMap();
        add(event, QString(), event.value(QStringLiteral("color")).toString());
    }
    std::stable_sort(out.begin(), out.end(), [](const QVariant& a, const QVariant& b) {
        const QVariantMap left = a.toMap();
        const QVariantMap right = b.toMap();
        if (startOf(left) != startOf(right)) {
            return startOf(left) < startOf(right);
        }
        return endOf(left) < endOf(right);
    });
    return out;
}

QVariantMap evaluate(const QVariantList& stages, int nowSec) {
    QVariantMap current;
    QVariantList upcoming;
    int previousEnd = -1;

    for (const QVariant& item : stages) {
        const QVariantMap stage = item.toMap();
        const int start = startOf(stage) * 60;
        const int end = endOf(stage) * 60;
        if (end <= nowSec) {
            previousEnd = std::max(previousEnd, end);
        }
        if (stage.value(QStringLiteral("done")).toBool()) {
            continue;
        }
        if (start > nowSec) {
            upcoming.append(describe(stage));
        } else if (nowSec < end) {
            const bool better = current.isEmpty() || startOf(stage) > startOf(current)
                || (startOf(stage) == startOf(current) && endOf(stage) < endOf(current));
            if (better) {
                current = describe(stage);
            }
        }
    }

    QString state = QStringLiteral("running");
    int remaining = 0;
    int total = 0;
    if (!current.isEmpty()) {
        remaining = endOf(current) * 60 - nowSec;
        total = (endOf(current) - startOf(current)) * 60;
    } else if (!upcoming.isEmpty()) {
        state = QStringLiteral("waiting");
        current = upcoming.takeFirst().toMap();
        remaining = startOf(current) * 60 - nowSec;
        total = previousEnd >= 0 ? startOf(current) * 60 - previousEnd : 0;
    } else {
        state = stages.isEmpty() ? QStringLiteral("empty") : QStringLiteral("finished");
    }

    const bool hours = remaining >= 3600;
    QVariantMap out;
    out.insert(QStringLiteral("state"), state);
    out.insert(QStringLiteral("current"), current);
    out.insert(QStringLiteral("upcoming"), upcoming);
    out.insert(QStringLiteral("remainingSec"), remaining);
    out.insert(QStringLiteral("progress"), total > 0 ? std::clamp(1.0 - double(remaining) / total, 0.0, 1.0) : 0.0);
    out.insert(QStringLiteral("leftText"), twoDigits(hours ? remaining / 3600 : remaining / 60));
    out.insert(QStringLiteral("rightText"), twoDigits(hours ? (remaining % 3600) / 60 : remaining % 60));
    out.insert(QStringLiteral("unitText"), hours ? QStringLiteral("часы : минуты") : QStringLiteral("минуты : секунды"));
    return out;
}

QString switchMessage(const QVariantMap& before, const QVariantMap& after, int elapsedSec) {
    if (elapsedSec < 0 || elapsedSec > maxSilentGapSec) {
        return {};
    }
    const QString oldState = before.value(QStringLiteral("state")).toString();
    const QString newState = after.value(QStringLiteral("state")).toString();
    const QVariantMap oldStage = before.value(QStringLiteral("current")).toMap();
    const QVariantMap newStage = after.value(QStringLiteral("current")).toMap();
    const bool sameStage = oldStage.value(QStringLiteral("id")) == newStage.value(QStringLiteral("id"))
        && startOf(oldStage) == startOf(newStage);
    const bool ranOut = before.value(QStringLiteral("remainingSec")).toInt() <= elapsedSec + 1;

    if (!ranOut || (oldState != QLatin1String("running") && oldState != QLatin1String("waiting"))) {
        return {};
    }
    if (newState == QLatin1String("running") && (!sameStage || oldState == QLatin1String("waiting"))) {
        return QStringLiteral("Пора: %1").arg(newStage.value(QStringLiteral("title")).toString());
    }
    if (oldState == QLatin1String("running") && newState != QLatin1String("running")) {
        return QStringLiteral("Этап закончен: %1").arg(oldStage.value(QStringLiteral("title")).toString());
    }
    return {};
}

}
