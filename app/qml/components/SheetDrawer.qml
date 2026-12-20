import QtQuick

Item {
    id: root

    property bool opened: false
    property real maxSheetHeight: Math.round(height * 0.88)
    property color sheetColor: "#141418"
    property color borderColor: "#23232A"
    property color handleColor: "#787882"
    property color backdropColor: Qt.rgba(0, 0, 0, 0.68)
    default property alias contentData: bodyContainer.data

    property real _dragOffset: 0
    property bool _dragging: false

    readonly property real _sheetH: Math.min(maxSheetHeight, Math.max(260, height - 36))
    readonly property real _closedY: height
    readonly property real _openY: height - _sheetH

    visible: opened || panel.y < height - 1

    function open() {
        _dragOffset = 0
        opened = true
    }

    function close() {
        _dragOffset = 0
        opened = false
    }

    function toggle() {
        if (opened)
            close()
        else
            open()
    }

    Rectangle {
        id: backdrop
        anchors.fill: parent
        color: root.backdropColor
        opacity: {
            var span = Math.max(1, root._sheetH)
            var vis = 1.0 - Math.max(0, Math.min(1, (panel.y - root._openY) / span))
            return vis
        }

        MouseArea {
            anchors.fill: parent
            enabled: root.opened
            onClicked: root.close()
        }
    }

    Rectangle {
        id: panel
        width: Math.min(parent.width, 640)
        height: root._sheetH + 40
        anchors.horizontalCenter: parent.horizontalCenter
        y: (root.opened ? root._openY : root._closedY) + root._dragOffset
        radius: 26
        color: root.sheetColor
        border.color: root.borderColor
        border.width: 1

        Behavior on y {
            enabled: !root._dragging
            NumberAnimation { duration: 340; easing.type: Easing.OutQuint }
        }

        Item {
            id: grabZone
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: 36

            Rectangle {
                anchors.centerIn: parent
                width: 56
                height: 5
                radius: 2.5
                color: root.handleColor
                opacity: 0.45
            }

            MouseArea {
                id: dragArea
                anchors.fill: parent
                property real startY: 0
                property real lastY: 0
                property real velocity: 0
                property double lastTime: 0

                onPressed: function(mouse) {
                    startY = mapToItem(root, mouse.x, mouse.y).y
                    lastY = startY
                    velocity = 0
                    lastTime = Date.now()
                    root._dragging = true
                }

                onPositionChanged: function(mouse) {
                    var curY = mapToItem(root, mouse.x, mouse.y).y
                    var dy = curY - startY
                    var now = Date.now()
                    var dt = Math.max(1, now - lastTime)
                    velocity = (curY - lastY) / dt
                    lastY = curY
                    lastTime = now
                    if (dy < 0)
                        root._dragOffset = -Math.pow(-dy, 0.72) * 1.4
                    else
                        root._dragOffset = dy
                }

                onReleased: {
                    root._dragging = false
                    if (root._dragOffset > root._sheetH * 0.2 || velocity > 0.65)
                        root.close()
                    else
                        root._dragOffset = 0
                }

                onCanceled: {
                    root._dragging = false
                    root._dragOffset = 0
                }
            }
        }

        Item {
            id: bodyContainer
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: grabZone.bottom
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 40
            clip: true
        }
    }
}
