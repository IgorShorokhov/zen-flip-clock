#include "XmlConfigStore.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QSaveFile>
#include <QStandardPaths>
#include <QUrl>

#ifdef Q_OS_UNIX
#include <sys/stat.h>
#endif

namespace zenflip {

namespace {

bool parseBool(const QString& value, bool fallback) {
    const QString lower = value.trimmed().toLower();
    if (lower == QStringLiteral("true") || lower == QStringLiteral("1") || lower == QStringLiteral("yes")) {
        return true;
    }
    if (lower == QStringLiteral("false") || lower == QStringLiteral("0") || lower == QStringLiteral("no")) {
        return false;
    }
    return fallback;
}

QString boolToString(bool value) {
    return value ? QStringLiteral("true") : QStringLiteral("false");
}

}

XmlConfigStore::XmlConfigStore(const QString& storageDir, QObject* parent)
    : QObject(parent)
    , m_storageDir(storageDir.trimmed()) {
    if (m_storageDir.isEmpty()) {
        m_storageDir = QStandardPaths::writableLocation(QStandardPaths::AppDataLocation);
    }
    if (m_storageDir.isEmpty()) {
        m_storageDir = QDir::homePath() + QStringLiteral("/.zenflip");
    }
    QDir().mkpath(m_storageDir);
#ifdef Q_OS_UNIX
    ::chmod(m_storageDir.toLocal8Bit().constData(), 0700);
#endif
}

QString XmlConfigStore::storageDir() const { return m_storageDir; }

QString XmlConfigStore::settingsPath() const {
    return QDir(m_storageDir).filePath(QStringLiteral("settings.xml"));
}

QString XmlConfigStore::secretKeyPath() const {
    return QDir(m_storageDir).filePath(QStringLiteral("api_key.secret"));
}

const AppSettings& XmlConfigStore::settings() const { return m_settings; }
AppSettings& XmlConfigStore::mutableSettings() { return m_settings; }

QString XmlConfigStore::normalizeFilePath(const QString& pathOrUrl) {
    const QString trimmed = pathOrUrl.trimmed();
    if (trimmed.startsWith(QStringLiteral("file://"), Qt::CaseInsensitive)) {
        const QUrl url(trimmed);
        if (url.isLocalFile()) {
            return url.toLocalFile();
        }
    }
    return trimmed;
}

void XmlConfigStore::clampSettings() {
    m_settings.ambientDim = qBound(0.0, m_settings.ambientDim, 0.7);
    if (m_settings.themeId.trimmed().isEmpty()) {
        m_settings.themeId = QStringLiteral("amoled");
    }
    m_settings.apiBaseUrl = m_settings.apiBaseUrl.trimmed();
    m_settings.pomodoroWorkMin = qBound(1, m_settings.pomodoroWorkMin, 180);
    m_settings.pomodoroShortBreakMin = qBound(1, m_settings.pomodoroShortBreakMin, 60);
    m_settings.pomodoroLongBreakMin = qBound(1, m_settings.pomodoroLongBreakMin, 90);
    m_settings.pomodoroRoundsTotal = qBound(1, m_settings.pomodoroRoundsTotal, 12);
}

bool XmlConfigStore::load() {
    loadSecretKey();

    QFile file(settingsPath());
    if (!file.exists()) {
        clampSettings();
        return false;
    }
    if (!file.open(QIODevice::ReadOnly)) {
        return false;
    }
    QXmlStreamReader xml(&file);
    bool loaded = false;
    while (!xml.atEnd()) {
        if (xml.readNext() == QXmlStreamReader::StartElement && xml.name() == QLatin1String("settings")) {
            loaded = readSettingsElement(xml);
            break;
        }
    }
    clampSettings();
    return loaded && !xml.hasError();
}

bool XmlConfigStore::save() const {
    QDir().mkpath(m_storageDir);
    QSaveFile file(settingsPath());
    if (!file.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        return false;
    }
    QXmlStreamWriter xml(&file);
    xml.setAutoFormatting(true);
    xml.setAutoFormattingIndent(2);
    xml.writeStartDocument();
    xml.writeStartElement(QStringLiteral("zenflip"));
    xml.writeAttribute(QStringLiteral("version"), QStringLiteral("1"));
    writeSettingsElement(xml);
    xml.writeEndElement();
    xml.writeEndDocument();
    if (!file.commit()) {
        return false;
    }
    restrictFilePermissions(settingsPath());
    return true;
}

void XmlConfigStore::writeSettingsElement(QXmlStreamWriter& xml) const {
    xml.writeStartElement(QStringLiteral("settings"));
    xml.writeTextElement(QStringLiteral("is24Hour"), boolToString(m_settings.is24Hour));
    xml.writeTextElement(QStringLiteral("showSeconds"), boolToString(m_settings.showSeconds));
    xml.writeTextElement(QStringLiteral("showDate"), boolToString(m_settings.showDate));
    xml.writeTextElement(QStringLiteral("showBattery"), boolToString(m_settings.showBattery));
    xml.writeTextElement(QStringLiteral("flipSoundEnabled"), boolToString(m_settings.flipSoundEnabled));
    xml.writeTextElement(QStringLiteral("chimeEnabled"), boolToString(m_settings.chimeEnabled));
    xml.writeTextElement(QStringLiteral("oledShiftEnabled"), boolToString(m_settings.oledShiftEnabled));
    xml.writeTextElement(QStringLiteral("keepScreenOn"), boolToString(m_settings.keepScreenOn));
    xml.writeTextElement(QStringLiteral("ambientDim"), QString::number(qBound(0.0, m_settings.ambientDim, 0.7), 'f', 2));
    xml.writeTextElement(QStringLiteral("themeId"), m_settings.themeId);
    xml.writeTextElement(QStringLiteral("apiBaseUrl"), m_settings.apiBaseUrl);
    xml.writeStartElement(QStringLiteral("pomodoro"));
    xml.writeAttribute(QStringLiteral("workMin"), QString::number(m_settings.pomodoroWorkMin));
    xml.writeAttribute(QStringLiteral("shortBreakMin"), QString::number(m_settings.pomodoroShortBreakMin));
    xml.writeAttribute(QStringLiteral("longBreakMin"), QString::number(m_settings.pomodoroLongBreakMin));
    xml.writeAttribute(QStringLiteral("roundsTotal"), QString::number(m_settings.pomodoroRoundsTotal));
    xml.writeEndElement();
    xml.writeEndElement();
}

bool XmlConfigStore::readSettingsElement(QXmlStreamReader& xml) {
    while (!xml.atEnd()) {
        const auto token = xml.readNext();
        if (token == QXmlStreamReader::EndElement && xml.name() == QLatin1String("settings")) {
            clampSettings();
            return true;
        }
        if (token != QXmlStreamReader::StartElement) {
            continue;
        }
        const QString tag = xml.name().toString();
        if (tag == QStringLiteral("pomodoro")) {
            const auto attrs = xml.attributes();
            if (attrs.hasAttribute(QStringLiteral("workMin"))) {
                m_settings.pomodoroWorkMin = attrs.value(QStringLiteral("workMin")).toInt();
            }
            if (attrs.hasAttribute(QStringLiteral("shortBreakMin"))) {
                m_settings.pomodoroShortBreakMin = attrs.value(QStringLiteral("shortBreakMin")).toInt();
            }
            if (attrs.hasAttribute(QStringLiteral("longBreakMin"))) {
                m_settings.pomodoroLongBreakMin = attrs.value(QStringLiteral("longBreakMin")).toInt();
            }
            if (attrs.hasAttribute(QStringLiteral("roundsTotal"))) {
                m_settings.pomodoroRoundsTotal = attrs.value(QStringLiteral("roundsTotal")).toInt();
            }
            xml.skipCurrentElement();
            continue;
        }
        const QString text = xml.readElementText(QXmlStreamReader::SkipChildElements).trimmed();
        if (tag == QStringLiteral("is24Hour")) {
            m_settings.is24Hour = parseBool(text, m_settings.is24Hour);
        } else if (tag == QStringLiteral("showSeconds")) {
            m_settings.showSeconds = parseBool(text, m_settings.showSeconds);
        } else if (tag == QStringLiteral("showDate")) {
            m_settings.showDate = parseBool(text, m_settings.showDate);
        } else if (tag == QStringLiteral("showBattery")) {
            m_settings.showBattery = parseBool(text, m_settings.showBattery);
        } else if (tag == QStringLiteral("flipSoundEnabled")) {
            m_settings.flipSoundEnabled = parseBool(text, m_settings.flipSoundEnabled);
        } else if (tag == QStringLiteral("chimeEnabled")) {
            m_settings.chimeEnabled = parseBool(text, m_settings.chimeEnabled);
        } else if (tag == QStringLiteral("oledShiftEnabled")) {
            m_settings.oledShiftEnabled = parseBool(text, m_settings.oledShiftEnabled);
        } else if (tag == QStringLiteral("keepScreenOn")) {
            m_settings.keepScreenOn = parseBool(text, m_settings.keepScreenOn);
        } else if (tag == QStringLiteral("ambientDim")) {
            bool ok = false;
            const double val = text.toDouble(&ok);
            if (ok) {
                m_settings.ambientDim = val;
            }
        } else if (tag == QStringLiteral("themeId")) {
            if (!text.isEmpty()) {
                m_settings.themeId = text;
            }
        } else if (tag == QStringLiteral("apiBaseUrl")) {
            m_settings.apiBaseUrl = text;
        }
    }
    clampSettings();
    return false;
}

QString XmlConfigStore::apiKey() const { return m_apiKey; }
bool XmlConfigStore::hasApiKey() const { return !m_apiKey.isEmpty(); }
QString XmlConfigStore::apiKeyMasked() const { return maskApiKey(m_apiKey); }

bool XmlConfigStore::setApiKey(const QString& key) {
    const QString cleaned = key.trimmed();
    if (cleaned.isEmpty()) {
        return false;
    }
    if (!saveSecretKey(cleaned)) {
        return false;
    }
    m_apiKey = cleaned;
    return true;
}

void XmlConfigStore::clearApiKey() {
    m_apiKey.clear();
    QFile::remove(secretKeyPath());
}

QString XmlConfigStore::maskApiKey(const QString& rawKey) {
    const QString key = rawKey.trimmed();
    if (key.isEmpty()) {
        return {};
    }
    if (key.size() <= 8) {
        return QStringLiteral("••••");
    }
    if (key.startsWith(QStringLiteral("zfc_")) && key.size() >= 10) {
        return key.left(8) + QStringLiteral("...••••");
    }
    return key.left(4) + QStringLiteral("...••••");
}

bool XmlConfigStore::loadSecretKey() {
    QFile file(secretKeyPath());
    if (!file.exists() || !file.open(QIODevice::ReadOnly | QIODevice::Text)) {
        m_apiKey.clear();
        return false;
    }
    m_apiKey = QString::fromUtf8(file.readAll()).trimmed();
    return !m_apiKey.isEmpty();
}

bool XmlConfigStore::saveSecretKey(const QString& key) const {
    QDir().mkpath(m_storageDir);
    const QString path = secretKeyPath();
    QSaveFile file(path);
    if (!file.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        return false;
    }
    const QByteArray payload = key.toUtf8();
    if (file.write(payload) != payload.size()) {
        file.cancelWriting();
        return false;
    }
    if (!file.commit()) {
        return false;
    }
    restrictFilePermissions(path);
    return true;
}

void XmlConfigStore::restrictFilePermissions(const QString& path) {
    QFile::setPermissions(path, QFileDevice::ReadOwner | QFileDevice::WriteOwner);
#ifdef Q_OS_UNIX
    ::chmod(path.toLocal8Bit().constData(), 0600);
#endif
}

}
