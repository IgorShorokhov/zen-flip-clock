import QtQuick
import "../components"

Item {
    id: root

    required property var theme
    property real insetLeft: 0
    property real insetTop: 0
    property real insetRight: 0
    property real insetBottom: 0
    property bool badge: false
    property bool covered: false
    signal settingsRequested()

    readonly property bool landscape: width > height
    readonly property var laps: app.stopwatchLaps || []
    readonly property bool hasLaps: laps.length > 0
    readonly property real lapsWidth: landscape && hasLaps ? Math.min(224, width * 0.27) : 0
    readonly property real gap: landscape ? 12 : 16

    function triggerFlip() {
        face.triggerFlip()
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

    TopBar {
        id: topBar
        visible: !root.landscape
        x: 16
        y: root.insetTop
        width: root.width - 32
        theme: root.theme
        title: root.hasLaps ? "Круг " + (root.laps.length + 1) : "Секундомер"
        badge: root.badge
        onSettingsRequested: root.settingsRequested()
    }

    FlipClockFace {
        id: face
        x: root.insetLeft + root.gap
        y: root.landscape ? root.insetTop + 12 : topBar.y + topBar.height
        width: root.landscape
            ? controls.x - x - root.gap - (root.lapsWidth > 0 ? root.lapsWidth + root.gap : 0)
            : root.width - x * 2
        height: {
            if (root.landscape)
                return root.height - y - root.insetBottom - 12
            if (root.hasLaps)
                return Math.round(width * 0.64)
            return controls.y - y - 16
        }
        theme: root.theme
        forceHorizontal: root.landscape || root.hasLaps
        hourText: app.stopwatchMinuteText
        minuteText: app.stopwatchSecondText
        sideLabel: "." + app.stopwatchCentiText
        sideLabelColor: app.stopwatchRunning ? root.theme.primary : root.theme.textOnSurfaceVariant
        sideLabelSize: Math.max(14, Math.min(cardW * 0.17, cardH * 0.095))

        MouseArea {
            anchors.fill: parent
            onClicked: app.toggleStopwatch()
            onPressAndHold: app.resetStopwatch()
        }
    }

    ListView {
        id: lapsList
        visible: root.hasLaps
        x: root.landscape ? face.x + face.width + root.gap : 16
        y: root.landscape ? face.y : face.y + face.height + 16
        width: root.landscape ? root.lapsWidth : root.width - 32
        height: root.landscape ? face.height : controls.y - y - 16
        clip: true
        spacing: 2
        model: root.laps.length

        onCountChanged: positionViewAtBeginning()

        delegate: ListRow {
            required property int index
            readonly property var lap: root.laps[root.laps.length - 1 - index] || ({})
            width: lapsList.width
            height: root.landscape ? 60 : 56
            theme: root.theme
            first: index === 0
            last: index === root.laps.length - 1
            title: root.landscape ? "+" + (lap.lapText || "") : "Круг " + (lap.index || "")
            note: root.landscape ? "Круг " + (lap.index || "") : ""

            AppText {
                visible: !root.landscape
                anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                width: 96
                horizontalAlignment: Text.AlignRight
                theme: root.theme
                role: "titleMedium"
                digits: true
                color: root.theme.primary
                text: "+" + (parent && lap.lapText ? lap.lapText : "")
            }

            AppText {
                visible: !root.landscape
                anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                width: 92
                horizontalAlignment: Text.AlignRight
                theme: root.theme
                role: "bodyLarge"
                digits: true
                color: root.theme.textOnSurfaceVariant
                text: lap.totalText || ""
            }
        }
    }

    ButtonGroup {
        id: controls
        theme: root.theme
        vertical: root.landscape
        running: app.stopwatchRunning
        thirdIcon: "flag_fill"
        thirdLabel: "Круг"
        resetEnabled: app.stopwatchElapsedMs > 0 || root.hasLaps
        thirdEnabled: app.stopwatchRunning
        x: root.landscape ? root.width - root.insetRight - 12 - width : 16
        y: root.landscape ? face.y : root.height - root.insetBottom - 16 - height
        width: root.landscape ? 96 : root.width - 32
        height: root.landscape ? face.height : 96
        onResetClicked: app.resetStopwatch()
        onPlayClicked: app.toggleStopwatch()
        onThirdClicked: app.lapStopwatch()
    }
}
