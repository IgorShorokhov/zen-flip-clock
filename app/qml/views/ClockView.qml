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
        anchors.topMargin: Math.max(18, Math.round(parent.height * 0.032))
        anchors.leftMargin: 24
        anchors.rightMargin: 24
        height: 28
        opacity: (app.showDate || (app.showBattery && app.batteryPercent >= 0)) ? 0.78 : 0.0

        Row {
            anchors.centerIn: parent
            spacing: 10
            visible: (app.showDate && app.dateText !== "") || (app.showBattery && app.batteryPercent >= 0)

            Text {
                visible: app.showDate && app.dateText !== ""
                anchors.verticalCenter: parent.verticalCenter
                text: app.dateText
                color: root.theme.muted
                font.family: root.theme.fontFamily
                font.pixelSize: Math.max(12, Math.min(14, Math.round(Math.min(root.width, root.height) * 0.032)))
                font.weight: Font.Medium
                font.letterSpacing: 0.8
            }

            Row {
                visible: app.showBattery && app.batteryPercent >= 0
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: app.batteryPercent + "%"
                    color: app.batteryPercent <= 15 && !app.batteryCharging ? root.theme.danger : root.theme.muted
                    font.family: root.theme.fontFamily
                    font.pixelSize: Math.max(11, Math.min(13, Math.round(Math.min(root.width, root.height) * 0.029)))
                    font.weight: Font.Medium
                    font.features: ({ "tnum": 1 })
                }

                AmbientIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: app.batteryCharging ? "battery_charging" : "battery"
                    size: 16
                    color: app.batteryCharging
                        ? root.theme.success
                        : (app.batteryPercent <= 15 ? root.theme.danger : root.theme.muted)
                }
            }
        }
    }

    FlipClockFace {
        id: clockFace
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: topBar.bottom
        anchors.bottom: parent.bottom
        anchors.leftMargin: Math.max(20, Math.round(parent.width * 0.06))
        anchors.rightMargin: Math.max(20, Math.round(parent.width * 0.06))
        anchors.topMargin: Math.max(16, Math.round(parent.height * 0.025))
        anchors.bottomMargin: Math.max(58, Math.round(parent.height * 0.095))

        hourText: app.hourText
        minuteText: app.minuteText
        secondText: app.secondText
        ampmText: app.ampmText
        showSeconds: app.showSeconds
        showSecondsCard: true
        offsetX: app.oledOffsetX
        offsetY: app.oledOffsetY
        cardTop: root.theme.cardTop
        cardBottom: root.theme.cardBottom
        cardBorder: root.theme.cardBorder
        textColor: root.theme.text
        seamColor: root.theme.seam
        isDark: root.theme.isDark
        fontFamily: root.theme.digitFontFamily
    }

    Rectangle {
        id: dimPill
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: topBar.bottom
        anchors.topMargin: 10
        width: dimRow.implicitWidth + 24
        height: 30
        radius: 15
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
            spacing: 6

            AmbientIcon {
                anchors.verticalCenter: parent.verticalCenter
                name: app.ambientDim > 0.25 ? "moon" : "sun"
                size: 14
                color: root.theme.accent
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: Math.round((1.0 - app.ambientDim) * 100) + "%"
                color: root.theme.text
                font.family: root.theme.fontFamily
                font.pixelSize: 12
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
        anchors.bottomMargin: 72
        height: 54
        width: quickRow.implicitWidth + 22
        radius: 27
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
            spacing: 6

            Rectangle {
                width: 42
                height: 38
                radius: 19
                color: !app.is24Hour ? root.theme.alpha(root.theme.accent, 0.20) : "transparent"

                Text {
                    anchors.centerIn: parent
                    text: app.is24Hour ? "24" : "12"
                    color: !app.is24Hour ? root.theme.accent : root.theme.text
                    font.family: root.theme.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        app.is24Hour = !app.is24Hour
                        root.userInteracted()
                    }
                }
            }

            Rectangle {
                width: 42
                height: 38
                radius: 19
                color: app.showSeconds ? root.theme.alpha(root.theme.accent, 0.20) : "transparent"

                Text {
                    anchors.centerIn: parent
                    text: "SS"
                    color: app.showSeconds ? root.theme.accent : root.theme.muted
                    font.family: root.theme.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        app.showSeconds = !app.showSeconds
                        root.userInteracted()
                    }
                }
            }

            Rectangle {
                width: 40
                height: 38
                radius: 19
                color: app.flipSoundEnabled ? root.theme.alpha(root.theme.accent, 0.16) : "transparent"

                AmbientIcon {
                    anchors.centerIn: parent
                    name: app.flipSoundEnabled ? "sound_on" : "sound_off"
                    size: 19
                    color: app.flipSoundEnabled ? root.theme.text : root.theme.muted
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        app.flipSoundEnabled = !app.flipSoundEnabled
                        root.userInteracted()
                    }
                }
            }

            Rectangle {
                width: 40
                height: 38
                radius: 19
                color: app.oledShiftEnabled ? root.theme.alpha(root.theme.accent, 0.16) : "transparent"

                AmbientIcon {
                    anchors.centerIn: parent
                    name: "oled"
                    size: 19
                    color: app.oledShiftEnabled ? root.theme.accent : root.theme.muted
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        app.oledShiftEnabled = !app.oledShiftEnabled
                        root.userInteracted()
                    }
                }
            }

            Rectangle {
                width: 1
                height: 22
                anchors.verticalCenter: parent.verticalCenter
                color: root.theme.cardBorder
            }

            Rectangle {
                width: 40
                height: 38
                radius: 19
                color: "transparent"

                AmbientIcon {
                    anchors.centerIn: parent
                    name: "settings"
                    size: 19
                    color: root.theme.text
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        root.quickMenuOpen = false
                        root.settingsRequested()
                    }
                }
            }
        }
    }
}
