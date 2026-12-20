import QtQuick

QtObject {
    id: root

    property var sourceTheme: ({})

    readonly property color bg: _color("bg", "#000000")
    readonly property color cardTop: _color("cardTop", "#141418")
    readonly property color cardBottom: _color("cardBottom", "#0B0B0E")
    readonly property color cardBorder: _color("cardBorder", "#23232A")
    readonly property color text: _color("text", "#F2F2F0")
    readonly property color muted: _color("muted", "#787882")
    readonly property color accent: _color("accent", "#8EA4FF")
    readonly property color danger: _color("danger", "#D46A6A")

    readonly property bool isDark: (0.299 * bg.r + 0.587 * bg.g + 0.114 * bg.b) < 0.5

    readonly property color seam: isDark ? "#000000" : Qt.rgba(0, 0, 0, 0.16)
    readonly property color surface: isDark ? Qt.lighter(bg, 1.35) : Qt.darker(bg, 1.04)
    readonly property color surfaceElevated: isDark ? cardTop : "#FFFFFF"
    readonly property color surfacePressed: isDark ? Qt.lighter(cardTop, 1.25) : Qt.darker(bg, 1.08)
    readonly property color hairline: cardBorder
    readonly property color pillBg: isDark ? Qt.rgba(cardTop.r, cardTop.g, cardTop.b, 0.88) : Qt.rgba(1, 1, 1, 0.90)
    readonly property color pillBorder: isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.09)
    readonly property color backdrop: isDark ? Qt.rgba(0, 0, 0, 0.68) : Qt.rgba(0, 0, 0, 0.32)
    readonly property color subtleHighlight: isDark ? Qt.rgba(1, 1, 1, 0.05) : Qt.rgba(1, 1, 1, 0.72)

    readonly property color onAccent: isDark ? "#0A0A0D" : "#FFFFFF"
    readonly property color track: alpha(text, isDark ? 0.14 : 0.12)

    readonly property color phaseWork: accent
    readonly property color phaseShortBreak: isDark ? "#7EC8B5" : "#2D826E"
    readonly property color phaseLongBreak: isDark ? "#B392D4" : "#6D4F94"
    readonly property color success: isDark ? "#82C28F" : "#357A46"
    readonly property color warning: isDark ? "#E5B567" : "#A66E1E"

    readonly property string fontFamily: Qt.platform.os === "android" ? "sans-serif" : "Inter"
    readonly property string digitFontFamily: "Barlow Condensed"
    readonly property string monoFamily: Qt.platform.os === "android" ? "monospace" : "JetBrains Mono"

    function _color(key, fallback) {
        if (sourceTheme && sourceTheme[key] !== undefined && sourceTheme[key] !== "")
            return sourceTheme[key]
        return fallback
    }

    function alpha(c, a) {
        return Qt.rgba(c.r, c.g, c.b, a)
    }

    function categoryColor(cat) {
        switch (cat) {
        case "deep": return accent
        case "study": return phaseShortBreak
        case "meeting": return warning
        case "sport": return danger
        case "health": return success
        case "rest": return phaseLongBreak
        case "routine": return isDark ? "#6FB7D9" : "#2C7698"
        default: return muted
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
