import QtQuick

Item {
    id: root

    required property var theme
    property bool vertical: false
    property bool running: false
    property color accent: theme.primary
    property color accentText: theme.textOnPrimary
    property string thirdIcon: "skip_fill"
    property string thirdLabel: ""
    property bool resetEnabled: true
    property bool thirdEnabled: true
    property real spacing: 8

    signal resetClicked()
    signal playClicked()
    signal thirdClicked()

    readonly property real _free: (vertical ? height : width) - spacing * 2
    readonly property int _pressed: reset.pressed ? 0 : (play.pressed ? 1 : (third.pressed ? 2 : -1))
    readonly property real _grow: 0.12

    function _share(index) {
        var base = index === 1 ? 0.46 : 0.27
        if (_pressed < 0)
            return base
        if (_pressed === index)
            return base + _grow * (index === 1 ? 0.8 : 0.6)
        if (_pressed === 1)
            return base - _grow * 0.4
        return index === 1 ? base - _grow * 0.6 : base
    }

    component Part: AppButton {
        property int index: 0
        property real extent: root._free * root._share(index)

        theme: root.theme
        stacked: true
        iconSize: 32
        role: "labelMedium"
        width: root.vertical ? root.width : extent
        height: root.vertical ? extent : root.height
        restRadius: 28
        pressRadius: 16

        Behavior on extent {
            NumberAnimation { duration: 320; easing.type: Easing.BezierSpline; easing.bezierCurve: root.theme.spatialFast }
        }
    }

    Part {
        id: reset
        kind: "surface"
        icon: "reset"
        text: "Сброс"
        enabled: root.resetEnabled
        onClicked: root.resetClicked()
    }

    Part {
        id: play
        index: 1
        x: root.vertical ? 0 : reset.width + root.spacing
        y: root.vertical ? reset.height + root.spacing : 0
        icon: root.running ? "pause_fill" : "play_fill"
        label: root.running ? "Пауза" : "Старт"
        iconSize: 40
        restRadius: root.running ? 28 : Math.min(width, height) / 2
        container: root.running ? root.theme.mix(root.theme.bg, root.accent, 0.3) : root.accent
        content: root.running ? root.accent : root.accentText
        onClicked: root.playClicked()
    }

    Part {
        id: third
        index: 2
        x: root.vertical ? 0 : play.x + play.width + root.spacing
        y: root.vertical ? play.y + play.height + root.spacing : 0
        kind: "surface"
        icon: root.thirdIcon
        text: root.thirdLabel
        enabled: root.thirdEnabled
        onClicked: root.thirdClicked()
    }
}
