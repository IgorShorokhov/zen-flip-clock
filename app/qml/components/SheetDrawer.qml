import QtQuick

Item {
    id: root

    required property var theme
    property bool opened: false
    property bool fitContent: false
    property real contentHeight: 0
    property real safeTop: 0
    property real safeBottom: 0
    property real safeSide: 0
    property real maxSheetWidth: 640
    default property alias contentData: bodyContainer.data

    property real _dragOffset: 0
    property bool _dragging: false
    property real _shown: opened ? 1 : 0

    readonly property real _maxH: height - safeTop - (height > width ? 56 : 8)
    readonly property real _sheetH: fitContent
        ? Math.min(_maxH, contentHeight + grabZone.height + safeBottom)
        : _maxH

    visible: opened || _shown > 0
    enabled: opened

    Behavior on _shown {
        NumberAnimation {
            duration: root.opened ? 420 : 240
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.opened ? root.theme.emphasized : root.theme.emphasizedExit
        }
    }

    Behavior on _dragOffset {
        enabled: !root._dragging
        NumberAnimation {
            duration: 240
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.theme.emphasizedExit
        }
    }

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
        color: root.theme.scrim
        opacity: Math.max(0, Math.min(1, root._shown - root._dragOffset / Math.max(1, root._sheetH)))

        MouseArea {
            anchors.fill: parent
            enabled: root.opened
            onClicked: root.close()
        }
    }

    Rectangle {
        id: panel
        width: Math.min(parent.width - root.safeSide * 2, root.maxSheetWidth)
        height: root._sheetH + 40
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.height - root._sheetH * root._shown + root._dragOffset
        radius: root.theme.cornerXl
        color: root.theme.containerLow

        Item {
            id: grabZone
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: 28

            Rectangle {
                anchors.centerIn: parent
                width: 32
                height: 4
                radius: 2
                color: root.theme.textOnSurfaceVariant
                opacity: 0.6
            }

            MouseArea {
                id: dragArea
                anchors.fill: parent
                anchors.bottomMargin: -12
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

        MouseArea {
            anchors.fill: parent
            z: -1
        }

        Item {
            id: bodyContainer
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: grabZone.bottom
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 40 + root.safeBottom
            clip: true
        }
    }
}
