import QtQuick

Rectangle {
    id: root

    property string icon: ""
    property string label: ""
    property string text: ""
    property real iconSize: 26
    property color iconColor: "#F2F2F0"
    property color fill: "transparent"
    property color pressedFill: Qt.rgba(1, 1, 1, 0.10)
    property string fontFamily: ""
    readonly property bool pressed: area.pressed

    signal clicked()
    signal held()

    implicitWidth: 52
    implicitHeight: 52
    width: implicitWidth
    height: implicitHeight
    radius: Math.min(width, height) / 2
    color: area.pressed ? Qt.tint(fill, pressedFill) : fill
    scale: area.pressed ? 0.95 : 1.0

    Accessible.role: Accessible.Button
    Accessible.name: label !== "" ? label : text
    Accessible.onPressAction: root.clicked()

    Behavior on scale {
        NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
    }

    Row {
        anchors.centerIn: parent
        spacing: 10

        AmbientIcon {
            visible: root.icon !== ""
            anchors.verticalCenter: parent.verticalCenter
            name: root.icon
            size: root.iconSize
            color: root.iconColor
        }

        Text {
            visible: root.text !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: root.text
            color: root.iconColor
            font.family: root.fontFamily
            font.pixelSize: 17
            font.weight: Font.Medium
        }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        anchors.margins: Math.min(0, (Math.min(root.width, root.height) - 48) / 2)
        onClicked: root.clicked()
        onPressAndHold: root.held()
    }
}
