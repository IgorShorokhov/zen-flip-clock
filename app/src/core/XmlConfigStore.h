#pragma once

#include <QObject>
#include <QString>
#include <QXmlStreamReader>
#include <QXmlStreamWriter>

namespace zenflip {

struct AppSettings {
    bool is24Hour = true;
    bool showSeconds = false;
    bool showDate = true;
    bool showBattery = true;
    bool flipSoundEnabled = true;
    bool chimeEnabled = false;
    bool oledShiftEnabled = true;
    bool keepScreenOn = true;
    qreal ambientDim = 0.0;
    QString themeId = QStringLiteral("amoled");
    QString apiBaseUrl;
    int pomodoroWorkMin = 25;
    int pomodoroShortBreakMin = 5;
    int pomodoroLongBreakMin = 15;
    int pomodoroRoundsTotal = 4;
};

class XmlConfigStore : public QObject {
    Q_OBJECT
public:
    explicit XmlConfigStore(const QString& storageDir = QString(), QObject* parent = nullptr);

    QString storageDir() const;
    QString settingsPath() const;
    QString secretKeyPath() const;

    const AppSettings& settings() const;
    AppSettings& mutableSettings();

    bool load();
    bool save() const;

    void writeSettingsElement(QXmlStreamWriter& xml) const;
    bool readSettingsElement(QXmlStreamReader& xml);

    QString apiKey() const;
    bool hasApiKey() const;
    QString apiKeyMasked() const;
    bool setApiKey(const QString& key);
    void clearApiKey();

    static QString maskApiKey(const QString& rawKey);
    static QString normalizeFilePath(const QString& pathOrUrl);

    void clampSettings();

private:
    bool loadSecretKey();
    bool saveSecretKey(const QString& key) const;
    static void restrictFilePermissions(const QString& path);

    QString m_storageDir;
    AppSettings m_settings;
    QString m_apiKey;
};

}
