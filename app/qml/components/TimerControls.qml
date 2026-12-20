import QtQuick

Grid {
    id: root

    required property var theme
    property bool vertical: false
    property bool running: false
    property color accent: theme.accent
    property string thirdIcon: "skip"
    property string thirdLabel: ""
    property bool resetEnabled: true
    property bool thirdEnabled: true

    readonly property real _free: Math.max(0, height - 2 * spacing)
    readonly property real _side: vertical ? _free * 0.29 : 72
    readonly property real _main: vertical ? _free * 0.42 : 128

    signal resetClicked()
    signal playClicked()
    signal thirdClicked()

    columns: vertical ? 1 : 3
    spacing: 12
    width: vertical ? 72 : 72 * 2 + 128 + 24
    height: vertical ? implicitHeight : 72

    component Control: IconButton {
        property bool usable: true
        radius: 28
        iconSize: 30
        iconColor: root.theme.text
        fill: root.theme.cardTop
        pressedFill: root.theme.alpha(root.theme.text, 0.14)
        opacity: usable ? 1.0 : 0.38
        enabled: usable
    }

    Control {
        width: 72
        height: root.vertical ? root._side : 72
        icon: "reset"
        label: "Reset"
        usable: root.resetEnabled
        onClicked: root.resetClicked()
    }

    Control {
        width: root.vertical ? 72 : root._main
        height: root.vertical ? root._main : 72
        icon: root.running ? "pause" : "play"
        label: root.running ? "Pause" : "Start"
        iconSize: 34
        fill: root.running ? root.theme.alpha(root.accent, 0.24) : root.accent
        iconColor: root.running ? root.accent : root.theme.onAccent
        onClicked: root.playClicked()
    }

    Control {
        width: 72
        height: root.vertical ? root._side : 72
        icon: root.thirdIcon
        label: root.thirdLabel
        usable: root.thirdEnabled
        onClicked: root.thirdClicked()
    }
}
