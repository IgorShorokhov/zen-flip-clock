#pragma once

#include <QByteArray>
#include <QObject>
#include <QString>
#include <QVariantList>
#include <QVariantMap>

namespace zenflip {

class ThemeManager : public QObject {
    Q_OBJECT
public:
    explicit ThemeManager(QObject* parent = nullptr);

    QString themeId() const;
    bool setTheme(const QString& id);
    void setSystemPalette(const QVariantMap& roles);

    QVariantList availableThemes() const;
    QVariantMap currentTheme() const;

    bool loadFromXmlFile(const QString& path);
    bool loadFromXmlData(const QByteArray& xmlBytes);

signals:
    void themeChanged();

private:
    void loadFallbackThemes();
    QVariantMap findTheme(const QString& id) const;

    QVariantList m_themes;
    QString m_themeId = QStringLiteral("amoled");
};

}
