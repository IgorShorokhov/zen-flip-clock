import QtQuick

Item {
    id: root

    required property var theme
    property bool checked: false
    property color tone: theme.primary
    property color rim: theme.outline
    property string label: ""
    signal toggled()

    width: 48
    height: 48

    Accessible.role: Accessible.CheckBox
    Accessible.name: label
    Accessible.checked: checked
    Accessible.onPressAction: root.toggled()

    Rectangle {
        anchors.centerIn: parent
        width: 24
        height: 24
        radius: root.checked ? 12 : (area.pressed ? 8 : 12)
        color: root.checked ? root.tone : "transparent"
        border.width: root.checked ? 0 : 2
        border.color: root.rim

        Behavior on radius {
            NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
        }
        Behavior on color {
            ColorAnimation { duration: 140 }
        }

        AmbientIcon {
            anchors.centerIn: parent
            visible: root.checked
            name: "check"
            size: 18
            color: root.theme.isDark ? "#14151A" : "#FFFFFF"
        }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        onClicked: root.toggled()
    }
}
