import QtQuick

Column {
    id: root

    required property var theme
    property string icon: ""
    property string title: ""
    property string note: ""
    property string action: ""
    signal triggered()

    spacing: 16

    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        width: 72
        height: 72
        radius: 24
        color: root.theme.secondaryContainer

        AmbientIcon {
            anchors.centerIn: parent
            name: root.icon
            size: 32
            color: root.theme.textOnSecondaryContainer
        }
    }

    Column {
        width: parent.width
        spacing: 4

        AppText {
            width: parent.width
            theme: root.theme
            role: "titleLarge"
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            text: root.title
        }

        AppText {
            visible: root.note !== ""
            width: parent.width
            theme: root.theme
            role: "bodyLarge"
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            color: root.theme.textOnSurfaceVariant
            text: root.note
        }
    }

    AppButton {
        visible: root.action !== ""
        anchors.horizontalCenter: parent.horizontalCenter
        theme: root.theme
        kind: "filled"
        role: "titleMedium"
        height: 56
        text: root.action
        onClicked: root.triggered()
    }
}
