#pragma once

#include <QElapsedTimer>
#include <QObject>
#include <QString>
#include <QTimer>

namespace zenflip {

class PomodoroEngine : public QObject {
    Q_OBJECT
public:
    explicit PomodoroEngine(QObject* parent = nullptr);

    bool running() const;
    QString phase() const;
    int round() const;
    int roundsTotal() const;
    int remainingSec() const;
    int totalSec() const;
    QString minuteText() const;
    QString secondText() const;
    qreal progress() const;

    int workMin() const;
    int shortBreakMin() const;
    int longBreakMin() const;

    void setDurations(int workMin, int shortBreakMin, int longBreakMin, int roundsTotal);
    void toggle();
    void reset();
    void skipPhase();
    void advanceSeconds(int seconds);

signals:
    void stateChanged();
    void phaseFinished(const QString& finishedPhase);

private:
    void tick();
    void transitionToNextPhase(bool emitFinished);
    int durationForPhase(const QString& phaseName) const;

    QTimer m_timer;
    QElapsedTimer m_elapsed;
    int m_startRemainingSec = 25 * 60;

    bool m_running = false;
    QString m_phase = QStringLiteral("work");
    int m_round = 1;

    int m_workMin = 25;
    int m_shortBreakMin = 5;
    int m_longBreakMin = 15;
    int m_roundsTotal = 4;

    int m_remainingSec = 25 * 60;
    int m_totalSec = 25 * 60;
};

}
