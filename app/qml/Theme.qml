import QtQuick

QtObject {
    id: root

    property var sourceTheme: ({})

    readonly property color bg: _color("bg", "#000000")
    readonly property color cardTop: _color("cardTop", "#171717")
    readonly property color cardBottom: _color("cardBottom", "#131313")
    readonly property color cardBorder: _color("cardBorder", "#222226")
    readonly property color text: _color("text", "#EAEAE8")
    readonly property color muted: _color("muted", "#C6C5D0")
    readonly property color accent: _color("accent", "#B8C4FF")
    readonly property color danger: _color("danger", "#FFB4AB")

    readonly property bool isDark: (0.299 * bg.r + 0.587 * bg.g + 0.114 * bg.b) < 0.5
    readonly property color seam: isDark ? "#000000" : Qt.rgba(0, 0, 0, 0.16)

    readonly property color primary: _color("primary", accent)
    readonly property color textOnPrimary: _color("onPrimary", isDark ? "#0A0A0D" : "#FFFFFF")
    readonly property color primaryContainer: _color("primaryContainer", mix(bg, accent, 0.3))
    readonly property color textOnPrimaryContainer: _color("onPrimaryContainer", text)
    readonly property color secondaryContainer: _color("secondaryContainer", mix(bg, accent, 0.22))
    readonly property color textOnSecondaryContainer: _color("onSecondaryContainer", text)
    readonly property color tertiary: _color("tertiary", accent)
    readonly property color tertiaryContainer: _color("tertiaryContainer", secondaryContainer)
    readonly property color textOnTertiaryContainer: _color("onTertiaryContainer", textOnSecondaryContainer)
    readonly property color error: _color("error", danger)
    readonly property color errorContainer: _color("errorContainer", mix(bg, danger, 0.3))
    readonly property color textOnErrorContainer: _color("onErrorContainer", text)
    readonly property color surface: bg
    readonly property color textOnSurface: _color("onSurface", text)
    readonly property color textOnSurfaceVariant: _color("onSurfaceVariant", muted)
    readonly property color outline: _color("outline", muted)
    readonly property color outlineVariant: _color("outlineVariant", cardBorder)
    readonly property color containerLow: _color("surfaceContainerLow", cardBottom)
    readonly property color container: _color("surfaceContainer", cardTop)
    readonly property color containerHigh: _color("surfaceContainerHigh", mix(cardTop, text, 0.04))
    readonly property color containerHighest: _color("surfaceContainerHighest", mix(cardTop, text, 0.09))
    readonly property color inverseSurface: _color("inverseSurface", text)
    readonly property color inverseOnSurface: _color("inverseOnSurface", bg)
    readonly property color inversePrimary: _color("inversePrimary", accent)
    readonly property color scrim: Qt.rgba(0, 0, 0, isDark ? 0.62 : 0.36)
    readonly property color track: secondaryContainer
    readonly property color textOnTone: isDark ? "#14151A" : "#FFFFFF"

    readonly property color success: isDark ? "#8FD6A0" : "#2C6B3B"
    readonly property color warning: isDark ? "#F0BF6B" : "#80560A"
    readonly property color phaseWork: primary
    readonly property color phaseShortBreak: isDark ? "#85D6C1" : "#1B6B5A"
    readonly property color phaseLongBreak: isDark ? "#D3BBF2" : "#6A4C93"

    readonly property string fontFamily: "ZenFlip Sans"
    readonly property string digitFontFamily: "Barlow Condensed"

    readonly property var typeScale: ({
        displaySmall: [36, 44, 0, Font.Normal],
        headlineMedium: [28, 36, 0, Font.Normal],
        headlineSmall: [24, 30, 0, Font.Medium],
        titleLarge: [22, 28, 0, Font.Medium],
        titleMedium: [16, 24, 0.1, Font.Medium],
        titleSmall: [14, 20, 0.1, Font.Medium],
        bodyLarge: [16, 24, 0.15, Font.Normal],
        bodyMedium: [14, 20, 0.15, Font.Normal],
        bodySmall: [12, 16, 0.2, Font.Normal],
        labelLarge: [14, 20, 0.1, Font.Medium],
        labelMedium: [12, 16, 0.2, Font.Medium]
    })

    readonly property int cornerXs: 4
    readonly property int cornerS: 8
    readonly property int cornerM: 12
    readonly property int cornerL: 16
    readonly property int cornerLi: 20
    readonly property int cornerXl: 28

    readonly property var spatialFast: [0.42, 1.67, 0.21, 0.90, 1, 1]
    readonly property var spatial: [0.38, 1.21, 0.22, 1.00, 1, 1]
    readonly property var emphasized: [0.05, 0.7, 0.1, 1.0, 1, 1]
    readonly property var emphasizedExit: [0.3, 0.0, 0.8, 0.15, 1, 1]
    readonly property var effects: [0.34, 0.80, 0.34, 1.00, 1, 1]

    function _color(key, fallback) {
        if (sourceTheme && sourceTheme[key] !== undefined && sourceTheme[key] !== "")
            return sourceTheme[key]
        return fallback
    }

    function alpha(c, a) {
        return Qt.rgba(c.r, c.g, c.b, a)
    }

    function mix(a, b, t) {
        return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, 1)
    }

    function tonal(tone) {
        return mix(container, tone, isDark ? 0.24 : 0.2)
    }

    function categoryName(cat) {
        switch (cat) {
        case "deep": return "Фокус"
        case "study": return "Учёба"
        case "meeting": return "Встреча"
        case "sport": return "Спорт"
        case "health": return "Здоровье"
        case "routine": return "Рутина"
        case "rest": return "Отдых"
        default: return "Другое"
        }
    }

    function categoryColor(cat) {
        switch (cat) {
        case "deep": return isDark ? "#A9B8FF" : "#3C5A99"
        case "study": return isDark ? "#85D6C1" : "#1B6B5A"
        case "meeting": return isDark ? "#F0BF6B" : "#80560A"
        case "sport": return isDark ? "#FFB4A5" : "#9C4331"
        case "health": return isDark ? "#A6D58B" : "#3F6A24"
        case "routine": return isDark ? "#8ACFF0" : "#1D6583"
        case "rest": return isDark ? "#D3BBF2" : "#6A4C93"
        default: return isDark ? "#C6C5D0" : "#5C5D67"
        }
    }

    function phaseColor(phase) {
        if (phase === "short_break")
            return phaseShortBreak
        if (phase === "long_break")
            return phaseLongBreak
        return phaseWork
    }
}
