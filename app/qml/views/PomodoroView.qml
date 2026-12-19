import QtQuick
import "../components"

Item {
    id: root

    required property var theme
    signal settingsRequested()

    property bool _holdPulse: false

    readonly property color phaseColor: root.theme.phaseColor(app.pomodoroPhase)
    readonly property real ringSize: Math.min(
        width - 36,
        height - (height > width ? 180 : 120),
        420
    )

    function triggerFlip() {
        face.triggerFlip()
    }

    function _pulseReset() {
        _holdPulse = true
        pulseTimer.restart()
        app.resetPomodoro()
    }

    Rectangle {
        anchors.fill: parent
        color: root.theme.bg
    }

    Timer {
        id: pulseTimer
        interval: 180
        onTriggered: root._holdPulse = false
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

    Column {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -18
        spacing: Math.max(16, Math.round(root.height * 0.032))

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 10

            AmbientIcon {
                anchors.verticalCenter: parent.verticalCenter
                name: app.pomodoroPhase === "work" ? "pomodoro" : (app.pomodoroPhase === "short_break" ? "moon" : "sun")
                size: 16
                color: root.phaseColor
            }

            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                Repeater {
                    model: Math.max(1, app.pomodoroRoundsTotal)

                    Rectangle {
                        required property int index
                        readonly property bool filled: index < app.pomodoroRound
                        readonly property bool current: index === app.pomodoroRound - 1
                        width: current ? 16 : 6
                        height: 6
                        radius: 3
                        color: filled ? root.phaseColor : root.theme.muted
                        opacity: current ? 1.0 : (filled ? 0.55 : 0.25)

                        Behavior on width {
                            NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                        }
                    }
                }
            }
        }

        Item {
            id: ringContainer
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.max(220, root.ringSize)
            height: Math.max(220, root.ringSize)
            scale: root._holdPulse ? 0.94 : 1.0

            Behavior on scale {
                NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
            }

            TapHandler {
                onTapped: app.togglePomodoro()
                onLongPressed: root._pulseReset()
            }

            CircularProgress {
                anchors.fill: parent
                progress: app.pomodoroProgress
                strokeWidth: Math.max(4, Math.round(root.ringSize * 0.016))
                trackColor: root.theme.alpha(root.theme.cardBorder, 0.85)
                progressColor: root.phaseColor
            }

            FlipClockFace {
                id: face
                anchors.centerIn: parent
                width: Math.round(ringContainer.width * 0.72)
                height: Math.round(ringContainer.height * 0.44)
                forceHorizontal: true
                hourText: app.pomodoroMinuteText
                minuteText: app.pomodoroSecondText
                showSeconds: false
                showAmPmOnTopCard: false
                cardTop: root.theme.cardTop
                cardBottom: root.theme.cardBottom
                cardBorder: app.pomodoroRunning
                    ? root.theme.alpha(root.phaseColor, 0.42)
                    : root.theme.cardBorder
                textColor: root.theme.text
                seamColor: root.theme.seam
                isDark: root.theme.isDark
                fontFamily: root.theme.digitFontFamily
            }
        }

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            height: 60
            width: actionsRow.implicitWidth + 24
            radius: 30
            color: root.theme.pillBg
            border.color: root.theme.pillBorder
            border.width: 1

            Row {
                id: actionsRow
                anchors.centerIn: parent
                spacing: 12

                Rectangle {
                    width: 46
                    height: 46
                    radius: 23
                    color: resetArea.pressed ? root.theme.surfacePressed : "transparent"

                    AmbientIcon {
                        anchors.centerIn: parent
                        name: "reset"
                        size: 21
                        color: root.theme.text
                    }

                    MouseArea {
                        id: resetArea
                        anchors.fill: parent
                        onClicked: root._pulseReset()
                    }
                }

                Rectangle {
                    width: 58
                    height: 46
                    radius: 23
                    color: app.pomodoroRunning
                        ? root.theme.alpha(root.phaseColor, 0.22)
                        : root.phaseColor
                    scale: playArea.pressed ? 0.94 : 1.0

                    Behavior on scale {
                        NumberAnimation { duration: 120 }
                    }

                    AmbientIcon {
                        anchors.centerIn: parent
                        name: app.pomodoroRunning ? "pause" : "play"
                        size: 22
                        color: app.pomodoroRunning ? root.phaseColor : (root.theme.isDark ? "#0A0A0D" : "#FFFFFF")
                    }

                    MouseArea {
                        id: playArea
                        anchors.fill: parent
                        onClicked: app.togglePomodoro()
                    }
                }

                Rectangle {
                    width: 46
                    height: 46
                    radius: 23
                    color: skipArea.pressed ? root.theme.surfacePressed : "transparent"

                    AmbientIcon {
                        anchors.centerIn: parent
                        name: "skip"
                        size: 20
                        color: root.theme.text
                    }

                    MouseArea {
                        id: skipArea
                        anchors.fill: parent
                        onClicked: app.skipPomodoroPhase()
                    }
                }
            }
        }
    }
}
