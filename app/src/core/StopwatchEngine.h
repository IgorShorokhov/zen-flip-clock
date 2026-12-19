#pragma once

#include <QElapsedTimer>
#include <QObject>
#include <QString>
#include <QTimer>
#include <QVariantList>

namespace zenflip {

class StopwatchEngine : public QObject {
    Q_OBJECT
public:
    explicit StopwatchEngine(QObject* parent = nullptr);

    bool running() const;
    qint64 elapsedMs() const;
    QString minuteText() const;
    QString secondText() const;
    QString centiText() const;
    QVariantList laps() const;

    void toggle();
    void reset();
    void lap();
    void addElapsedMsForTest(qint64 ms);

    static QString formatMs(qint64 ms);

signals:
    void stateChanged();

private:
    void tick();
    qint64 currentTotalMs() const;

    QTimer m_timer;
    QElapsedTimer m_elapsed;
    qint64 m_accumulatedMs = 0;
    qint64 m_lastLapTotalMs = 0;
    qint64 m_displayMs = 0;
    bool m_running = false;
    QVariantList m_laps;
};

}
