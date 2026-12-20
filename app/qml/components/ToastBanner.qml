import QtQuick

Item {
    id: root

    property string message: ""
    property string kind: "info"
    property bool showing: false
    property color bgColor: "#141418"
    property color borderColor: "#23232A"
    property color textColor: "#F2F2F0"
    property color accentColor: "#8EA4FF"
    property color dangerColor: "#D46A6A"
    property color successColor: "#82C28F"
    property string fontFamily: ""

    implicitHeight: pill.height
    implicitWidth: Math.min(parent ? parent.width - 32 : 340, pill.width)
    width: pill.width
    height: pill.height
    visible: opacity > 0.01
    opacity: showing ? 1.0 : 0.0

    readonly property color iconColor: {
        if (kind === "error" || kind === "danger")
            return dangerColor
        if (kind === "success" || kind === "ok")
            return successColor
        return accentColor
    }

    readonly property string iconName: {
        if (kind === "error" || kind === "danger")
            return "close"
        if (kind === "success" || kind === "ok")
            return "check"
        return "spark"
    }

    function show(msg, toastKind, durationMs) {
        if (!msg || msg === "")
            return
        message = msg
        kind = (toastKind !== undefined && toastKind !== "") ? toastKind : "info"
        showing = true
        hideTimer.interval = (durationMs !== undefined && durationMs > 0) ? durationMs : Math.max(2800, 1200 + msg.length * 55)
        hideTimer.restart()
    }

    function dismiss() {
        hideTimer.stop()
        showing = false
    }

    transform: Translate {
        y: root.showing ? 0 : -14
        Behavior on y {
            NumberAnimation { duration: 260; easing.type: Easing.OutCubic }
        }
    }

    Behavior on opacity {
        NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
    }

    Timer {
        id: hideTimer
        repeat: false
        onTriggered: root.showing = false
    }

    Rectangle {
        id: pill
        height: Math.max(56, messageText.height + 26)
        width: row.implicitWidth + 40
        radius: 28
        color: root.bgColor
        border.color: root.borderColor
        border.width: 1

        Row {
            id: row
            anchors.centerIn: parent
            spacing: 12

            AmbientIcon {
                anchors.verticalCenter: parent.verticalCenter
                name: root.iconName
                size: 24
                color: root.iconColor
            }

            Text {
                id: messageText
                anchors.verticalCenter: parent.verticalCenter
                text: root.message
                color: root.textColor
                font.family: root.fontFamily
                font.pixelSize: 17
                font.weight: Font.Medium
                elide: Text.ElideRight
                wrapMode: Text.Wrap
                maximumLineCount: 3
                width: Math.min(implicitWidth, root.parent ? Math.min(root.parent.width, 640) - 108 : 260)
            }
        }

        MouseArea {
            anchors.fill: parent
            onClicked: root.dismiss()
        }
    }
}
