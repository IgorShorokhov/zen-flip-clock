import QtQuick
import QtQuick.Controls
import "components"
import "views"

ApplicationWindow {
    id: win

    width: 412
    height: 892
    minimumWidth: 320
    minimumHeight: 320
    visible: true
    title: "ZenFlip"
    color: appTheme.bg

    readonly property int pageStopwatch: 0
    readonly property int pageClock: 1
    readonly property int pagePomodoro: 2
    readonly property int pageNow: 3
    readonly property int pageDay: 4
    readonly property int pageTasks: 5
    readonly property int pageChat: 6

    readonly property bool landscape: width > height
    readonly property var safe: app.safeArea
    readonly property real safeTop: safe.top || 0
    readonly property real safeBottom: safe.bottom || 0
    readonly property real safeLeft: safe.left || 0
    readonly property real safeRight: safe.right || 0
    readonly property real barBottom: Math.max(safeBottom, Math.min(24, safe.bar || 0))
    readonly property real navSize: landscape ? 80 + safeLeft : 64 + barBottom
    readonly property real navLeft: landscape ? navSize : 0
    readonly property real navBottom: landscape ? safeBottom : navSize
    readonly property real sheetBottom: Math.max(barBottom, keyboard)
    readonly property bool covered: settingsDrawer.opened || linkPrompt.opened || dayView.editorOpen
    property string shownUpdate: ""
    property real keyboard: safe.keyboard || 0

    Behavior on keyboard {
        NumberAnimation { duration: 220; easing.type: Easing.BezierSpline; easing.bezierCurve: appTheme.emphasized }
    }

    property bool hudVisible: true
    property alias currentViewIndex: pager.currentIndex
    readonly property bool chromeVisible: {
        if (pager.currentIndex === pageClock)
            return hudVisible
        if (pager.currentIndex === pagePomodoro)
            return pomodoroView.controlsVisible
        return true
    }
    property real chrome: chromeVisible ? 1 : 0

    Behavior on chrome {
        NumberAnimation { duration: 380; easing.type: Easing.BezierSpline; easing.bezierCurve: appTheme.emphasized }
    }

    Theme {
        id: appTheme
        sourceTheme: app.theme
    }

    function showHudTemporarily() {
        hudVisible = true
        if (pager.currentIndex === pageClock)
            hudAutoHide.restart()
        else
            hudAutoHide.stop()
    }

    function openSettings(section) {
        var place = section || ""
        if (place === "" && app.updateAvailable && shownUpdate !== app.updateVersion)
            place = "update"
        if (place === "update") {
            shownUpdate = app.updateVersion
            toast.dismiss()
        }
        clockView.closePopups()
        dayView.closePopups()
        settingsSheet.show(place)
        settingsDrawer.open()
    }

    function closeSettings() {
        settingsDrawer.close()
    }

    function goTo(page) {
        pager.currentIndex = page
        showHudTemporarily()
    }

    Timer {
        id: hudAutoHide
        interval: 3500
        onTriggered: {
            if (pager.currentIndex === win.pageClock && !settingsDrawer.opened && !clockView.quickMenuOpen)
                win.hudVisible = false
        }
    }

    Connections {
        target: app

        function onToastRequested(message, kind) {
            toast.show(message, kind)
        }

        function onUpdateFound(version) {
            toast.show("Вышла версия " + version, "info", 12000, "Обновить", function() {
                win.openSettings("update")
                app.installUpdate()
            })
        }

        function onForceFlipRequested() {
            if (pager.currentIndex === win.pageClock)
                clockView.triggerFlip()
            else if (pager.currentIndex === win.pagePomodoro)
                pomodoroView.triggerFlip()
            else if (pager.currentIndex === win.pageStopwatch)
                stopwatchView.triggerFlip()
        }

        function onPomodoroPhaseFinished(phase) {
            toast.show(phase === "work" ? "Фокус закончен, можно отдохнуть" : "Перерыв закончен", "success", 3200)
        }

        function onScreenshotStateChanged(viewIndex, scene) {
            clockView.closePopups()
            dayView.closePopups()
            pager.currentIndex = Math.max(0, Math.min(pager.count - 1, viewIndex))
            if (scene.indexOf("settings") === 0)
                win.openSettings(scene.substring(9))
            else
                win.closeSettings()
            win.showHudTemporarily()
            if (scene === "bare")
                win.hudVisible = false
            if (scene === "editor")
                dayView.openNewBlock()
            if (scene === "quick")
                clockView.quickMenuOpen = true
            if (scene === "toast")
                toast.show("Вышла версия 9.9.9", "info", 600, "Обновить")
        }
    }

    Item {
        id: rootFocus
        anchors.fill: parent
        focus: true

        function goBack() {
            if (app.pendingLinkHost !== "")
                app.dismissPendingLink()
            else if (settingsDrawer.opened)
                settingsDrawer.close()
            else if (dayView.editorOpen)
                dayView.closePopups()
            else if (clockView.quickMenuOpen)
                clockView.closePopups()
            else if (pager.currentIndex !== win.pageClock)
                win.goTo(win.pageClock)
            else
                return false
            return true
        }

        Keys.onPressed: function(event) {
            var textEditing = win.activeFocusItem !== null
                && (win.activeFocusItem instanceof TextInput || win.activeFocusItem instanceof TextEdit)

            if (event.key === Qt.Key_Escape || event.key === Qt.Key_Back) {
                event.accepted = goBack()
                return
            }

            if (textEditing)
                return

            if (event.key === Qt.Key_Left) {
                if (pager.currentIndex > 0)
                    win.goTo(pager.currentIndex - 1)
                event.accepted = true
            } else if (event.key === Qt.Key_Right) {
                if (pager.currentIndex < pager.count - 1)
                    win.goTo(pager.currentIndex + 1)
                event.accepted = true
            } else if (event.key === Qt.Key_Space) {
                if (pager.currentIndex === win.pagePomodoro) {
                    app.togglePomodoro()
                    event.accepted = true
                } else if (pager.currentIndex === win.pageStopwatch) {
                    app.toggleStopwatch()
                    event.accepted = true
                }
            } else if (event.key === Qt.Key_R) {
                if (pager.currentIndex === win.pagePomodoro) {
                    app.resetPomodoro()
                    event.accepted = true
                } else if (pager.currentIndex === win.pageStopwatch) {
                    app.resetStopwatch()
                    event.accepted = true
                }
            } else if (event.key === Qt.Key_L) {
                if (pager.currentIndex === win.pageStopwatch) {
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
            currentIndex: win.pageClock
            interactive: !win.covered
            clip: true

            onCurrentIndexChanged: {
                clockView.closePopups()
                if (currentIndex !== win.pageDay)
                    dayView.closePopups()
                else
                    Qt.callLater(dayView.showNow)
                win.showHudTemporarily()
            }

            StopwatchView {
                id: stopwatchView
                theme: appTheme
                covered: win.covered
                insetLeft: win.navLeft
                insetTop: win.safeTop
                insetRight: win.safeRight
                insetBottom: win.navBottom
                badge: app.updateAvailable
                onSettingsRequested: win.openSettings()
            }

            ClockView {
                id: clockView
                theme: appTheme
                covered: win.covered
                chrome: win.chrome
                insetLeft: win.landscape ? Math.max(win.safeLeft, win.navLeft * win.chrome) : 0
                insetTop: win.safeTop
                insetRight: win.safeRight
                insetBottom: win.landscape ? win.safeBottom : Math.max(win.safeBottom, win.navBottom * win.chrome)
                hudVisible: win.hudVisible
                badge: app.updateAvailable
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
                covered: win.covered
                shown: win.pagePomodoro === pager.currentIndex ? win.chrome : (controlsVisible ? 1 : 0)
                insetLeft: win.landscape ? Math.max(win.safeLeft, win.navLeft * shown) : 0
                insetTop: win.safeTop
                insetRight: win.safeRight
                insetBottom: win.landscape ? win.safeBottom : Math.max(win.safeBottom, win.navBottom * shown)
                badge: app.updateAvailable
                onSettingsRequested: win.openSettings()
            }

            NowView {
                theme: appTheme
                covered: win.covered
                insetLeft: win.navLeft
                insetTop: win.safeTop
                insetRight: win.safeRight
                insetBottom: win.navBottom
                badge: app.updateAvailable
                onSettingsRequested: win.openSettings()
                onTabPicked: function(index) { win.goTo(win.pageNow + index) }
                onBlockRequested: {
                    app.setSelectedDate(dayView.todayIso)
                    win.goTo(win.pageDay)
                    dayView.openNewBlock()
                }
            }

            DayView {
                id: dayView
                theme: appTheme
                insetLeft: win.navLeft
                insetTop: win.safeTop
                insetRight: win.safeRight
                insetBottom: win.navBottom
                badge: app.updateAvailable
                onSettingsRequested: win.openSettings()
                sheetHost: rootFocus
                sheetSafeBottom: win.sheetBottom
                sheetSafeSide: Math.max(win.safeLeft, win.safeRight)
                onTabPicked: function(index) { win.goTo(win.pageNow + index) }
            }

            TasksView {
                theme: appTheme
                insetLeft: win.navLeft
                insetTop: win.safeTop
                insetRight: win.safeRight
                insetBottom: Math.max(win.navBottom, win.keyboard)
                badge: app.updateAvailable
                onSettingsRequested: win.openSettings()
                onTabPicked: function(index) { win.goTo(win.pageNow + index) }
            }

            ChatView {
                theme: appTheme
                insetLeft: win.navLeft
                insetTop: win.safeTop
                insetRight: win.safeRight
                insetBottom: Math.max(win.navBottom, win.keyboard)
                badge: app.updateAvailable
                onSettingsRequested: function(section) { win.openSettings(section) }
            }
        }

        NavBar {
            id: nav
            theme: appTheme
            rail: win.landscape
            safeStart: win.landscape ? win.safeLeft : 0
            safeEnd: win.landscape ? 0 : win.barBottom
            badge: app.updateAvailable
            width: win.landscape ? win.navSize : parent.width
            height: win.landscape ? parent.height : win.navSize
            x: win.landscape ? -width * (1 - win.chrome) : 0
            y: win.landscape ? 0 : parent.height - height * win.chrome
            visible: win.chrome > 0.01
            z: 30
            currentIndex: pager.currentIndex >= win.pageChat ? 4 : Math.min(3, pager.currentIndex)
            onPicked: function(index) {
                if (index === 4)
                    win.goTo(win.pageChat)
                else if (index < 3 || pager.currentIndex < win.pageNow || pager.currentIndex > win.pageTasks)
                    win.goTo(index)
                else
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
            theme: appTheme
            safeTop: win.safeTop
            safeBottom: win.sheetBottom
            safeSide: Math.max(win.safeLeft, win.safeRight)
            maxSheetWidth: win.landscape ? 1040 : 640

            SettingsSheet {
                id: settingsSheet
                anchors.fill: parent
                theme: appTheme
            }
        }

        SheetDrawer {
            id: linkPrompt
            anchors.fill: parent
            z: 70
            theme: appTheme
            safeBottom: win.sheetBottom
            safeSide: Math.max(win.safeLeft, win.safeRight)
            fitContent: true
            contentHeight: promptCol.implicitHeight + 32
            opened: app.pendingLinkHost !== ""

            property string host: ""

            onOpenedChanged: {
                if (opened)
                    host = app.pendingLinkHost
                else if (app.pendingLinkHost !== "")
                    app.dismissPendingLink()
            }

            Connections {
                target: app
                function onLinkChanged() {
                    linkPrompt.opened = app.pendingLinkHost !== ""
                }
            }

            Column {
                id: promptCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 24
                anchors.topMargin: 8
                spacing: 16

                AppText {
                    width: parent.width
                    theme: appTheme
                    role: "headlineSmall"
                    wrapMode: Text.Wrap
                    text: "Подключить планировщик?"
                }

                AppText {
                    width: parent.width
                    theme: appTheme
                    role: "bodyLarge"
                    wrapMode: Text.Wrap
                    color: appTheme.textOnSurfaceVariant
                    text: "План и задачи с этого телефона отправятся на сервер " + linkPrompt.host + "."
                }

                Row {
                    anchors.right: parent.right
                    spacing: 8

                    AppButton {
                        theme: appTheme
                        kind: "text"
                        height: 56
                        text: "Отмена"
                        onClicked: app.dismissPendingLink()
                    }

                    AppButton {
                        theme: appTheme
                        kind: "filled"
                        height: 56
                        text: "Подключить"
                        onClicked: app.confirmPendingLink()
                    }
                }
            }
        }

        ToastBanner {
            id: toast
            theme: appTheme
            readonly property bool overSheet: settingsDrawer.opened || dayView.editorOpen
            readonly property real leftEdge: overSheet ? 0 : win.navLeft * win.chrome
            readonly property real lift: {
                if (overSheet)
                    return win.sheetBottom
                var page = pager.currentIndex
                if (win.landscape)
                    return Math.max(win.safeBottom, win.keyboard) + (page === win.pageChat ? 68 : 0)
                var base = Math.max(win.safeBottom, win.navBottom * win.chrome, win.keyboard)
                if (page === win.pageStopwatch)
                    return base + 112
                if (page === win.pagePomodoro)
                    return base + 112 * win.chrome
                return base + (page === win.pageDay || page === win.pageTasks || page === win.pageChat ? 72 : 0)
            }
            maxWidth: Math.min(560, parent.width - leftEdge - win.safeRight - 32)
            x: leftEdge + (parent.width - leftEdge - width) / 2
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 16 + lift
            z: 80
        }
    }

    onClosing: function(close) {
        if (Qt.platform.os === "android" && rootFocus.goBack())
            close.accepted = false
    }

    Component.onCompleted: showHudTemporarily()
}
