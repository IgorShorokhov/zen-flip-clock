import QtQuick

Rectangle {
    id: root

    required property var theme
    property bool on: false
    property bool pressed: false

    width: 52
    height: 32
    radius: 16
    color: on ? theme.primary : theme.containerHighest
    border.width: on ? 0 : 2
    border.color: theme.outline

    Behavior on color {
        ColorAnimation { duration: 160 }
    }

    Rectangle {
        property real size: root.pressed ? 28 : (root.on ? 24 : 16)
        anchors.verticalCenter: parent.verticalCenter
        x: root.on ? root.width - 16 - width / 2 : 16 - width / 2
        width: size
        height: size
        radius: size / 2
        color: root.on ? root.theme.textOnPrimary : root.theme.outline

        Behavior on x {
            NumberAnimation { duration: 300; easing.type: Easing.BezierSpline; easing.bezierCurve: root.theme.spatialFast }
        }
        Behavior on size {
            NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
        }

        AmbientIcon {
            anchors.centerIn: parent
            visible: root.on
            name: "check"
            size: 16
            color: root.theme.primary
        }
    }
}
