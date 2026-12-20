import QtQuick
import "../components"

Item {
    id: root

    required property var theme
    signal settingsRequested()

    readonly property bool landscape: width > height
    readonly property bool hasLaps: app.stopwatchLaps && app.stopwatchLaps.length > 0
    readonly property real lapsWidth: landscape && hasLaps ? Math.min(250, width * 0.28) : 0

    function triggerFlip() {
        face.triggerFlip()
    }

    Rectangle {
        anchors.fill: parent
        color: root.theme.bg
    }

    DragHandler {
        target: null
        xAxis.enabled: false
        yAxis.enabled: true
        dragThreshold: 22
        onActiveChanged: {
            if (!active && translation.y < -42)
                root.settingsRequested()
        }
    }

    FlipClockFace {
        id: face
        x: root.landscape ? 20 : 16
        y: root.landscape ? 18 : 28
        width: root.landscape
            ? controls.x - x - 14 - (root.lapsWidth > 0 ? root.lapsWidth + 14 : 0)
            : root.width - x * 2
        height: {
            if (root.landscape)
                return root.height - y - 26
            if (root.hasLaps)
                return Math.round(width * 0.62)
            return controls.y - y - 24
        }
        theme: root.theme
        forceHorizontal: root.landscape || root.hasLaps
        hourText: app.stopwatchMinuteText
        minuteText: app.stopwatchSecondText
        sideLabel: "." + app.stopwatchCentiText
        sideLabelColor: app.stopwatchRunning ? root.theme.accent : root.theme.muted
        sideLabelSize: Math.max(22, Math.round(cardH * 0.095))

        TapHandler {
            onTapped: app.toggleStopwatch()
            onLongPressed: app.resetStopwatch()
        }
    }

    ListView {
        id: lapsList
        visible: root.hasLaps
        x: root.landscape ? face.x + face.width + 14 : 16
        y: root.landscape ? 18 : face.y + face.height + 16
        width: root.landscape ? root.lapsWidth : root.width - 32
        height: root.landscape ? face.height : controls.y - y - 16
        clip: true
        spacing: 8
        model: app.stopwatchLaps
        onCountChanged: positionViewAtEnd()

        delegate: Rectangle {
            required property var modelData
            width: lapsList.width
            height: 56
            radius: 16
            color: root.theme.cardTop

            Text {
                anchors.left: parent.left
                anchors.leftMargin: 18
                anchors.verticalCenter: parent.verticalCenter
                text: modelData.index
                color: root.theme.muted
                font.family: root.theme.fontFamily
                font.pixelSize: 17
            }

            Text {
                anchors.right: root.landscape ? parent.right : undefined
                anchors.rightMargin: 18
                anchors.horizontalCenter: root.landscape ? undefined : parent.horizontalCenter
                anchors.verticalCenter: parent.verticalCenter
                text: "+" + modelData.lapText
                color: root.theme.accent
                font.family: root.theme.fontFamily
                font.pixelSize: 18
                font.weight: Font.Medium
                font.features: ({ "tnum": 1 })
            }

            Text {
                visible: !root.landscape
                anchors.right: parent.right
                anchors.rightMargin: 18
                anchors.verticalCenter: parent.verticalCenter
                text: modelData.totalText
                color: root.theme.text
                font.family: root.theme.fontFamily
                font.pixelSize: 18
                font.features: ({ "tnum": 1 })
            }
        }
    }

    TimerControls {
        id: controls
        theme: root.theme
        vertical: root.landscape
        running: app.stopwatchRunning
        thirdIcon: "flag"
        thirdLabel: "Lap"
        resetEnabled: app.stopwatchElapsedMs > 0 || root.hasLaps
        thirdEnabled: app.stopwatchRunning
        x: root.landscape ? root.width - 20 - width : (root.width - width) / 2
        y: root.landscape ? 18 : root.height - 136
        height: root.landscape ? root.height - 18 - 26 : 72
        onResetClicked: app.resetStopwatch()
        onPlayClicked: app.toggleStopwatch()
        onThirdClicked: app.lapStopwatch()
    }
}
