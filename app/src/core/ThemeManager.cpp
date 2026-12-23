#include "ThemeManager.h"

#include <QFile>
#include <QXmlStreamReader>

namespace zenflip {

namespace {

QVariantMap makeTheme(
    const QString& id,
    const QString& name,
    const QString& bg,
    const QString& cardTop,
    const QString& cardBottom,
    const QString& cardBorder,
    const QString& text,
    const QString& muted,
    const QString& accent,
    const QString& danger) {
    QVariantMap map;
    map.insert(QStringLiteral("id"), id);
    map.insert(QStringLiteral("name"), name);
    map.insert(QStringLiteral("bg"), bg);
    map.insert(QStringLiteral("cardTop"), cardTop);
    map.insert(QStringLiteral("cardBottom"), cardBottom);
    map.insert(QStringLiteral("cardBorder"), cardBorder);
    map.insert(QStringLiteral("text"), text);
    map.insert(QStringLiteral("muted"), muted);
    map.insert(QStringLiteral("accent"), accent);
    map.insert(QStringLiteral("danger"), danger);
    return map;
}

bool isValidTheme(const QVariantMap& map) {
    static const QStringList required = {
        QStringLiteral("id"), QStringLiteral("name"), QStringLiteral("bg"),
        QStringLiteral("cardTop"), QStringLiteral("cardBottom"), QStringLiteral("cardBorder"),
        QStringLiteral("text"), QStringLiteral("muted"), QStringLiteral("accent"),
        QStringLiteral("danger")
    };
    for (const QString& key : required) {
        if (map.value(key).toString().trimmed().isEmpty()) {
            return false;
        }
    }
    return true;
}

}

ThemeManager::ThemeManager(QObject* parent)
    : QObject(parent) {
    if (!loadFromXmlFile(QStringLiteral(":/xml/themes.xml"))) {
        loadFallbackThemes();
    }
    if (findTheme(m_themeId).isEmpty() && !m_themes.isEmpty()) {
        m_themeId = m_themes.first().toMap().value(QStringLiteral("id")).toString();
    }
}

QString ThemeManager::themeId() const { return m_themeId; }
QVariantList ThemeManager::availableThemes() const { return m_themes; }

QVariantMap ThemeManager::currentTheme() const {
    const QVariantMap found = findTheme(m_themeId);
    if (!found.isEmpty()) {
        return found;
    }
    if (!m_themes.isEmpty()) {
        return m_themes.first().toMap();
    }
    return makeTheme(
        QStringLiteral("amoled"), QStringLiteral("Чёрная"),
        QStringLiteral("#000000"), QStringLiteral("#141414"), QStringLiteral("#0B0B0B"),
        QStringLiteral("#222222"), QStringLiteral("#F5F5F5"), QStringLiteral("#7A7A7A"),
        QStringLiteral("#FFFFFF"), QStringLiteral("#FF453A"));
}

bool ThemeManager::setTheme(const QString& id) {
    const QString cleaned = id.trimmed();
    if (findTheme(cleaned).isEmpty()) {
        return false;
    }
    if (m_themeId == cleaned) {
        return true;
    }
    m_themeId = cleaned;
    emit themeChanged();
    return true;
}

void ThemeManager::setSystemPalette(const QVariantMap& roles) {
    static const QString kId = QStringLiteral("wallpaper");
    if (!roles.contains(QStringLiteral("primary")) || m_themes.isEmpty()) {
        return;
    }
    QVariantMap theme = findTheme(QStringLiteral("amoled"));
    if (theme.isEmpty()) {
        return;
    }
    for (auto it = roles.cbegin(); it != roles.cend(); ++it) {
        theme.insert(it.key(), it.value());
    }
    theme.insert(QStringLiteral("id"), kId);
    theme.insert(QStringLiteral("name"), QStringLiteral("Из обоев"));
    theme.insert(QStringLiteral("accent"), roles.value(QStringLiteral("primary")));
    theme.insert(QStringLiteral("muted"), roles.value(QStringLiteral("onSurfaceVariant")));
    const QVariantMap old = findTheme(kId);
    if (old == theme) {
        return;
    }
    if (!old.isEmpty()) {
        m_themes.removeFirst();
    }
    m_themes.prepend(theme);
    emit themeChanged();
}

bool ThemeManager::loadFromXmlFile(const QString& path) {
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly)) {
        return false;
    }
    return loadFromXmlData(file.readAll());
}

