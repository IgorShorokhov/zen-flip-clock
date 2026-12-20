import QtQuick

Item {
    id: root

    property int count: 5
    property int currentIndex: 1
    property bool hudVisible: true
    property color activeColor: "#F2F2F0"
    property color inactiveColor: "#787882"
    property bool showHandle: true

    signal pageSelected(int index)
    signal settingsRequested()

    implicitWidth: contentCol.implicitWidth
    implicitHeight: contentCol.implicitHeight

    opacity: hudVisible ? 1.0 : 0.0
    visible: opacity > 0.01

    Behavior on opacity {
        NumberAnimation { duration: 260; easing.type: Easing.OutCubic }
    }

    Column {
        id: contentCol
        anchors.centerIn: parent
        spacing: 0

        Row {
            anchors.horizontalCenter: parent.horizontalCenter

            Repeater {
                model: root.count

                Item {
                    id: dot
                    required property int index
                    readonly property bool active: index === root.currentIndex
                    width: active ? 48 : 32
                    height: root.showHandle ? 28 : 20

                    Rectangle {
                        anchors.centerIn: parent
                        width: dot.active ? 28 : 8
                        height: 8
                        radius: 4
                        color: dot.active ? root.activeColor : root.inactiveColor
                        opacity: dot.active ? 0.92 : 0.45

                        Behavior on width {
                            NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: root.pageSelected(dot.index)
                    }
                }
            }
        }

        Item {
            visible: root.showHandle
            anchors.horizontalCenter: parent.horizontalCenter
            width: 96
            height: 24

            AmbientIcon {
                anchors.centerIn: parent
                name: "chevron_up"
                size: 24
                color: root.inactiveColor
                opacity: 0.6
            }

            MouseArea {
                anchors.fill: parent
                onClicked: root.settingsRequested()
            }
        }
    }
}
