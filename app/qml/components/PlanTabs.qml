import QtQuick

Item {
    id: root

    required property var theme
    property int currentIndex: 0
    property bool gearVisible: true
    property bool badge: false

    signal picked(int index)
    signal settingsRequested()

    height: 56

    Segments {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width - (root.gearVisible ? gear.width + 4 : 0)
        theme: root.theme
        options: ["Сейчас", "День", "Задачи"]
        currentIndex: root.currentIndex
        onPicked: function(index) { root.picked(index) }
    }

    AppButton {
        id: gear
        visible: root.gearVisible
        anchors.right: parent.right
        anchors.rightMargin: -8
        anchors.verticalCenter: parent.verticalCenter
        theme: root.theme
        icon: "settings"
        label: "Настройки"
        onClicked: root.settingsRequested()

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
