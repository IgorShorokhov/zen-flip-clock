import QtQuick
import "../components"

Item {
    id: root

    required property var theme
    signal settingsRequested()

    property bool revealed: false
    property real shown: controlsVisible ? 1.0 : 0.0

    readonly property bool landscape: width > height
    readonly property bool controlsVisible: !app.pomodoroRunning || revealed
    readonly property color phaseColor: theme.phaseColor(app.pomodoroPhase)
    readonly property string phaseName: {
        if (app.pomodoroPhase === "short_break")
            return "Short Break"
        if (app.pomodoroPhase === "long_break")
            return "Long Break"
        return "Focus"
    }
    readonly property string roundText: app.pomodoroRound + "/" + app.pomodoroRoundsTotal

    function triggerFlip() {
        face.triggerFlip()
    }

    function reveal() {
        revealed = true
        hideTimer.restart()
    }

    Behavior on shown {
        NumberAnimation { duration: 280; easing.type: Easing.OutCubic }
    }

    Timer {
        id: hideTimer
        interval: 3500
        onTriggered: root.revealed = false
    }

    Connections {
        target: app
        property bool wasRunning: false
        function onPomodoroChanged() {
            if (app.pomodoroRunning && !wasRunning)
                root.reveal()
            wasRunning = app.pomodoroRunning
        }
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

    TapHandler {
        onTapped: {
            if (root.controlsVisible && app.pomodoroRunning)
                root.revealed = false
            else
                root.reveal()
        }
    }

    Item {
        id: header
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: 24
        anchors.leftMargin: 26
        anchors.rightMargin: 26
        height: 28
        visible: !root.landscape

        Text {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: root.phaseName
            color: root.phaseColor
            font.family: root.theme.fontFamily
            font.pixelSize: 19
            font.weight: Font.Medium
        }

        Text {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: root.roundText
            color: root.theme.muted
            font.family: root.theme.fontFamily
            font.pixelSize: 19
            font.weight: Font.Medium
            font.features: ({ "tnum": 1 })
        }
    }

    FlipClockFace {
        id: face
        x: root.landscape ? 20 : 16
        y: root.landscape ? 18 : 66
        width: root.width - x * 2 - (root.landscape ? root.shown * (controls.width + 14) : 0)
        height: rounds.y - y - (root.landscape ? 12 : 20)
        theme: root.theme
        hourText: app.pomodoroMinuteText
        minuteText: app.pomodoroSecondText
        bottomLabel: root.landscape ? root.phaseName : ""
        sideLabel: root.landscape ? root.roundText : ""
    }

    Row {
        id: rounds
        x: root.landscape ? 20 : 16
        y: root.height - (root.landscape ? 38 : 72 + root.shown * 96)
        width: root.width - x * 2
        height: 8
        spacing: 8

        Repeater {
            model: Math.max(1, app.pomodoroRoundsTotal)

            Rectangle {
                id: segment
                required property int index
                readonly property bool current: index === app.pomodoroRound - 1
                width: (rounds.width - rounds.spacing * (app.pomodoroRoundsTotal - 1)) / Math.max(1, app.pomodoroRoundsTotal)
                height: rounds.height
                radius: height / 2
                color: index < app.pomodoroRound - 1 ? root.theme.alpha(root.theme.phaseWork, 0.5) : root.theme.track

                Rectangle {
                    visible: segment.current && width > 0
                    width: Math.max(app.pomodoroProgress > 0 ? height : 0, parent.width * app.pomodoroProgress)
                    height: parent.height
                    radius: height / 2
                    color: root.phaseColor
                }
            }
        }
    }

    TimerControls {
        id: controls
        theme: root.theme
        vertical: root.landscape
        running: app.pomodoroRunning
        accent: root.phaseColor
        thirdIcon: "skip"
        thirdLabel: "Skip"
        visible: root.shown > 0.01
        enabled: root.controlsVisible
        opacity: root.shown
        x: root.landscape ? root.width - 20 - width * root.shown : (root.width - width) / 2
        y: root.landscape ? face.y : root.height - 64 - 72 * root.shown
        height: root.landscape ? face.height : 72
        onResetClicked: app.resetPomodoro()
        onPlayClicked: app.togglePomodoro()
        onThirdClicked: {
            app.skipPomodoroPhase()
            if (app.pomodoroRunning)
                root.reveal()
        }
    }
}
