import QtQuick
import "../components"

Item {
    id: root

    required property var theme
    property real chrome: 1
    property real insetLeft: 0
    property real insetTop: 0
    property real insetRight: 0
    property real insetBottom: 0
    property bool hudVisible: true
    property bool badge: false
    property bool covered: false

    signal hudToggleRequested()
    signal settingsRequested()
    signal userInteracted()

    property bool quickMenuOpen: false
    property real _dimStart: 0.0
    property bool _dimDragging: false

    readonly property bool landscape: width > height
    readonly property bool batteryShown: app.showBattery && app.batteryPercent >= 0
    readonly property color batteryColor: app.batteryCharging
        ? root.theme.success
        : (app.batteryPercent <= 15 ? root.theme.error : root.theme.textOnSurfaceVariant)
    readonly property bool headerUsed: !landscape && (app.showDate || batteryShown || chrome > 0)

    function triggerFlip() {
        clockFace.triggerFlip()
    }

    function closePopups() {
        quickMenuOpen = false
    }

    Rectangle {
        anchors.fill: parent
        color: root.theme.bg
    }

    MouseArea {
        anchors.fill: parent
        onClicked: {
            if (root.quickMenuOpen) {
                root.quickMenuOpen = false
                root.userInteracted()
            } else {
                root.hudToggleRequested()
            }
        }
        onPressAndHold: {
            root.quickMenuOpen = !root.quickMenuOpen
            root.userInteracted()
        }
    }

    DragHandler {
        target: null
        enabled: !root.covered
        xAxis.enabled: false
        yAxis.enabled: true
        dragThreshold: 18

        onActiveChanged: {
            if (active) {
                root._dimStart = app.ambientDim
                root._dimDragging = false
            } else {
                if (translation.y < -36 && !root._dimDragging)
                    root.settingsRequested()
                root._dimDragging = false
            }
        }

        onTranslationChanged: {
            if (!active)
                return
            var dy = translation.y
            if (dy > 14 || root._dimDragging) {
                root._dimDragging = true
                app.ambientDim = Math.max(0.0, Math.min(0.7, root._dimStart + (dy - 14) / 300.0))
                root.userInteracted()
            }
        }
    }

    TopBar {
        id: topBar
        x: 16
        y: root.insetTop
        width: root.width - 32
        visible: !root.landscape
        theme: root.theme
        title: app.showDate ? app.dateText : ""
        gearVisible: root.chrome > 0.5
        badge: root.badge
        onSettingsRequested: root.settingsRequested()

        Row {
            visible: root.batteryShown
            anchors.verticalCenter: parent ? parent.verticalCenter : undefined
            spacing: 4
            transform: Translate { x: 40 * (1 - root.chrome) }

            AmbientIcon {
                anchors.verticalCenter: parent.verticalCenter
                name: app.batteryCharging ? "battery_charging" : "battery"
                size: 20
                color: root.batteryColor
            }

            AppText {
                anchors.verticalCenter: parent.verticalCenter
                theme: root.theme
                role: "titleMedium"
                digits: true
                text: app.batteryPercent + "%"
                color: root.batteryColor
            }
        }
    }

    FlipClockFace {
        id: clockFace
        x: root.insetLeft + (root.landscape ? 12 : 16)
        y: root.landscape ? 12 + root.insetTop : root.insetTop + (root.headerUsed ? 56 : 16)
        width: root.width - x - root.insetRight - (root.landscape ? 12 : 16)
        height: root.height - y - root.insetBottom - (root.landscape ? 12 : 16)
        theme: root.theme
        hourText: app.hourText
        minuteText: app.minuteText
        secondText: app.secondText
        showSeconds: app.showSeconds
        offsetX: app.oledOffsetX
        offsetY: app.oledOffsetY
        topLabel: app.ampmText
        bottomLabel: root.landscape && app.showDate ? app.dateText : ""
        sideLabel: root.landscape && root.batteryShown ? app.batteryPercent + "%" : ""
        sideLabelColor: root.batteryColor
    }

    Rectangle {
        id: dimPill
        x: root.insetLeft + (root.width - root.insetLeft - width) / 2
        y: root.insetTop + (root.landscape ? 24 : 72)
        width: dimRow.implicitWidth + 32
        height: 48
        radius: 24
        color: root.theme.containerHighest
        visible: opacity > 0.01
        opacity: root._dimDragging || (root.hudVisible && app.ambientDim > 0.03) ? 1 : 0

        Behavior on opacity {
            NumberAnimation { duration: 200 }
        }

        Row {
            id: dimRow
            anchors.centerIn: parent
            spacing: 8

            AmbientIcon {
                anchors.verticalCenter: parent.verticalCenter
                name: app.ambientDim > 0.25 ? "moon" : "sun"
                size: 24
                color: root.theme.primary
            }

            AppText {
                anchors.verticalCenter: parent.verticalCenter
                theme: root.theme
                role: "titleMedium"
                digits: true
                text: "Яркость " + Math.round((1.0 - app.ambientDim) * 100) + "%"
            }
        }

        MouseArea {
            anchors.fill: parent
            onClicked: {
                app.ambientDim = 0.0
                root.userInteracted()
            }
        }
    }

    Rectangle {
        id: quickMenu
        x: root.insetLeft + (root.width - root.insetLeft - width) / 2
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.insetBottom + 24
        height: 64
        width: quickRow.implicitWidth + 16
        radius: 32
        color: root.theme.containerHighest
        visible: opacity > 0.01
        opacity: root.quickMenuOpen ? 1 : 0
        scale: root.quickMenuOpen ? 1 : 0.86
        transformOrigin: Item.Bottom
        z: 20

        Behavior on opacity {
            NumberAnimation { duration: 160 }
        }
        Behavior on scale {
            NumberAnimation { duration: 340; easing.type: Easing.BezierSpline; easing.bezierCurve: root.theme.spatialFast }
        }

        component QuickButton: AppButton {
            property bool on: false
            theme: root.theme
            width: 56
            height: 48
            sidePadding: 0
            role: "titleMedium"
            restRadius: on ? 16 : 24
            container: on ? root.theme.primary : "transparent"
            content: on ? root.theme.textOnPrimary : root.theme.textOnSurfaceVariant
        }

        Row {
            id: quickRow
            anchors.centerIn: parent
            spacing: 4

            QuickButton {
                text: app.is24Hour ? "24" : "12"
                label: "Формат 24 часа"
                on: app.is24Hour
                onClicked: {
                    app.is24Hour = !app.is24Hour
                    root.userInteracted()
                }
            }

            QuickButton {
                text: ":00"
                label: "Секунды"
                on: app.showSeconds
                onClicked: {
                    app.showSeconds = !app.showSeconds
                    root.userInteracted()
                }
            }

            QuickButton {
                icon: app.flipSoundEnabled ? "sound_on" : "sound_off"
                label: "Звук перелистывания"
                on: app.flipSoundEnabled
                onClicked: {
                    app.flipSoundEnabled = !app.flipSoundEnabled
                    root.userInteracted()
                }
            }

            QuickButton {
                icon: "settings"
                label: "Настройки"
                onClicked: {
                    root.quickMenuOpen = false
                    root.settingsRequested()
                }
            }
        }
    }
}
