import QtQuick
import QtQuick.Controls

Slider {
    id: root

    required property var theme

    implicitHeight: 48
    leftPadding: 2
    rightPadding: 2

    background: Item {
        x: root.leftPadding
        y: (root.height - height) / 2
        width: root.availableWidth
        height: 16

        readonly property real mid: root.visualPosition * (width - 4) + 2

        Rectangle {
            width: Math.max(0, parent.mid - 8)
            height: parent.height
            topLeftRadius: 8
            bottomLeftRadius: 8
            topRightRadius: 2
            bottomRightRadius: 2
            color: root.theme.primary
        }

        Rectangle {
            x: parent.mid + 8
            width: Math.max(0, parent.width - x)
            height: parent.height
            topLeftRadius: 2
            bottomLeftRadius: 2
            topRightRadius: 8
            bottomRightRadius: 8
            color: root.theme.secondaryContainer

            Rectangle {
                visible: parent.width > 14
                anchors.right: parent.right
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                width: 4
                height: 4
                radius: 2
                color: root.theme.primary
            }
        }
    }

    handle: Rectangle {
        x: root.leftPadding + root.visualPosition * (root.availableWidth - 4) + 2 - width / 2
        y: (root.height - height) / 2
        width: root.pressed ? 2 : 4
        height: 44
        radius: 2
        color: root.theme.primary
    }
}
