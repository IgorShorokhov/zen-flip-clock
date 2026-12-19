import QtQuick
import "../components"

Item {
    id: root

    required property var theme
    signal settingsRequested()

    property bool _holdPulse: false

    readonly property bool isPortrait: height > width * 1.05
    readonly property bool hasLaps: app.stopwatchLaps && app.stopwatchLaps.length > 0

    function triggerFlip() {
        face.triggerFlip()
    }

    function _pulseReset() {
        _holdPulse = true
        pulseResetTimer.restart()
        app.resetStopwatch()
    }

    Rectangle {
        anchors.fill: parent
        color: root.theme.bg
    }

    Timer {
        id: pulseResetTimer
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
        id: mainCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.topMargin: Math.max(20, Math.round(parent.height * 0.04))
        anchors.bottomMargin: 64
        anchors.leftMargin: 22
        anchors.rightMargin: 22
        spacing: Math.max(12, Math.round(root.height * 0.022))

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 8
            opacity: 0.72

            AmbientIcon {
                anchors.verticalCenter: parent.verticalCenter
                name: "stopwatch"
                size: 16
                color: app.stopwatchRunning ? root.theme.accent : root.theme.muted
            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 6
                height: 6
                radius: 3
                color: app.stopwatchRunning ? root.theme.accent : root.theme.muted
                opacity: app.stopwatchRunning ? 1.0 : 0.45
            }
        }

        Item {
            id: clockArea
            width: parent.width
            height: root.hasLaps
                ? Math.max(150, Math.round(root.height * (root.isPortrait ? 0.36 : 0.44)))
                : Math.max(200, Math.round(root.height * (root.isPortrait ? 0.56 : 0.58)))
            scale: root._holdPulse ? 0.94 : 1.0

            Behavior on scale {
                NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
            }

            Behavior on height {
                NumberAnimation { duration: 280; easing.type: Easing.OutCubic }
            }

            TapHandler {
                onTapped: app.toggleStopwatch()
                onLongPressed: root._pulseReset()
            }

            Column {
                anchors.centerIn: parent
                spacing: 14

                FlipClockFace {
                    id: face
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.min(clockArea.width - 12, root.isPortrait ? 340 : 480)
                    height: Math.min(clockArea.height - 52, root.isPortrait ? 280 : 250)
                    forceHorizontal: true
                    hourText: app.stopwatchMinuteText
                    minuteText: app.stopwatchSecondText
                    showSeconds: false
                    showAmPmOnTopCard: false
                    cardTop: root.theme.cardTop
                    cardBottom: root.theme.cardBottom
                    cardBorder: app.stopwatchRunning
                        ? root.theme.alpha(root.theme.accent, 0.42)
                        : root.theme.cardBorder
                    textColor: root.theme.text
                    seamColor: root.theme.seam
                    isDark: root.theme.isDark
                    fontFamily: root.theme.digitFontFamily
                }

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 68
                    height: 32
                    radius: 10
                    color: root.theme.cardTop
                    border.color: app.stopwatchRunning
                        ? root.theme.alpha(root.theme.accent, 0.36)
                        : root.theme.cardBorder
                    border.width: 1

                    Text {
                        anchors.centerIn: parent
                        text: "." + app.stopwatchCentiText
                        color: app.stopwatchRunning ? root.theme.accent : root.theme.muted
                        font.family: root.theme.monoFamily
                        font.pixelSize: 16
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })
                    }
                }
            }
        }

        Rectangle {
            id: controlsPill
            anchors.horizontalCenter: parent.horizontalCenter
            height: 60
            width: controlsRow.implicitWidth + 24
            radius: 30
            color: root.theme.pillBg
            border.color: root.theme.pillBorder
            border.width: 1

            Row {
                id: controlsRow
                anchors.centerIn: parent
                spacing: 12

                Rectangle {
                    width: 46
                    height: 46
                    radius: 23
                    color: resetArea.pressed ? root.theme.surfacePressed : "transparent"
                    opacity: (app.stopwatchElapsedMs > 0 || root.hasLaps) ? 1.0 : 0.35

                    AmbientIcon {
                        anchors.centerIn: parent
                        name: "reset"
                        size: 21
                        color: root.theme.text
                    }

                    MouseArea {
                        id: resetArea
                        anchors.fill: parent
                        enabled: app.stopwatchElapsedMs > 0 || root.hasLaps
                        onClicked: root._pulseReset()
                    }
                }

                Rectangle {
                    width: 58
                    height: 46
                    radius: 23
                    color: app.stopwatchRunning
                        ? root.theme.alpha(root.theme.accent, 0.22)
                        : root.theme.accent
                    scale: playArea.pressed ? 0.94 : 1.0

                    Behavior on scale {
                        NumberAnimation { duration: 120 }
                    }

                    AmbientIcon {
                        anchors.centerIn: parent
                        name: app.stopwatchRunning ? "pause" : "play"
                        size: 22
                        color: app.stopwatchRunning ? root.theme.accent : (root.theme.isDark ? "#0A0A0D" : "#FFFFFF")
                    }

                    MouseArea {
                        id: playArea
                        anchors.fill: parent
                        onClicked: app.toggleStopwatch()
                    }
                }

                Rectangle {
                    width: 46
                    height: 46
                    radius: 23
                    color: lapArea.pressed ? root.theme.surfacePressed : "transparent"
                    opacity: app.stopwatchRunning ? 1.0 : 0.35

                    AmbientIcon {
                        anchors.centerIn: parent
                        name: "flag"
                        size: 20
                        color: root.theme.text
                    }

                    MouseArea {
                        id: lapArea
                        anchors.fill: parent
                        enabled: app.stopwatchRunning
                        onClicked: app.lapStopwatch()
                    }
                }
            }
        }

        ListView {
            id: lapsList
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(parent.width, 420)
            height: Math.max(0, mainCol.height - mainCol.spacing * 3 - 20 - clockArea.height - controlsPill.height)
            visible: root.hasLaps
            clip: true
            spacing: 6
            model: app.stopwatchLaps

            delegate: Rectangle {
                required property var modelData
                width: lapsList.width
                height: 40
                radius: 12
                color: root.theme.alpha(root.theme.cardTop, 0.72)
                border.color: root.theme.cardBorder
                border.width: 1

                Row {
                    anchors.left: parent.left
                    anchors.leftMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10

                    Text {
                        text: "#" + (modelData.index < 10 ? "0" + modelData.index : modelData.index)
                        color: root.theme.muted
                        font.family: root.theme.monoFamily
                        font.pixelSize: 12
                        font.features: ({ "tnum": 1 })
                    }
                }

                Text {
                    anchors.centerIn: parent
                    text: "+" + modelData.lapText
                    color: root.theme.accent
                    font.family: root.theme.monoFamily
                    font.pixelSize: 13
                    font.weight: Font.Medium
                    font.features: ({ "tnum": 1 })
                }

                Text {
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData.totalText
                    color: root.theme.text
                    font.family: root.theme.monoFamily
                    font.pixelSize: 13
                    font.features: ({ "tnum": 1 })
                }
            }
        }
    }
}
