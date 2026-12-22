import QtQuick
import QtQuick.Controls
import "components"
import "views"

ApplicationWindow {
    id: win

    width: 412
    height: 892
    minimumWidth: 320
    minimumHeight: 460
    visible: true
    title: "ZenFlip"
    color: appTheme.bg

    property bool hudVisible: true
    property alias currentViewIndex: pager.currentIndex

    Theme {
        id: appTheme
        sourceTheme: app.theme
    }

    function showHudTemporarily() {
        hudVisible = true
        if (pager.currentIndex === 1)
            hudAutoHide.restart()
        else
            hudAutoHide.stop()
    }

    function openSettings() {
        clockView.closePopups()
        dayView.closePopups()
        settingsDrawer.open()
    }

    function closeSettings() {
        settingsDrawer.close()
    }

    Timer {
        id: hudAutoHide
        interval: 3500
        repeat: false
        onTriggered: {
            if (pager.currentIndex === 1 && !settingsDrawer.opened && !clockView.quickMenuOpen)
                win.hudVisible = false
        }
    }

    Connections {
        target: app

        function onToastRequested(message, kind) {
            toast.show(message, kind)
        }

        function onForceFlipRequested() {
            if (pager.currentIndex === 1)
                clockView.triggerFlip()
            else if (pager.currentIndex === 2)
                pomodoroView.triggerFlip()
            else if (pager.currentIndex === 0)
                stopwatchView.triggerFlip()
        }

        function onPomodoroPhaseFinished(phase) {
            var label = phase === "work" ? "Focus" : (phase === "short_break" ? "Break" : "Long Break")
            toast.show(label, "success", 3200)
        }

        function onScreenshotStateChanged(viewIndex, settingsOpen) {
            clockView.closePopups()
            dayView.closePopups()
            pager.currentIndex = Math.max(0, Math.min(pager.count - 1, viewIndex))
            if (settingsOpen)
                win.openSettings()
            else
                win.closeSettings()
            win.showHudTemporarily()
        }
    }

    Item {
        id: rootFocus
        anchors.fill: parent
        focus: true

        Keys.onPressed: function(event) {
            var textEditing = win.activeFocusItem !== null
                && (win.activeFocusItem instanceof TextInput || win.activeFocusItem instanceof TextEdit)

            if (event.key === Qt.Key_Escape) {
                if (settingsDrawer.opened) {
                    settingsDrawer.close()
                    event.accepted = true
                } else if (dayView.editorOpen) {
                    dayView.closePopups()
                    event.accepted = true
                } else if (clockView.quickMenuOpen) {
                    clockView.closePopups()
                    event.accepted = true
                }
                return
            }

            if (textEditing)
                return

            if (event.key === Qt.Key_Left) {
                if (pager.currentIndex > 0)
                    pager.currentIndex -= 1
                win.showHudTemporarily()
                event.accepted = true
            } else if (event.key === Qt.Key_Right) {
                if (pager.currentIndex < pager.count - 1)
                    pager.currentIndex += 1
                win.showHudTemporarily()
                event.accepted = true
            } else if (event.key === Qt.Key_Space) {
                if (pager.currentIndex === 2) {
                    app.togglePomodoro()
                    event.accepted = true
                } else if (pager.currentIndex === 0) {
                    app.toggleStopwatch()
                    event.accepted = true
                }
            } else if (event.key === Qt.Key_R) {
                if (pager.currentIndex === 2) {
                    app.resetPomodoro()
                    event.accepted = true
                } else if (pager.currentIndex === 0) {
                    app.resetStopwatch()
                    event.accepted = true
                }
            } else if (event.key === Qt.Key_L) {
                if (pager.currentIndex === 0) {
                    app.lapStopwatch()
                    event.accepted = true
                }
            } else if (event.key === Qt.Key_S) {
                if (settingsDrawer.opened)
                    settingsDrawer.close()
                else
                    win.openSettings()
                event.accepted = true
            }
        }

        SwipeView {
            id: pager
            anchors.fill: parent
            currentIndex: 1
            interactive: !settingsDrawer.opened && !dayView.editorOpen
            clip: true

            onCurrentIndexChanged: {
                clockView.closePopups()
                if (currentIndex !== 4)
                    dayView.closePopups()
                else
                    Qt.callLater(dayView.showNow)
                win.showHudTemporarily()
            }

            StopwatchView {
                id: stopwatchView
                theme: appTheme
                onSettingsRequested: win.openSettings()
            }

            ClockView {
                id: clockView
                theme: appTheme
                hudVisible: win.hudVisible
                onHudToggleRequested: {
                    if (win.hudVisible) {
                        hudAutoHide.stop()
                        win.hudVisible = false
                    } else {
                        win.showHudTemporarily()
                    }
                }
                onSettingsRequested: win.openSettings()
                onUserInteracted: win.showHudTemporarily()
            }

            PomodoroView {
                id: pomodoroView
                theme: appTheme
                onSettingsRequested: win.openSettings()
            }

            NowView {
                theme: appTheme
                onSettingsRequested: win.openSettings()
            }

            DayView {
                id: dayView
                theme: appTheme
                onSettingsRequested: win.openSettings()
            }

            PlannerChatView {
                id: plannerView
                theme: appTheme
                onSettingsRequested: {
                    settingsSheet.showPlanner()
                    win.openSettings()
                }
            }
        }

        Item {
            id: bottomSwipeZone
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 44
            z: 35
            visible: !settingsDrawer.opened && !dayView.editorOpen

            DragHandler {
                target: null
                xAxis.enabled: false
                yAxis.enabled: true
                dragThreshold: 12
                onActiveChanged: {
                    if (!active && translation.y < -28)
                        win.openSettings()
                }
            }
        }

        GestureHint {
            id: navHint
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: showHandle ? 8 : 3
            z: 38
            showHandle: win.height >= win.width
            count: pager.count
            currentIndex: pager.currentIndex
            hudVisible: {
                if (dayView.editorOpen)
                    return false
                if (pager.currentIndex === 1)
                    return win.hudVisible
                return pager.currentIndex !== 2 || pomodoroView.controlsVisible
            }
            activeColor: appTheme.text
            inactiveColor: appTheme.muted
            onPageSelected: function(idx) {
                pager.currentIndex = idx
                win.showHudTemporarily()
            }
            onSettingsRequested: win.openSettings()
        }

        Rectangle {
            anchors.fill: parent
            color: "#000000"
            opacity: Math.max(0.0, Math.min(0.72, app.ambientDim))
            visible: opacity > 0.001
            z: 40
            enabled: false
        }

        SheetDrawer {
            id: settingsDrawer
            anchors.fill: parent
            z: 60
            sheetColor: appTheme.cardTop
            borderColor: appTheme.cardBorder
            handleColor: appTheme.muted
            backdropColor: appTheme.backdrop

            SettingsSheet {
                id: settingsSheet
                anchors.fill: parent
                theme: appTheme
            }
        }

        Rectangle {
            id: linkPrompt
            anchors.fill: parent
            z: 70
            visible: app.pendingLinkHost !== ""
            color: appTheme.backdrop

            MouseArea {
                anchors.fill: parent
            }

            Rectangle {
                anchors.centerIn: parent
                width: Math.min(parent.width - 32, 460)
                height: promptCol.implicitHeight + 48
                radius: 26
                color: appTheme.surfaceElevated
                border.color: appTheme.cardBorder
                border.width: 1

                Column {
                    id: promptCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 24
                    spacing: 16

                    Text {
                        width: parent.width
                        wrapMode: Text.Wrap
                        text: "Подключить планировщик?"
                        color: appTheme.text
                        font.family: appTheme.fontFamily
                        font.pixelSize: 22
                        font.weight: Font.DemiBold
                    }

                    Text {
                        width: parent.width
                        wrapMode: Text.Wrap
                        lineHeight: 1.25
                        text: "План и задачи с этого телефона отправятся на сервер " + app.pendingLinkHost + "."
                        color: appTheme.muted
                        font.family: appTheme.fontFamily
                        font.pixelSize: 17
                    }

                    Row {
                        width: parent.width
                        spacing: 12

                        IconButton {
                            implicitWidth: (parent.width - 12) / 2
                            implicitHeight: 56
                            text: "Отмена"
                            fontFamily: appTheme.fontFamily
                            fill: appTheme.cardBottom
                            iconColor: appTheme.text
                            onClicked: app.dismissPendingLink()
                        }

                        IconButton {
                            implicitWidth: (parent.width - 12) / 2
                            implicitHeight: 56
                            text: "Подключить"
                            fontFamily: appTheme.fontFamily
                            fill: appTheme.accent
                            iconColor: appTheme.onAccent
                            onClicked: app.confirmPendingLink()
                        }
                    }
                }
            }
        }

        ToastBanner {
            id: toast
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: 22
            z: 80
            bgColor: appTheme.surfaceElevated
            borderColor: appTheme.pillBorder
            textColor: appTheme.text
            accentColor: appTheme.accent
            dangerColor: appTheme.danger
            successColor: appTheme.success
            fontFamily: appTheme.fontFamily
        }
    }

    Component.onCompleted: {
        showHudTemporarily()
    }
}
