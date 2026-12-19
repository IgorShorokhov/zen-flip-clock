import QtQuick
import QtQuick.Controls
import "../components"

Item {
    id: root

    required property var theme
    property bool addCalOpen: false
    property string selectedCalColor: "#8EA4FF"

    readonly property var calColors: ["#8EA4FF", "#7EC8B5", "#E5B567", "#D46A6A", "#B392D4", "#82C28F"]
    readonly property var pomoPresets: [
        { label: "25/5", work: 25, shortB: 5, longB: 15, rounds: 4 },
        { label: "50/10", work: 50, shortB: 10, longB: 20, rounds: 2 },
        { label: "15/3", work: 15, shortB: 3, longB: 10, rounds: 4 },
        { label: "30/5", work: 30, shortB: 5, longB: 15, rounds: 3 }
    ]

    function syncApiFields() {
        apiUrlField.text = app.apiBaseUrl || ""
    }

    function commitPomodoro(w, sb, lb, r) {
        app.setPomodoroDurations(
            Math.max(1, Math.min(180, w)),
            Math.max(1, Math.min(60, sb)),
            Math.max(1, Math.min(90, lb)),
            Math.max(1, Math.min(12, r))
        )
    }

    Component.onCompleted: syncApiFields()

    component SectionHeader: Row {
        property string iconName: ""
        property string titleText: ""
        spacing: 8
        bottomPadding: 2

        AmbientIcon {
            anchors.verticalCenter: parent.verticalCenter
            name: iconName
            size: 15
            color: root.theme.accent
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: titleText
            color: root.theme.muted
            font.family: root.theme.fontFamily
            font.pixelSize: 11
            font.weight: Font.DemiBold
            font.letterSpacing: 1.0
        }
    }

    component ToggleRow: Rectangle {
        property string labelText: ""
        property bool checked: false
        signal toggled()

        width: parent.width
        height: 44
        radius: 12
        color: root.theme.cardBottom
        border.color: root.theme.cardBorder
        border.width: 1

        Text {
            anchors.left: parent.left
            anchors.leftMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            text: labelText
            color: root.theme.text
            font.family: root.theme.fontFamily
            font.pixelSize: 13
            font.weight: Font.Medium
        }

        Rectangle {
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            width: 42
            height: 24
            radius: 12
            color: checked ? root.theme.accent : root.theme.cardTop
            border.color: checked ? root.theme.accent : root.theme.cardBorder
            border.width: 1

            Behavior on color {
                ColorAnimation { duration: 160 }
            }

            Rectangle {
                y: 3
                x: checked ? 21 : 3
                width: 18
                height: 18
                radius: 9
                color: checked ? (root.theme.isDark ? "#0A0A0D" : "#FFFFFF") : root.theme.muted

                Behavior on x {
                    NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            onClicked: toggled()
        }
    }

    component StepperRow: Rectangle {
        property string labelText: ""
        property int value: 25
        signal stepped(int delta)

        width: parent.width
        height: 42
        radius: 12
        color: root.theme.cardBottom
        border.color: root.theme.cardBorder
        border.width: 1

        Text {
            anchors.left: parent.left
            anchors.leftMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            text: labelText
            color: root.theme.text
            font.family: root.theme.fontFamily
            font.pixelSize: 13
            font.weight: Font.Medium
        }

        Row {
            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

            Rectangle {
                width: 28
                height: 28
                radius: 14
                color: root.theme.cardTop
                border.color: root.theme.cardBorder
                border.width: 1

                Text {
                    anchors.centerIn: parent
                    text: "-"
                    color: root.theme.text
                    font.pixelSize: 15
                    font.weight: Font.Medium
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: stepped(-1)
                }
            }

            Text {
                width: 32
                anchors.verticalCenter: parent.verticalCenter
                horizontalAlignment: Text.AlignHCenter
                text: String(value)
                color: root.theme.text
                font.family: root.theme.monoFamily
                font.pixelSize: 13
                font.weight: Font.DemiBold
                font.features: ({ "tnum": 1 })
            }

            Rectangle {
                width: 28
                height: 28
                radius: 14
                color: root.theme.cardTop
                border.color: root.theme.cardBorder
                border.width: 1

                Text {
                    anchors.centerIn: parent
                    text: "+"
                    color: root.theme.text
                    font.pixelSize: 15
                    font.weight: Font.Medium
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: stepped(1)
                }
            }
        }
    }

    Flickable {
        id: scroll
        anchors.fill: parent
        contentWidth: width
        contentHeight: col.implicitHeight + 32
        clip: true
        boundsBehavior: Flickable.DragAndOvershootBounds

        Column {
            id: col
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: 20
            anchors.rightMargin: 20
            anchors.topMargin: 8
            spacing: 18

            Column {
                width: parent.width
                spacing: 10

                SectionHeader {
                    iconName: "palette"
                    titleText: "THEME"
                }

                Grid {
                    width: parent.width
                    columns: 4
                    spacing: 10

                    Repeater {
                        model: app.availableThemes

                        Rectangle {
                            required property var modelData
                            readonly property bool active: app.themeId === modelData.id
                            width: Math.floor((col.width - 30) / 4)
                            height: 76
                            radius: 14
                            color: modelData.bg || "#000000"
                            border.color: active ? (modelData.accent || root.theme.accent) : (modelData.cardBorder || "#23232A")
                            border.width: active ? 2 : 1

                            Column {
                                anchors.centerIn: parent
                                spacing: 6

                                Rectangle {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: 34
                                    height: 36
                                    radius: 7
                                    color: modelData.cardTop || "#141418"
                                    border.color: modelData.cardBorder || "#23232A"
                                    border.width: 1
                                    clip: true

                                    Rectangle {
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.bottom: parent.bottom
                                        height: parent.height / 2
                                        color: modelData.cardBottom || "#0B0B0E"
                                    }

                                    Text {
                                        anchors.centerIn: parent
                                        text: "9"
                                        color: modelData.text || "#EAEAE8"
                                        font.family: root.theme.digitFontFamily
                                        font.pixelSize: 25
                                        font.weight: Font.DemiBold
                                    }

                                    Rectangle {
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        height: 1
                                        color: modelData.bg || "#000000"
                                    }
                                }

                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: modelData.name || modelData.id
                                    color: modelData.muted || "#787882"
                                    font.family: root.theme.fontFamily
                                    font.pixelSize: 10
                                    font.weight: active ? Font.DemiBold : Font.Medium
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                onClicked: app.setTheme(modelData.id)
                            }
                        }
                    }
                }
            }

            Column {
                width: parent.width
                spacing: 8

                SectionHeader {
                    iconName: "clock"
                    titleText: "CLOCK"
                }

                ToggleRow {
                    labelText: "24h"
                    checked: app.is24Hour
                    onToggled: app.is24Hour = !app.is24Hour
                }

                ToggleRow {
                    labelText: "Seconds"
                    checked: app.showSeconds
                    onToggled: app.showSeconds = !app.showSeconds
                }

                ToggleRow {
                    labelText: "Date"
                    checked: app.showDate
                    onToggled: app.showDate = !app.showDate
                }

                ToggleRow {
                    labelText: "Battery"
                    checked: app.showBattery
                    onToggled: app.showBattery = !app.showBattery
                }

                ToggleRow {
                    labelText: "OLED Shift"
                    checked: app.oledShiftEnabled
                    onToggled: app.oledShiftEnabled = !app.oledShiftEnabled
                }

                ToggleRow {
                    labelText: "Keep Awake"
                    checked: app.keepScreenOn
                    onToggled: app.keepScreenOn = !app.keepScreenOn
                }

                Rectangle {
                    width: parent.width
                    height: 50
                    radius: 12
                    color: root.theme.cardBottom
                    border.color: root.theme.cardBorder
                    border.width: 1

                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        spacing: 10

                        AmbientIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: "moon"
                            size: 16
                            color: root.theme.muted
                        }

                        Slider {
                            id: dimSlider
                            width: parent.width - 52
                            anchors.verticalCenter: parent.verticalCenter
                            from: 0.0
                            to: 0.7
                            value: 0.7 - app.ambientDim
                            onMoved: app.ambientDim = Math.max(0.0, Math.min(0.7, 0.7 - value))

                            background: Rectangle {
                                x: dimSlider.leftPadding
                                y: dimSlider.topPadding + dimSlider.availableHeight / 2 - height / 2
                                implicitWidth: 160
                                implicitHeight: 4
                                width: dimSlider.availableWidth
                                height: implicitHeight
                                radius: 2
                                color: root.theme.cardTop

                                Rectangle {
                                    width: dimSlider.visualPosition * parent.width
                                    height: parent.height
                                    radius: 2
                                    color: root.theme.accent
                                }
                            }

                            handle: Rectangle {
                                x: dimSlider.leftPadding + dimSlider.visualPosition * (dimSlider.availableWidth - width)
                                y: dimSlider.topPadding + dimSlider.availableHeight / 2 - height / 2
                                width: 18
                                height: 18
                                radius: 9
                                color: root.theme.text
                                border.color: root.theme.accent
                                border.width: 2
                            }
                        }

                        AmbientIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: "sun"
                            size: 16
                            color: root.theme.muted
                        }
                    }
                }
            }

            Column {
                width: parent.width
                spacing: 8

                SectionHeader {
                    iconName: "sound_on"
                    titleText: "AUDIO"
                }

                ToggleRow {
                    labelText: "Flip Sound"
                    checked: app.flipSoundEnabled
                    onToggled: app.flipSoundEnabled = !app.flipSoundEnabled
                }

                ToggleRow {
                    labelText: "Hour Chime"
                    checked: app.chimeEnabled
                    onToggled: app.chimeEnabled = !app.chimeEnabled
                }

                Row {
                    spacing: 10

                    Rectangle {
                        height: 36
                        width: 78
                        radius: 18
                        color: root.theme.cardBottom
                        border.color: root.theme.cardBorder
                        border.width: 1

                        Row {
                            anchors.centerIn: parent
                            spacing: 6

                            AmbientIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                name: "play"
                                size: 13
                                color: root.theme.accent
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Flip"
                                color: root.theme.text
                                font.family: root.theme.fontFamily
                                font.pixelSize: 12
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: app.playFlipSound()
                        }
                    }

                    Rectangle {
                        height: 36
                        width: 86
                        radius: 18
                        color: root.theme.cardBottom
                        border.color: root.theme.cardBorder
                        border.width: 1

                        Row {
                            anchors.centerIn: parent
                            spacing: 6

                            AmbientIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                name: "bell"
                                size: 13
                                color: root.theme.accent
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Chime"
                                color: root.theme.text
                                font.family: root.theme.fontFamily
                                font.pixelSize: 12
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: app.playChime()
                        }
                    }
                }
            }

            Column {
                width: parent.width
                spacing: 8

                SectionHeader {
                    iconName: "pomodoro"
                    titleText: "POMODORO"
                }

                Row {
                    width: parent.width
                    spacing: 8

                    Repeater {
                        model: root.pomoPresets

                        Rectangle {
                            required property var modelData
                            readonly property bool active: app.pomodoroWorkMin === modelData.work
                                && app.pomodoroShortBreakMin === modelData.shortB
                            width: Math.floor((col.width - 24) / 4)
                            height: 34
                            radius: 17
                            color: active ? root.theme.alpha(root.theme.accent, 0.22) : root.theme.cardBottom
                            border.color: active ? root.theme.accent : root.theme.cardBorder
                            border.width: 1

                            Text {
                                anchors.centerIn: parent
                                text: modelData.label
                                color: active ? root.theme.accent : root.theme.text
                                font.family: root.theme.monoFamily
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                            }

                            MouseArea {
                                anchors.fill: parent
                                onClicked: root.commitPomodoro(modelData.work, modelData.shortB, modelData.longB, modelData.rounds)
                            }
                        }
                    }
                }

                StepperRow {
                    labelText: "Focus"
                    value: app.pomodoroWorkMin
                    onStepped: function(d) {
                        root.commitPomodoro(app.pomodoroWorkMin + d * 5, app.pomodoroShortBreakMin, app.pomodoroLongBreakMin, app.pomodoroRoundsTotal)
                    }
                }

                StepperRow {
                    labelText: "Short Break"
                    value: app.pomodoroShortBreakMin
                    onStepped: function(d) {
                        root.commitPomodoro(app.pomodoroWorkMin, app.pomodoroShortBreakMin + d, app.pomodoroLongBreakMin, app.pomodoroRoundsTotal)
                    }
                }

                StepperRow {
                    labelText: "Long Break"
                    value: app.pomodoroLongBreakMin
                    onStepped: function(d) {
                        root.commitPomodoro(app.pomodoroWorkMin, app.pomodoroShortBreakMin, app.pomodoroLongBreakMin + d * 5, app.pomodoroRoundsTotal)
                    }
                }

                StepperRow {
                    labelText: "Rounds"
                    value: app.pomodoroRoundsTotal
                    onStepped: function(d) {
                        root.commitPomodoro(app.pomodoroWorkMin, app.pomodoroShortBreakMin, app.pomodoroLongBreakMin, app.pomodoroRoundsTotal + d)
                    }
                }
            }

            Column {
                width: parent.width
                spacing: 8

                Item {
                    width: parent.width
                    height: 28

                    SectionHeader {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        iconName: "calendar"
                        titleText: "ICS CALENDARS"
                    }

                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6

                        Rectangle {
                            width: 28
                            height: 28
                            radius: 14
                            color: root.theme.cardBottom
                            border.color: root.theme.cardBorder
                            border.width: 1

                            AmbientIcon {
                                anchors.centerIn: parent
                                name: "sync"
                                size: 14
                                color: app.syncingCalendars ? root.theme.accent : root.theme.muted

                                RotationAnimation on rotation {
                                    from: 0
                                    to: 360
                                    duration: 950
                                    loops: Animation.Infinite
                                    running: app.syncingCalendars
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                onClicked: app.syncCalendars()
                            }
                        }

                        Rectangle {
                            width: 28
                            height: 28
                            radius: 14
                            color: root.addCalOpen ? root.theme.alpha(root.theme.accent, 0.22) : root.theme.cardBottom
                            border.color: root.addCalOpen ? root.theme.accent : root.theme.cardBorder
                            border.width: 1

                            AmbientIcon {
                                anchors.centerIn: parent
                                name: root.addCalOpen ? "close" : "plus"
                                size: 14
                                color: root.addCalOpen ? root.theme.accent : root.theme.text
                            }

                            MouseArea {
                                anchors.fill: parent
                                onClicked: root.addCalOpen = !root.addCalOpen
                            }
                        }
                    }
                }

                Rectangle {
                    visible: root.addCalOpen
                    width: parent.width
                    height: addCalCol.implicitHeight + 24
                    radius: 14
                    color: root.theme.cardBottom
                    border.color: root.theme.cardBorder
                    border.width: 1

                    Column {
                        id: addCalCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 12
                        spacing: 8

                        TextField {
                            id: calNameInput
                            width: parent.width
                            height: 36
                            placeholderText: "Name"
                            placeholderTextColor: root.theme.muted
                            color: root.theme.text
                            font.family: root.theme.fontFamily
                            font.pixelSize: 13
                            leftPadding: 12
                            background: Rectangle {
                                radius: 10
                                color: root.theme.cardTop
                                border.color: root.theme.cardBorder
                                border.width: 1
                            }
                        }

                        TextField {
                            id: calUrlInput
                            width: parent.width
                            height: 36
                            placeholderText: "https://.../calendar.ics"
                            placeholderTextColor: root.theme.muted
                            color: root.theme.text
                            font.family: root.theme.monoFamily
                            font.pixelSize: 12
                            leftPadding: 12
                            background: Rectangle {
                                radius: 10
                                color: root.theme.cardTop
                                border.color: root.theme.cardBorder
                                border.width: 1
                            }
                        }

                        Item {
                            width: parent.width
                            height: 30

                            Row {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 8

                                Repeater {
                                    model: root.calColors

                                    Rectangle {
                                        required property string modelData
                                        width: 24
                                        height: 24
                                        radius: 12
                                        anchors.verticalCenter: parent.verticalCenter
                                        color: modelData
                                        border.color: root.selectedCalColor === modelData ? root.theme.text : "transparent"
                                        border.width: 2

                                        MouseArea {
                                            anchors.fill: parent
                                            onClicked: root.selectedCalColor = modelData
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                width: 42
                                height: 30
                                radius: 15
                                color: (calNameInput.text.trim() !== "" && calUrlInput.text.trim() !== "")
                                    ? root.theme.accent
                                    : root.theme.cardTop

                                AmbientIcon {
                                    anchors.centerIn: parent
                                    name: "check"
                                    size: 15
                                    color: (calNameInput.text.trim() !== "" && calUrlInput.text.trim() !== "")
                                        ? (root.theme.isDark ? "#0A0A0D" : "#FFFFFF")
                                        : root.theme.muted
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    enabled: calNameInput.text.trim() !== "" && calUrlInput.text.trim() !== ""
                                    onClicked: {
                                        app.addCalendar(calNameInput.text.trim(), calUrlInput.text.trim(), root.selectedCalColor)
                                        calNameInput.text = ""
                                        calUrlInput.text = ""
                                        root.addCalOpen = false
                                    }
                                }
                            }
                        }
                    }
                }

                Repeater {
                    model: app.calendars

                    Rectangle {
                        required property var modelData
                        width: col.width
                        height: 48
                        radius: 12
                        color: root.theme.cardBottom
                        border.color: modelData.lastError ? root.theme.alpha(root.theme.danger, 0.45) : root.theme.cardBorder
                        border.width: 1

                        Rectangle {
                            id: calDot
                            anchors.left: parent.left
                            anchors.leftMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            width: 10
                            height: 10
                            radius: 5
                            color: modelData.color || root.theme.accent
                            opacity: modelData.enabled ? 1.0 : 0.35
                        }

                        Column {
                            anchors.left: calDot.right
                            anchors.right: calActions.left
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: 10
                            anchors.rightMargin: 8

                            Text {
                                width: parent.width
                                text: modelData.name || "Calendar"
                                color: modelData.enabled ? root.theme.text : root.theme.muted
                                font.family: root.theme.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.Medium
                                elide: Text.ElideRight
                            }

                            Text {
                                width: parent.width
                                text: modelData.lastError ? modelData.lastError : ((modelData.eventCount || 0) + " events")
                                color: modelData.lastError ? root.theme.danger : root.theme.muted
                                font.family: root.theme.fontFamily
                                font.pixelSize: 10
                                elide: Text.ElideRight
                            }
                        }

                        Row {
                            id: calActions
                            anchors.right: parent.right
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 6

                            Rectangle {
                                width: 32
                                height: 22
                                radius: 11
                                color: modelData.enabled ? root.theme.accent : root.theme.cardTop

                                Rectangle {
                                    y: 3
                                    x: modelData.enabled ? 14 : 3
                                    width: 16
                                    height: 16
                                    radius: 8
                                    color: modelData.enabled ? (root.theme.isDark ? "#0A0A0D" : "#FFFFFF") : root.theme.muted
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    onClicked: app.toggleCalendar(modelData.id)
                                }
                            }

                            Rectangle {
                                width: 28
                                height: 28
                                radius: 14
                                color: "transparent"

                                AmbientIcon {
                                    anchors.centerIn: parent
                                    name: "trash"
                                    size: 14
                                    color: root.theme.muted
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    onClicked: app.removeCalendar(modelData.id)
                                }
                            }
                        }
                    }
                }
            }

            Column {
                width: parent.width
                spacing: 8

                SectionHeader {
                    iconName: "key"
                    titleText: "PLANNER API"
                }

                Rectangle {
                    width: parent.width
                    height: apiCol.implicitHeight + 24
                    radius: 14
                    color: root.theme.cardBottom
                    border.color: root.theme.cardBorder
                    border.width: 1

                    Column {
                        id: apiCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 12
                        spacing: 8

                        TextField {
                            id: apiUrlField
                            width: parent.width
                            height: 38
                            placeholderText: "https://..."
                            placeholderTextColor: root.theme.muted
                            color: root.theme.text
                            font.family: root.theme.monoFamily
                            font.pixelSize: 12
                            leftPadding: 12
                            background: Rectangle {
                                radius: 10
                                color: root.theme.cardTop
                                border.color: apiUrlField.activeFocus ? root.theme.accent : root.theme.cardBorder
                                border.width: 1
                            }
                        }

                        TextField {
                            id: apiKeyField
                            width: parent.width
                            height: 38
                            echoMode: TextInput.Password
                            placeholderText: app.hasApiKey ? app.apiKeyMasked : "API Key"
                            placeholderTextColor: root.theme.muted
                            color: root.theme.text
                            font.family: root.theme.monoFamily
                            font.pixelSize: 12
                            leftPadding: 12
                            background: Rectangle {
                                radius: 10
                                color: root.theme.cardTop
                                border.color: apiKeyField.activeFocus ? root.theme.accent : root.theme.cardBorder
                                border.width: 1
                            }
                        }

                        Row {
                            width: parent.width
                            spacing: 8

                            Rectangle {
                                height: 34
                                width: 72
                                radius: 17
                                color: root.theme.accent

                                AmbientIcon {
                                    anchors.centerIn: parent
                                    name: "check"
                                    size: 16
                                    color: root.theme.isDark ? "#0A0A0D" : "#FFFFFF"
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    onClicked: {
                                        app.setApiConfig(apiUrlField.text.trim(), apiKeyField.text.trim())
                                        apiKeyField.text = ""
                                    }
                                }
                            }

                            Rectangle {
                                height: 34
                                width: 64
                                radius: 17
                                color: root.theme.cardTop
                                border.color: root.theme.cardBorder
                                border.width: 1

                                AmbientIcon {
                                    anchors.centerIn: parent
                                    name: "sync"
                                    size: 15
                                    color: app.connectionStatus === "checking" ? root.theme.accent : root.theme.text

                                    RotationAnimation on rotation {
                                        from: 0
                                        to: 360
                                        duration: 900
                                        loops: Animation.Infinite
                                        running: app.connectionStatus === "checking"
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    onClicked: app.testApiConnection()
                                }
                            }

                            Rectangle {
                                visible: app.hasApiKey
                                height: 34
                                width: 42
                                radius: 17
                                color: root.theme.alpha(root.theme.danger, 0.14)

                                AmbientIcon {
                                    anchors.centerIn: parent
                                    name: "trash"
                                    size: 15
                                    color: root.theme.danger
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    onClicked: app.clearApiKey()
                                }
                            }

                            Row {
                                visible: app.connectionStatus !== ""
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 6

                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 8
                                    height: 8
                                    radius: 4
                                    color: app.connectionStatus === "ok"
                                        ? root.theme.success
                                        : (app.connectionStatus === "error" ? root.theme.danger : root.theme.accent)
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: app.connectionMessage !== "" ? app.connectionMessage : app.connectionStatus
                                    color: root.theme.muted
                                    font.family: root.theme.fontFamily
                                    font.pixelSize: 11
                                    elide: Text.ElideRight
                                    width: 110
                                }
                            }
                        }
                    }
                }
            }

            Item { width: 1; height: 14 }
        }
    }
}
