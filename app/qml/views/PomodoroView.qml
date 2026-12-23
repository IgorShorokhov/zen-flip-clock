import QtQuick
import "../components"

Item {
    id: root

    required property var theme
    property real shown: 1
    property real insetLeft: 0
    property real insetTop: 0
    property real insetRight: 0
    property real insetBottom: 0
    property bool badge: false
    property bool covered: false
    signal settingsRequested()

    property bool revealed: false

    readonly property bool landscape: width > height
    readonly property bool controlsVisible: !app.pomodoroRunning || revealed
    readonly property color phaseColor: theme.phaseColor(app.pomodoroPhase)
    readonly property string phaseName: {
        if (app.pomodoroPhase === "short_break")
            return "Короткий перерыв"
        if (app.pomodoroPhase === "long_break")
            return "Длинный перерыв"
        return "Фокус"
    }
    readonly property string roundText: app.pomodoroRound + " из " + app.pomodoroRoundsTotal
    readonly property real gap: landscape ? 12 : 16

    function triggerFlip() {
        face.triggerFlip()
    }

    function reveal() {
        revealed = true
        hideTimer.restart()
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
        enabled: !root.covered
        xAxis.enabled: false
        yAxis.enabled: true
        dragThreshold: 22
        onActiveChanged: {
            if (!active && translation.y < -42)
                root.settingsRequested()
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: {
            if (root.controlsVisible && app.pomodoroRunning)
                root.revealed = false
            else
                root.reveal()
        }
    }

    TopBar {
        id: topBar
        visible: !root.landscape
        x: 16
        y: root.insetTop
        width: root.width - 32
        theme: root.theme
        title: root.phaseName
        titleColor: root.phaseColor
        gearVisible: root.shown > 0.5
        badge: root.badge
        onSettingsRequested: root.settingsRequested()

        AppText {
            anchors.verticalCenter: parent ? parent.verticalCenter : undefined
            theme: root.theme
            role: "titleMedium"
            digits: true
            text: root.roundText
            color: root.theme.textOnSurfaceVariant
            transform: Translate { x: 40 * (1 - root.shown) }
        }
    }

    FlipClockFace {
        id: face
        x: root.insetLeft + root.gap
        y: root.landscape ? root.insetTop + 12 : topBar.y + topBar.height
        width: root.width - x - root.insetRight - root.gap
            - (root.landscape ? root.shown * (controls.width + root.gap) : 0)
        height: rounds.y - y - 12
        theme: root.theme
        hourText: app.pomodoroMinuteText
        minuteText: app.pomodoroSecondText
        bottomLabel: root.landscape ? root.phaseName : ""
        sideLabel: root.landscape ? root.roundText : ""
    }

    Row {
        id: rounds
        x: face.x
        y: root.height - root.insetBottom - height - (root.landscape ? 12 : 16 + root.shown * (controls.height + 12))
        width: root.landscape ? root.width - x - root.insetRight - root.gap : root.width - x * 2
        height: 14
        spacing: 6

        Repeater {
            model: Math.max(1, app.pomodoroRoundsTotal)

            WaveProgress {
                required property int index
                readonly property bool current: index === app.pomodoroRound - 1
                width: (rounds.width - rounds.spacing * (app.pomodoroRoundsTotal - 1)) / Math.max(1, app.pomodoroRoundsTotal)
                height: rounds.height
                value: index < app.pomodoroRound - 1 ? 1 : (current ? app.pomodoroProgress : 0)
                wavy: current && app.pomodoroRunning
                tone: current ? root.phaseColor : root.theme.phaseWork
                rest: root.theme.track
            }
        }
    }

    ButtonGroup {
        id: controls
        theme: root.theme
        vertical: root.landscape
        running: app.pomodoroRunning
        accent: root.phaseColor
        accentText: app.pomodoroPhase === "work" ? root.theme.textOnPrimary : root.theme.textOnTone
        thirdIcon: "skip_fill"
        thirdLabel: "Дальше"
        visible: root.shown > 0.01
        enabled: root.controlsVisible
        opacity: root.shown
        width: root.landscape ? 96 : root.width - 32
        height: root.landscape ? face.height : 96
        x: root.landscape ? root.width - root.insetRight - (12 + width) * root.shown : 16
        y: root.landscape ? face.y : root.height - root.insetBottom - (16 + height) * root.shown
        onResetClicked: app.resetPomodoro()
        onPlayClicked: app.togglePomodoro()
        onThirdClicked: {
            app.skipPomodoroPhase()
            if (app.pomodoroRunning)
                root.reveal()
        }
    }
}
