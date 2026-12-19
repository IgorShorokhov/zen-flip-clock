#include "PomodoroEngine.h"

#include <algorithm>

namespace zenflip {

namespace {

QString twoDigits(int value) {
    return QStringLiteral("%1").arg(std::max(0, value), 2, 10, QLatin1Char('0'));
}

}

PomodoroEngine::PomodoroEngine(QObject* parent)
    : QObject(parent) {
    m_timer.setInterval(250);
    m_timer.setTimerType(Qt::PreciseTimer);
    connect(&m_timer, &QTimer::timeout, this, &PomodoroEngine::tick);
}

bool PomodoroEngine::running() const { return m_running; }
QString PomodoroEngine::phase() const { return m_phase; }
int PomodoroEngine::round() const { return m_round; }
int PomodoroEngine::roundsTotal() const { return m_roundsTotal; }
int PomodoroEngine::remainingSec() const { return m_remainingSec; }
int PomodoroEngine::totalSec() const { return m_totalSec; }
int PomodoroEngine::workMin() const { return m_workMin; }
int PomodoroEngine::shortBreakMin() const { return m_shortBreakMin; }
int PomodoroEngine::longBreakMin() const { return m_longBreakMin; }

QString PomodoroEngine::minuteText() const {
    return twoDigits(m_remainingSec / 60);
}

QString PomodoroEngine::secondText() const {
    return twoDigits(m_remainingSec % 60);
}

qreal PomodoroEngine::progress() const {
    if (m_totalSec <= 0) {
        return 0.0;
    }
    return qBound(0.0, static_cast<qreal>(m_totalSec - m_remainingSec) / static_cast<qreal>(m_totalSec), 1.0);
}

void PomodoroEngine::setDurations(int workMin, int shortBreakMin, int longBreakMin, int roundsTotal) {
    m_workMin = qBound(1, workMin, 180);
    m_shortBreakMin = qBound(1, shortBreakMin, 60);
    m_longBreakMin = qBound(1, longBreakMin, 90);
    m_roundsTotal = qBound(1, roundsTotal, 12);

    if (m_round > m_roundsTotal) {
        m_round = m_roundsTotal;
    }

    if (!m_running) {
        m_totalSec = durationForPhase(m_phase);
        m_remainingSec = m_totalSec;
        m_startRemainingSec = m_remainingSec;
    }
    emit stateChanged();
}

void PomodoroEngine::toggle() {
    if (m_running) {
        tick();
        m_running = false;
        m_timer.stop();
    } else {
        if (m_remainingSec <= 0) {
            m_totalSec = durationForPhase(m_phase);
            m_remainingSec = m_totalSec;
        }
        m_startRemainingSec = m_remainingSec;
        m_elapsed.restart();
        m_running = true;
        m_timer.start();
    }
    emit stateChanged();
}

void PomodoroEngine::reset() {
    m_running = false;
    m_timer.stop();
    m_phase = QStringLiteral("work");
    m_round = 1;
    m_totalSec = durationForPhase(m_phase);
    m_remainingSec = m_totalSec;
    m_startRemainingSec = m_remainingSec;
    emit stateChanged();
}

void PomodoroEngine::skipPhase() {
    m_running = false;
    m_timer.stop();
    transitionToNextPhase(false);
    emit stateChanged();
}

void PomodoroEngine::advanceSeconds(int seconds) {
    if (seconds <= 0) {
        return;
    }
    const int nextRemaining = m_remainingSec - seconds;
    if (nextRemaining <= 0) {
        m_running = false;
        m_timer.stop();
        transitionToNextPhase(true);
    } else {
        m_remainingSec = nextRemaining;
        m_startRemainingSec = m_remainingSec;
        m_elapsed.restart();
    }
    emit stateChanged();
}

void PomodoroEngine::tick() {
    if (!m_running) {
        return;
    }
    const int elapsedSec = static_cast<int>(m_elapsed.elapsed() / 1000);
    const int nextRemaining = std::max(0, m_startRemainingSec - elapsedSec);
    if (nextRemaining == m_remainingSec) {
        return;
    }
    if (nextRemaining <= 0) {
        m_running = false;
        m_timer.stop();
        transitionToNextPhase(true);
    } else {
        m_remainingSec = nextRemaining;
    }
    emit stateChanged();
}

void PomodoroEngine::transitionToNextPhase(bool emitFinished) {
    const QString finished = m_phase;
    if (m_phase == QStringLiteral("work")) {
        if (m_round >= m_roundsTotal) {
            m_phase = QStringLiteral("long_break");
        } else {
            m_phase = QStringLiteral("short_break");
        }
    } else if (m_phase == QStringLiteral("short_break")) {
        m_round = std::min(m_roundsTotal, m_round + 1);
        m_phase = QStringLiteral("work");
    } else {
        m_round = 1;
        m_phase = QStringLiteral("work");
    }
    m_totalSec = durationForPhase(m_phase);
    m_remainingSec = m_totalSec;
    m_startRemainingSec = m_remainingSec;
    if (emitFinished) {
        emit phaseFinished(finished);
    }
}

int PomodoroEngine::durationForPhase(const QString& phaseName) const {
    if (phaseName == QStringLiteral("short_break")) {
        return m_shortBreakMin * 60;
    }
    if (phaseName == QStringLiteral("long_break")) {
        return m_longBreakMin * 60;
    }
    return m_workMin * 60;
}

}
