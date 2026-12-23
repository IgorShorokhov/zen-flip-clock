import QtQuick

Item {
    id: root

    required property var theme
    property string title: ""
    property string subtitle: ""
    property color titleColor: theme.textOnSurface
    property bool gearVisible: true
    property bool badge: false
    default property alias actions: actionRow.data

    signal settingsRequested()

    height: 56

    Column {
        anchors.left: parent.left
        anchors.leftMargin: 8
        anchors.right: actionRow.left
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter

        AppText {
            width: parent.width
            theme: root.theme
            role: "titleLarge"
            text: root.title
            color: root.titleColor
            elide: Text.ElideRight
        }

        AppText {
            visible: root.subtitle !== ""
            width: parent.width
            theme: root.theme
            role: "bodySmall"
            digits: true
            text: root.subtitle
            color: root.theme.textOnSurfaceVariant
            elide: Text.ElideRight
        }
    }

    Row {
        id: actionRow
        anchors.right: gear.left
        anchors.verticalCenter: parent.verticalCenter
        spacing: 4
    }

    AppButton {
        id: gear
        anchors.right: parent.right
        anchors.rightMargin: -8
        anchors.verticalCenter: parent.verticalCenter
        theme: root.theme
        icon: "settings"
        label: "Настройки"
        opacity: root.gearVisible ? 1 : 0
        enabled: root.gearVisible
        onClicked: root.settingsRequested()

        Behavior on opacity {
            NumberAnimation { duration: 200 }
        }

        Rectangle {
            visible: root.badge
            x: 31
            y: 9
            width: 8
            height: 8
            radius: 4
            color: root.theme.error
        }
    }
}
