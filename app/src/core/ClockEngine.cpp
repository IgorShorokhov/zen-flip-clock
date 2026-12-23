#include "ClockEngine.h"

#include "Platform.h"

#include <QDir>
#include <QFile>
#include <array>

namespace zenflip {

namespace {

constexpr std::array<const char*, 7> kShortWeekdays = {
    "Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс"
};

constexpr std::array<const char*, 12> kShortMonths = {
    "янв", "фев", "мар", "апр", "май", "июн",
    "июл", "авг", "сен", "окт", "ноя", "дек"
};

constexpr std::array<std::pair<qreal, qreal>, 16> kOledOffsets = {{
    {0.0, 0.0}, {1.0, 1.0}, {2.0, 0.0}, {3.0, -1.0},
    {4.0, -2.0}, {2.0, -3.0}, {0.0, -4.0}, {-2.0, -3.0},
    {-4.0, -1.0}, {-3.0, 1.0}, {-2.0, 3.0}, {0.0, 4.0},
    {2.0, 3.0}, {3.0, 2.0}, {-1.0, -2.0}, {-3.0, -2.0}
}};

QString twoDigits(int value) {
    return QStringLiteral("%1").arg(value, 2, 10, QLatin1Char('0'));
}

}

ClockEngine::ClockEngine(QObject* parent)
    : QObject(parent) {
    m_timer.setInterval(250);
    m_timer.setTimerType(Qt::PreciseTimer);
    connect(&m_timer, &QTimer::timeout, this, &ClockEngine::tick);

    m_batteryTimer.setInterval(30000);
    connect(&m_batteryTimer, &QTimer::timeout, this, &ClockEngine::updateBattery);

    applyDateTime(QDateTime::currentDateTime());
    updateBattery();
}

QString ClockEngine::hourText() const { return m_hourText; }
QString ClockEngine::minuteText() const { return m_minuteText; }
QString ClockEngine::secondText() const { return m_secondText; }
QString ClockEngine::ampmText() const { return m_ampmText; }
QString ClockEngine::dateText() const { return m_dateText; }
int ClockEngine::batteryPercent() const { return m_batteryPercent; }
bool ClockEngine::batteryCharging() const { return m_batteryCharging; }
qreal ClockEngine::oledOffsetX() const { return m_oledOffsetX; }
qreal ClockEngine::oledOffsetY() const { return m_oledOffsetY; }
bool ClockEngine::is24Hour() const { return m_is24Hour; }
bool ClockEngine::oledShiftEnabled() const { return m_oledShiftEnabled; }

void ClockEngine::setIs24Hour(bool value) {
    if (m_is24Hour == value) {
        return;
    }
    m_is24Hour = value;
    if (m_current.isValid()) {
        updateFormattedFields(m_current);
        emit timeChanged();
    }
}

void ClockEngine::setOledShiftEnabled(bool value) {
    if (m_oledShiftEnabled == value) {
        return;
    }
    m_oledShiftEnabled = value;
    if (!m_oledShiftEnabled && (m_oledOffsetX != 0.0 || m_oledOffsetY != 0.0)) {
        m_oledOffsetX = 0.0;
        m_oledOffsetY = 0.0;
        emit oledOffsetChanged();
    } else if (m_oledShiftEnabled) {
        advanceOledShift();
    }
}

void ClockEngine::start() {
    refreshNow();
    if (!m_timer.isActive()) {
        m_timer.start();
    }
    if (!m_batteryTimer.isActive()) {
        m_batteryTimer.start();
    }
}

void ClockEngine::stop() {
    m_timer.stop();
    m_batteryTimer.stop();
}

void ClockEngine::refreshNow() {
    applyDateTime(QDateTime::currentDateTime());
    updateBattery();
}

void ClockEngine::tick() {
    applyDateTime(QDateTime::currentDateTime());
}

void ClockEngine::applyDateTime(const QDateTime& dt) {
    const QTime t = dt.time();
    const bool firstRun = (m_lastHour < 0);
    const bool hourRolled = (!firstRun && t.hour() != m_lastHour);
    const bool minuteRolled = (!firstRun && t.minute() != m_lastMinute);
    const bool displayChanged = (firstRun || hourRolled || minuteRolled || t.second() != m_lastSecond || dt.date() != m_current.date());

    m_current = dt;
    m_lastHour = t.hour();
    m_lastMinute = t.minute();
    m_lastSecond = t.second();

    if (displayChanged) {
        updateFormattedFields(dt);
        emit timeChanged();
    }
    if (minuteRolled) {
        if (m_oledShiftEnabled) {
            advanceOledShift();
        }
        emit minuteChanged();
    }
    if (hourRolled && t.minute() == 0) {
        emit hourChanged();
    }
}

void ClockEngine::advanceOledShift() {
    if (!m_oledShiftEnabled) {
        return;
    }
    m_oledStep = (m_oledStep + 1) % static_cast<int>(kOledOffsets.size());
    const auto [ox, oy] = kOledOffsets[m_oledStep];
    if (ox != m_oledOffsetX || oy != m_oledOffsetY) {
        m_oledOffsetX = ox;
        m_oledOffsetY = oy;
        emit oledOffsetChanged();
    }
}

void ClockEngine::updateFormattedFields(const QDateTime& dt) {
    const int rawHour = dt.time().hour();
    if (m_is24Hour) {
        m_hourText = twoDigits(rawHour);
        m_ampmText.clear();
    } else {
        int h12 = rawHour % 12;
        if (h12 == 0) {
            h12 = 12;
        }
        m_hourText = twoDigits(h12);
        m_ampmText = (rawHour < 12) ? QStringLiteral("AM") : QStringLiteral("PM");
    }
    m_minuteText = twoDigits(dt.time().minute());
    m_secondText = twoDigits(dt.time().second());
    m_dateText = formatRussianShortDate(dt.date());
}

QString ClockEngine::formatRussianShortDate(const QDate& date) {
    if (!date.isValid()) {
        return {};
    }
    const int dow = date.dayOfWeek();
    const int mon = date.month();
    if (dow < 1 || dow > 7 || mon < 1 || mon > 12) {
        return date.toString(Qt::ISODate);
    }
    return QStringLiteral("%1, %2 %3")
        .arg(QString::fromUtf8(kShortWeekdays[dow - 1]))
        .arg(date.day())
        .arg(QString::fromUtf8(kShortMonths[mon - 1]));
}

void ClockEngine::updateBattery() {
    int percent = -1;
    bool charging = false;

#if defined(Q_OS_ANDROID)
    const platform::Battery state = platform::battery();
    percent = state.percent;
    charging = state.charging;
#elif defined(Q_OS_LINUX)
    QDir psDir(QStringLiteral("/sys/class/power_supply"));
    if (psDir.exists()) {
        const QStringList entries = psDir.entryList(QStringList{QStringLiteral("BAT*")}, QDir::Dirs | QDir::NoDotAndDotDot);
        for (const QString& entry : entries) {
            QFile capFile(psDir.filePath(entry + QStringLiteral("/capacity")));
            if (!capFile.open(QIODevice::ReadOnly | QIODevice::Text)) {
                continue;
            }
            bool ok = false;
            const int value = QString::fromUtf8(capFile.readAll()).trimmed().toInt(&ok);
            if (!ok) {
                continue;
            }
            percent = qBound(0, value, 100);
            QFile statusFile(psDir.filePath(entry + QStringLiteral("/status")));
            if (statusFile.open(QIODevice::ReadOnly | QIODevice::Text)) {
                const QString status = QString::fromUtf8(statusFile.readAll()).trimmed().toLower();
                charging = (status == QStringLiteral("charging") || status == QStringLiteral("full"));
            }
            break;
        }
    }
#endif

    if (percent != m_batteryPercent || charging != m_batteryCharging) {
        m_batteryPercent = percent;
        m_batteryCharging = charging;
        emit batteryChanged();
    }
}

}
