#pragma once

#include <QDateTime>
#include <QObject>
#include <QString>
#include <QTimer>

namespace zenflip {

class ClockEngine : public QObject {
    Q_OBJECT
public:
    explicit ClockEngine(QObject* parent = nullptr);

    QString hourText() const;
    QString minuteText() const;
    QString secondText() const;
    QString ampmText() const;
    QString dateText() const;

    int batteryPercent() const;
    bool batteryCharging() const;

    qreal oledOffsetX() const;
    qreal oledOffsetY() const;

    bool is24Hour() const;
    void setIs24Hour(bool value);

    bool oledShiftEnabled() const;
    void setOledShiftEnabled(bool value);

    void start();
    void stop();
    void refreshNow();
    void applyDateTime(const QDateTime& dt);
    void advanceOledShift();

    static QString formatRussianShortDate(const QDate& date);

signals:
    void timeChanged();
    void minuteChanged();
    void hourChanged();
    void batteryChanged();
    void oledOffsetChanged();

private:
    void tick();
    void updateBattery();
    void updateFormattedFields(const QDateTime& dt);

    QTimer m_timer;
    QTimer m_batteryTimer;
    QDateTime m_current;
    int m_lastHour = -1;
    int m_lastMinute = -1;
    int m_lastSecond = -1;
    int m_oledStep = 0;

    bool m_is24Hour = true;
    bool m_oledShiftEnabled = true;

    QString m_hourText;
    QString m_minuteText;
    QString m_secondText;
    QString m_ampmText;
    QString m_dateText;

    int m_batteryPercent = -1;
    bool m_batteryCharging = false;

    qreal m_oledOffsetX = 0.0;
    qreal m_oledOffsetY = 0.0;
};

}
