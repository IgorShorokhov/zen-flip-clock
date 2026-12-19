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
        spacing: 8

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 10

            Repeater {
                model: root.count

                Rectangle {
                    required property int index
                    readonly property bool active: index === root.currentIndex
                    width: active ? 20 : 6
                    height: 6
                    radius: 3
                    color: active ? root.activeColor : root.inactiveColor
                    opacity: active ? 0.92 : 0.34

                    Behavior on width {
                        NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                    }
                    Behavior on opacity {
                        NumberAnimation { duration: 220 }
                    }

                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -8
                        onClicked: root.pageSelected(parent.index)
                    }
                }
            }
        }

        Item {
            visible: root.showHandle
            anchors.horizontalCenter: parent.horizontalCenter
            width: 56
            height: 20

            AmbientIcon {
                anchors.centerIn: parent
                name: "chevron_up"
                size: 16
                color: root.inactiveColor
                opacity: 0.6
            }

            MouseArea {
                anchors.fill: parent
                anchors.margins: -8
                onClicked: root.settingsRequested()
            }
        }
    }
}
