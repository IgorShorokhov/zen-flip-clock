import QtQuick
import "../components"

Item {
    id: root

    required property var theme
    property bool hudVisible: true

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
        : (app.batteryPercent <= 15 ? root.theme.danger : root.theme.muted)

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

    TapHandler {
        onTapped: {
            if (root.quickMenuOpen) {
                root.quickMenuOpen = false
                root.userInteracted()
            } else {
                root.hudToggleRequested()
            }
        }
        onLongPressed: {
            root.quickMenuOpen = !root.quickMenuOpen
            root.userInteracted()
        }
    }

    DragHandler {
        id: verticalDrag
        target: null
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
                var nextDim = Math.max(0.0, Math.min(0.7, root._dimStart + (dy - 14) / 300.0))
                app.ambientDim = nextDim
                root.userInteracted()
            }
        }
    }

    Item {
        id: topBar
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: 24
        anchors.leftMargin: 26
        anchors.rightMargin: 26
        height: 28
        visible: !root.landscape

        Text {
            visible: app.showDate
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: app.dateText
            color: root.theme.muted
            font.family: root.theme.fontFamily
            font.pixelSize: 19
            font.weight: Font.Medium
        }

        Row {
            visible: root.batteryShown
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: app.batteryPercent + "%"
                color: root.batteryColor
                font.family: root.theme.fontFamily
                font.pixelSize: 19
                font.weight: Font.Medium
                font.features: ({ "tnum": 1 })
            }

            AmbientIcon {
                anchors.verticalCenter: parent.verticalCenter
                name: app.batteryCharging ? "battery_charging" : "battery"
                size: 26
                color: root.batteryColor
            }
        }
    }

    FlipClockFace {
        id: clockFace
        anchors.fill: parent
        anchors.leftMargin: root.landscape ? 20 : 16
        anchors.rightMargin: root.landscape ? 20 : 16
        anchors.topMargin: root.landscape ? 18 : 66
        anchors.bottomMargin: root.landscape ? 26 : 70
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
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: root.landscape ? 26 : 70
        width: dimRow.implicitWidth + 36
        height: 48
        radius: 24
        color: root.theme.pillBg
        border.color: root.theme.pillBorder
        border.width: 1
        visible: opacity > 0.01
        opacity: (root._dimDragging || (root.hudVisible && app.ambientDim > 0.03)) ? 0.92 : 0.0

        Behavior on opacity {
            NumberAnimation { duration: 200 }
        }

        Row {
            id: dimRow
            anchors.centerIn: parent
            spacing: 10

            AmbientIcon {
                anchors.verticalCenter: parent.verticalCenter
                name: app.ambientDim > 0.25 ? "moon" : "sun"
                size: 24
                color: root.theme.accent
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: Math.round((1.0 - app.ambientDim) * 100) + "%"
                color: root.theme.text
                font.family: root.theme.fontFamily
                font.pixelSize: 17
                font.weight: Font.Medium
                font.features: ({ "tnum": 1 })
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
        id: quickMenuPill
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.landscape ? 34 : 88
        height: 72
        width: quickRow.implicitWidth + 24
        radius: 36
        color: root.theme.pillBg
        border.color: root.theme.pillBorder
        border.width: 1
        visible: opacity > 0.01
        opacity: root.quickMenuOpen ? 1.0 : 0.0
        scale: root.quickMenuOpen ? 1.0 : 0.92
        z: 20

        Behavior on opacity {
            NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
        }
        Behavior on scale {
            NumberAnimation { duration: 220; easing.type: Easing.OutBack }
        }

        Row {
            id: quickRow
            anchors.centerIn: parent
            spacing: 4

            component QuickButton: IconButton {
                property bool on: false
                implicitWidth: 60
                implicitHeight: 56
                fontFamily: root.theme.fontFamily
                iconColor: on ? root.theme.accent : root.theme.muted
                fill: on ? root.theme.alpha(root.theme.accent, 0.18) : "transparent"
            }

            QuickButton {
                text: app.is24Hour ? "24" : "12"
                label: "24h"
                on: app.is24Hour
                onClicked: {
                    app.is24Hour = !app.is24Hour
                    root.userInteracted()
                }
            }

            QuickButton {
                text: ":00"
                label: "Seconds"
                on: app.showSeconds
                onClicked: {
                    app.showSeconds = !app.showSeconds
                    root.userInteracted()
                }
            }

            QuickButton {
                icon: app.flipSoundEnabled ? "sound_on" : "sound_off"
                label: "Flip Sound"
                on: app.flipSoundEnabled
                onClicked: {
                    app.flipSoundEnabled = !app.flipSoundEnabled
                    root.userInteracted()
                }
            }

            QuickButton {
                icon: "oled"
                label: "OLED Shift"
                on: app.oledShiftEnabled
                onClicked: {
                    app.oledShiftEnabled = !app.oledShiftEnabled
                    root.userInteracted()
                }
            }

            QuickButton {
                icon: "settings"
                label: "Settings"
                iconColor: root.theme.text
                onClicked: {
                    root.quickMenuOpen = false
                    root.settingsRequested()
                }
            }
        }
    }
}
