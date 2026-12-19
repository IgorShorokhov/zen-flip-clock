#include "StopwatchEngine.h"

#include <QVariantMap>
#include <algorithm>

namespace zenflip {

namespace {

QString twoDigits(qint64 value) {
    return QStringLiteral("%1").arg(std::max<qint64>(0, value), 2, 10, QLatin1Char('0'));
}

}

StopwatchEngine::StopwatchEngine(QObject* parent)
    : QObject(parent) {
    m_timer.setInterval(33);
    m_timer.setTimerType(Qt::PreciseTimer);
    connect(&m_timer, &QTimer::timeout, this, &StopwatchEngine::tick);
}

bool StopwatchEngine::running() const { return m_running; }
qint64 StopwatchEngine::elapsedMs() const { return m_displayMs; }
QVariantList StopwatchEngine::laps() const { return m_laps; }

QString StopwatchEngine::minuteText() const {
    return twoDigits((m_displayMs / 60000) % 100);
}

QString StopwatchEngine::secondText() const {
    return twoDigits((m_displayMs / 1000) % 60);
}

QString StopwatchEngine::centiText() const {
    return twoDigits((m_displayMs % 1000) / 10);
}

QString StopwatchEngine::formatMs(qint64 ms) {
    const qint64 clamped = std::max<qint64>(0, ms);
    const qint64 mins = clamped / 60000;
    const qint64 secs = (clamped / 1000) % 60;
    const qint64 centi = (clamped % 1000) / 10;
    return QStringLiteral("%1:%2.%3")
        .arg(twoDigits(mins))
        .arg(twoDigits(secs))
        .arg(twoDigits(centi));
}

void StopwatchEngine::toggle() {
    if (m_running) {
        m_accumulatedMs += m_elapsed.elapsed();
        m_displayMs = m_accumulatedMs;
        m_running = false;
        m_timer.stop();
    } else {
        m_elapsed.restart();
        m_running = true;
        m_timer.start();
    }
    emit stateChanged();
}

void StopwatchEngine::reset() {
    m_running = false;
    m_timer.stop();
    m_accumulatedMs = 0;
    m_lastLapTotalMs = 0;
    m_displayMs = 0;
    m_laps.clear();
    emit stateChanged();
}

void StopwatchEngine::lap() {
    const qint64 total = currentTotalMs();
    if (total <= 0 && m_laps.isEmpty()) {
        return;
    }
    const qint64 lapMs = std::max<qint64>(0, total - m_lastLapTotalMs);
    m_lastLapTotalMs = total;
    m_displayMs = total;

    QVariantMap entry;
    entry.insert(QStringLiteral("index"), m_laps.size() + 1);
    entry.insert(QStringLiteral("lapMs"), lapMs);
    entry.insert(QStringLiteral("totalMs"), total);
    entry.insert(QStringLiteral("lapText"), formatMs(lapMs));
    entry.insert(QStringLiteral("totalText"), formatMs(total));
    m_laps.append(entry);
    emit stateChanged();
}

void StopwatchEngine::addElapsedMsForTest(qint64 ms) {
    if (ms <= 0) {
        return;
    }
    m_accumulatedMs += ms;
    m_displayMs = currentTotalMs();
    emit stateChanged();
}

void StopwatchEngine::tick() {
    if (!m_running) {
        return;
    }
    const qint64 total = currentTotalMs();
    if (total == m_displayMs) {
        return;
    }
    m_displayMs = total;
    emit stateChanged();
}

qint64 StopwatchEngine::currentTotalMs() const {
    return m_accumulatedMs + (m_running ? m_elapsed.elapsed() : 0);
}

}