bool ThemeManager::loadFromXmlData(const QByteArray& xmlBytes) {
    QXmlStreamReader xml(xmlBytes);
    QVariantList parsed;
    QVariantMap current;
    bool inTheme = false;

    while (!xml.atEnd()) {
        const auto token = xml.readNext();
        if (token == QXmlStreamReader::StartElement) {
            const QString tag = xml.name().toString();
            if (tag == QStringLiteral("theme")) {
                inTheme = true;
                current.clear();
                const auto attrs = xml.attributes();
                for (const auto& attr : attrs) {
                    current.insert(attr.name().toString(), attr.value().toString().trimmed());
                }
            } else if (inTheme) {
                const QString value = xml.readElementText(QXmlStreamReader::SkipChildElements).trimmed();
                if (!value.isEmpty()) {
                    current.insert(tag, value);
                }
            }
        } else if (token == QXmlStreamReader::EndElement) {
            if (inTheme && xml.name() == QLatin1String("theme")) {
                if (isValidTheme(current)) {
                    parsed.append(current);
                }
                inTheme = false;
                current.clear();
            }
        }
    }

    if (xml.hasError() || parsed.isEmpty()) {
        return false;
    }
    m_themes = parsed;
    if (findTheme(m_themeId).isEmpty()) {
        m_themeId = m_themes.first().toMap().value(QStringLiteral("id")).toString();
    }
    emit themeChanged();
    return true;
}

void ThemeManager::loadFallbackThemes() {
    m_themes.clear();
    m_themes.append(makeTheme(
        QStringLiteral("amoled"), QStringLiteral("Чёрная"),
        QStringLiteral("#000000"), QStringLiteral("#141414"), QStringLiteral("#0B0B0B"),
        QStringLiteral("#222222"), QStringLiteral("#F5F5F5"), QStringLiteral("#7A7A7A"),
        QStringLiteral("#FFFFFF"), QStringLiteral("#FF453A")));
    m_themes.append(makeTheme(
        QStringLiteral("carbon"), QStringLiteral("Графит"),
        QStringLiteral("#0F1012"), QStringLiteral("#1D1F24"), QStringLiteral("#16181C"),
        QStringLiteral("#2B2F36"), QStringLiteral("#EDEDED"), QStringLiteral("#8C929C"),
        QStringLiteral("#8AB4F8"), QStringLiteral("#FF5C5C")));
    m_themes.append(makeTheme(
        QStringLiteral("amber"), QStringLiteral("Янтарь"),
        QStringLiteral("#090705"), QStringLiteral("#1A140E"), QStringLiteral("#110D09"),
        QStringLiteral("#2E2318"), QStringLiteral("#F6D2A2"), QStringLiteral("#8E7250"),
        QStringLiteral("#FFB057"), QStringLiteral("#FF6B4A")));
    m_themes.append(makeTheme(
        QStringLiteral("ink"), QStringLiteral("Светлая"),
        QStringLiteral("#F4F2EE"), QStringLiteral("#FFFFFF"), QStringLiteral("#F6F4F0"),
        QStringLiteral("#DDD7CE"), QStringLiteral("#191816"), QStringLiteral("#767067"),
        QStringLiteral("#191816"), QStringLiteral("#D13B2E")));
}

QVariantMap ThemeManager::findTheme(const QString& id) const {
    for (const QVariant& item : m_themes) {
        const QVariantMap map = item.toMap();
        if (map.value(QStringLiteral("id")).toString() == id) {
            return map;
        }
    }
    return {};
}

}
