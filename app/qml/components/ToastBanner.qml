import QtQuick

Item {
    id: root

    required property var theme
    property string message: ""
    property string kind: "info"
    property string actionText: ""
    property bool showing: false
    property var _action: null
    property real maxWidth: 560

    width: Math.min(maxWidth, row.implicitWidth + 28)
    height: Math.max(48, messageText.height + 24)
    visible: opacity > 0.01
    opacity: showing ? 1 : 0

    readonly property string iconName: {
        if (kind === "error" || kind === "danger")
            return "info"
        if (kind === "success" || kind === "ok")
            return "check"
        return ""
    }

    function show(msg, toastKind, durationMs, action, onAction) {
        if (!msg || msg === "")
            return
        message = msg
        kind = toastKind ? toastKind : "info"
        actionText = action ? action : ""
        _action = onAction ? onAction : null
        showing = true
        hideTimer.interval = durationMs > 0 ? durationMs : Math.max(actionText !== "" ? 7000 : 2800, 1200 + msg.length * 55)
        hideTimer.restart()
    }

    function dismiss() {
        hideTimer.stop()
        showing = false
    }

    transform: Translate {
        y: root.showing ? 0 : 24
        Behavior on y {
            NumberAnimation { duration: 320; easing.type: Easing.BezierSpline; easing.bezierCurve: root.theme.emphasized }
        }
    }

    Behavior on opacity {
        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
    }

    Timer {
        id: hideTimer
        onTriggered: root.showing = false
    }

    Rectangle {
        anchors.fill: parent
        radius: root.theme.cornerXs
        color: root.theme.inverseSurface
        Accessible.role: Accessible.AlertMessage
        Accessible.name: root.message

        MouseArea {
            anchors.fill: parent
            onClicked: root.dismiss()
        }

        Row {
            id: row
            x: 16
            anchors.verticalCenter: parent.verticalCenter
            spacing: 12

            AmbientIcon {
                visible: root.iconName !== ""
                anchors.verticalCenter: parent.verticalCenter
                name: root.iconName
                size: 20
                color: root.theme.inverseOnSurface
            }

            AppText {
                id: messageText
                anchors.verticalCenter: parent.verticalCenter
                theme: root.theme
                role: "bodyMedium"
                text: root.message
                color: root.theme.inverseOnSurface
                wrapMode: Text.Wrap
                maximumLineCount: 3
                elide: Text.ElideRight
                width: Math.min(implicitWidth, root.maxWidth - 32 - (root.iconName !== "" ? 32 : 0) - (action.visible ? action.width + 12 : 0))
            }

            AppButton {
                id: action
                visible: root.actionText !== ""
                anchors.verticalCenter: parent.verticalCenter
                theme: root.theme
                height: 40
                sidePadding: 12
                text: root.actionText
                content: root.theme.inversePrimary
                onClicked: {
                    var run = root._action
                    root.dismiss()
                    if (run)
                        run()
                }
            }
        }
    }
}
