import QtQuick

ListRow {
    id: root

    property string value: ""
    property real valueWidth: 64
    signal stepped(int delta)

    AppButton {
        theme: root.theme
        kind: "surface"
        width: 40
        height: 40
        icon: "minus"
        iconSize: 20
        label: root.title + ": меньше"
        anchors.verticalCenter: parent.verticalCenter
        onClicked: root.stepped(-1)
    }

    AppText {
        theme: root.theme
        role: "titleMedium"
        digits: true
        width: root.valueWidth
        height: 40
        horizontalAlignment: Text.AlignHCenter
        text: root.value
    }

    AppButton {
        theme: root.theme
        kind: "surface"
        width: 40
        height: 40
        icon: "plus"
        iconSize: 20
        label: root.title + ": больше"
        anchors.verticalCenter: parent.verticalCenter
        onClicked: root.stepped(1)
    }
}
