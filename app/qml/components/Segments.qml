import QtQuick

Row {
    id: root

    required property var theme
    property var options: []
    property int currentIndex: 0
    property real segmentHeight: 40

    signal picked(int index)

    spacing: 2

    Repeater {
        model: root.options

        Item {
            id: segment
            required property int index
            required property string modelData
            readonly property bool selected: index === root.currentIndex
            readonly property bool first: index === 0
            readonly property bool last: index === root.options.length - 1
            readonly property real full: root.segmentHeight / 2
            readonly property real inner: area.pressed ? 4 : 8

            width: (root.width - root.spacing * (root.options.length - 1)) / root.options.length
            height: root.segmentHeight

            Accessible.role: Accessible.RadioButton
            Accessible.name: modelData
            Accessible.checked: selected
            Accessible.onPressAction: root.picked(index)

            Rectangle {
                anchors.fill: parent
                topLeftRadius: segment.selected || segment.first ? segment.full : segment.inner
                bottomLeftRadius: topLeftRadius
                topRightRadius: segment.selected || segment.last ? segment.full : segment.inner
                bottomRightRadius: topRightRadius
                color: segment.selected ? root.theme.primary : root.theme.containerHigh

                Behavior on topLeftRadius {
                    NumberAnimation { duration: 260; easing.type: Easing.BezierSpline; easing.bezierCurve: root.theme.spatialFast }
                }
                Behavior on topRightRadius {
                    NumberAnimation { duration: 260; easing.type: Easing.BezierSpline; easing.bezierCurve: root.theme.spatialFast }
                }
                Behavior on color {
                    ColorAnimation { duration: 180 }
                }
            }

            AppText {
                anchors.centerIn: parent
                width: Math.min(implicitWidth, parent.width - 8)
                elide: Text.ElideRight
                theme: root.theme
                role: "labelLarge"
                text: segment.modelData
                color: segment.selected ? root.theme.textOnPrimary : root.theme.textOnSurfaceVariant
            }

            MouseArea {
                id: area
                anchors.fill: parent
                anchors.topMargin: Math.min(0, (root.segmentHeight - 48) / 2)
                anchors.bottomMargin: anchors.topMargin
                onClicked: root.picked(segment.index)
            }
        }
    }
}
