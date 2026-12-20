import QtQuick
import QtQuick.Controls
import "../components"

Item {
    id: root

    required property var theme
    property bool addCalOpen: false
    property bool confirmUnpair: false
    property string selectedCalColor: "#8EA4FF"

    readonly property var calColors: ["#8EA4FF", "#7EC8B5", "#E5B567", "#D46A6A", "#B392D4", "#82C28F"]
    readonly property var pomoPresets: [
        { label: "25/5", work: 25, shortB: 5, longB: 15, rounds: 4 },
        { label: "50/10", work: 50, shortB: 10, longB: 20, rounds: 2 },
        { label: "15/3", work: 15, shortB: 3, longB: 10, rounds: 4 },
        { label: "30/5", work: 30, shortB: 5, longB: 15, rounds: 3 }
    ]

    function showPlanner() {
        scroll.contentY = 0
    }

    function pair() {
        if (linkField.text.trim() === "")
            app.pasteLink()
        else
            app.pairWithLink(linkField.text)
    }

    function commitPomodoro(w, sb, lb, r) {
        app.setPomodoroDurations(
            Math.max(1, Math.min(180, w)),
            Math.max(1, Math.min(60, sb)),
            Math.max(1, Math.min(90, lb)),
            Math.max(1, Math.min(12, r))
        )
    }

    Timer {
        id: unpairTimer
        interval: 3000
        onTriggered: root.confirmUnpair = false
    }

    Connections {
        target: app
        function onLinkChanged() {
            if (app.paired)
                linkField.text = ""
        }
    }

    component SectionHeader: Row {
        property string iconName: ""
        property string titleText: ""
        height: 36
        spacing: 12

        AmbientIcon {
            anchors.verticalCenter: parent.verticalCenter
            name: iconName
            size: 24
            color: root.theme.accent
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: titleText
            color: root.theme.text
            font.family: root.theme.fontFamily
            font.pixelSize: 20
            font.weight: Font.DemiBold
        }
    }

    component Panel: Rectangle {
        width: parent.width
        radius: 16
        color: root.theme.cardBottom
        border.color: root.theme.cardBorder
        border.width: 1
    }

    component BodyText: Text {
        color: root.theme.text
        font.family: root.theme.fontFamily
        font.pixelSize: 17
    }

    component Switch: Rectangle {
        property bool on: false
        width: 54
        height: 32
        radius: 16
        color: on ? root.theme.accent : root.theme.track

        Behavior on color {
            ColorAnimation { duration: 160 }
        }

        Rectangle {
            y: 4
            x: parent.on ? 26 : 4
            width: 24
            height: 24
            radius: 12
            color: parent.on ? root.theme.onAccent : root.theme.text

            Behavior on x {
                NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
            }
        }
    }

    component ToggleRow: Panel {
        id: toggleRow
        property string labelText: ""
        property bool checked: false
        signal toggled()

        height: 58
        Accessible.role: Accessible.CheckBox
        Accessible.name: labelText
        Accessible.checked: checked

        BodyText {
            anchors.left: parent.left
            anchors.leftMargin: 18
            anchors.verticalCenter: parent.verticalCenter
            text: toggleRow.labelText
        }

        Switch {
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            on: toggleRow.checked
        }

        MouseArea {
            anchors.fill: parent
            onClicked: toggleRow.toggled()
        }
    }

    component StepperRow: Panel {
        id: stepperRow
        property string labelText: ""
        property int value: 25
        signal stepped(int delta)

        height: 60

        BodyText {
            anchors.left: parent.left
            anchors.leftMargin: 18
            anchors.verticalCenter: parent.verticalCenter
            text: stepperRow.labelText
        }

        Row {
            anchors.right: parent.right
            anchors.rightMargin: 4
            anchors.verticalCenter: parent.verticalCenter

            IconButton {
                icon: "chevron_left"
                label: stepperRow.labelText + " -"
                iconColor: root.theme.text
                onClicked: stepperRow.stepped(-1)
            }

            BodyText {
                width: 42
                anchors.verticalCenter: parent.verticalCenter
                horizontalAlignment: Text.AlignHCenter
                text: String(stepperRow.value)
                font.pixelSize: 20
                font.weight: Font.Medium
                font.features: ({ "tnum": 1 })
            }

            IconButton {
                icon: "chevron_right"
                label: stepperRow.labelText + " +"
                iconColor: root.theme.text
                onClicked: stepperRow.stepped(1)
            }
        }
    }

    component Field: TextField {
        id: field
        height: 56
        leftPadding: 18
        rightPadding: 18
        placeholderTextColor: root.theme.muted
        color: root.theme.text
        font.family: root.theme.fontFamily
        font.pixelSize: 17
        background: Rectangle {
            radius: 16
            color: root.theme.cardTop
            border.color: field.activeFocus ? root.theme.accent : root.theme.cardBorder
            border.width: 1
        }
    }

    component PillButton: IconButton {
        implicitHeight: 54
        fontFamily: root.theme.fontFamily
        fill: root.theme.track
        iconColor: root.theme.text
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
            anchors.topMargin: 4
            spacing: 26

            Column {
                width: parent.width
                spacing: 10

                SectionHeader {
                    iconName: "spark"
                    titleText: "Planner"
                }

                Panel {
                    visible: app.paired
                    height: accountCol.implicitHeight + 34

                    Column {
                        id: accountCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 17
                        spacing: 8

                        BodyText {
                            width: parent.width
                            text: app.accountName !== "" ? app.accountName : app.serverHost
                            font.pixelSize: 20
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }

                        Row {
                            width: parent.width
                            spacing: 10

                            Rectangle {
                                y: 7
                                width: 11
                                height: 11
                                radius: 5.5
                                color: {
                                    if (app.syncState === "ok" || app.syncState === "syncing")
                                        return root.theme.success
                                    return app.syncState === "revoked" ? root.theme.danger : root.theme.warning
                                }
                            }

                            BodyText {
                                width: parent.width - 21
                                wrapMode: Text.Wrap
                                color: root.theme.muted
                                text: {
                                    if (app.syncMessage !== "")
                                        return app.syncMessage
                                    return app.syncState === "syncing" ? "Обмен с сервером" : "План на сервере и на телефоне совпадает"
                                }
                            }
                        }

                        Row {
                            topPadding: 8
                            spacing: 10

                            PillButton {
                                visible: app.syncState === "offline"
                                implicitWidth: 150
                                text: "Повторить"
                                onClicked: app.syncPlanNow()
                            }

                            PillButton {
                                implicitWidth: root.confirmUnpair ? 210 : 140
                                text: root.confirmUnpair ? "Точно отвязать?" : "Отвязать"
                                iconColor: root.theme.danger
                                onClicked: {
                                    root.confirmUnpair = !root.confirmUnpair
                                    if (root.confirmUnpair)
                                        unpairTimer.restart()
                                    else
                                        app.unpair()
                                }
                            }
                        }
                    }
                }

                BodyText {
                    visible: !app.paired
                    width: parent.width
                    wrapMode: Text.Wrap
                    color: root.theme.muted
                    lineHeight: 1.2
                    text: "Вставьте ссылку, которую вам прислали. План будет храниться и на телефоне, и на сервере."
                }

                Field {
                    id: linkField
                    visible: !app.paired || app.syncState === "revoked"
                    width: parent.width
                    placeholderText: "https://…/link#…"
                    inputMethodHints: Qt.ImhUrlCharactersOnly | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                    enabled: !app.pairing
                    onAccepted: root.pair()
                }

                BodyText {
                    visible: linkField.visible && app.pairError !== ""
                    width: parent.width
                    wrapMode: Text.Wrap
                    color: root.theme.danger
                    text: app.pairError
                }

                PillButton {
                    visible: linkField.visible
                    implicitWidth: parent.width
                    implicitHeight: 58
                    enabled: !app.pairing
                    fill: root.theme.accent
                    iconColor: root.theme.onAccent
                    opacity: app.pairing ? 0.6 : 1.0
                    text: {
                        if (app.pairing)
                            return "Подключаю"
                        return linkField.text.trim() === "" ? "Вставить ссылку из буфера" : "Подключить"
                    }
                    onClicked: root.pair()
                }
            }

            Column {
                width: parent.width
                spacing: 10

                SectionHeader {
                    iconName: "palette"
                    titleText: "Theme"
                }

                Grid {
                    width: parent.width
                    columns: col.width > 480 ? 4 : 2
                    spacing: 10

                    Repeater {
                        model: app.availableThemes

                        Rectangle {
                            required property var modelData
                            readonly property bool active: app.themeId === modelData.id
                            width: Math.floor((col.width - 10 * (parent.columns - 1)) / parent.columns)
                            height: 84
                            radius: 18
                            color: modelData.bg || "#000000"
                            border.color: active ? (modelData.accent || root.theme.accent) : (modelData.cardBorder || "#23232A")
                            border.width: active ? 2 : 1

                            Rectangle {
                                id: sample
                                anchors.left: parent.left
                                anchors.leftMargin: 14
                                anchors.verticalCenter: parent.verticalCenter
                                width: 50
                                height: 54
                                radius: 10
                                color: modelData.cardTop || "#141418"

                                Text {
                                    anchors.centerIn: parent
                                    text: "9"
                                    color: modelData.text || "#EAEAE8"
                                    font.family: root.theme.digitFontFamily
                                    font.pixelSize: 44
                                    font.weight: Font.Light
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
                                anchors.left: sample.right
                                anchors.leftMargin: 14
                                anchors.right: parent.right
                                anchors.rightMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                text: modelData.name || modelData.id
                                color: modelData.text || "#EAEAE8"
                                font.family: root.theme.fontFamily
                                font.pixelSize: 16
                                font.weight: active ? Font.DemiBold : Font.Normal
                                elide: Text.ElideRight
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
                spacing: 10

                SectionHeader {
                    iconName: "clock"
                    titleText: "Clock"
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

                Panel {
                    height: 62

                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: 16
                        anchors.rightMargin: 16
                        spacing: 12

                        AmbientIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: "moon"
                            size: 26
                            color: root.theme.muted
                        }

                        Slider {
                            id: dimSlider
                            width: parent.width - 76
                            anchors.verticalCenter: parent.verticalCenter
                            from: 0.0
                            to: 0.7
                            value: 0.7 - app.ambientDim
                            onMoved: app.ambientDim = Math.max(0.0, Math.min(0.7, 0.7 - value))

                            background: Rectangle {
                                x: dimSlider.leftPadding
                                y: dimSlider.topPadding + dimSlider.availableHeight / 2 - height / 2
                                implicitWidth: 160
                                implicitHeight: 6
                                width: dimSlider.availableWidth
                                height: implicitHeight
                                radius: 3
                                color: root.theme.track

                                Rectangle {
                                    width: dimSlider.visualPosition * parent.width
                                    height: parent.height
                                    radius: 3
                                    color: root.theme.accent
                                }
                            }

                            handle: Rectangle {
                                x: dimSlider.leftPadding + dimSlider.visualPosition * (dimSlider.availableWidth - width)
                                y: dimSlider.topPadding + dimSlider.availableHeight / 2 - height / 2
                                width: 28
                                height: 28
                                radius: 14
                                color: root.theme.text
                                border.color: root.theme.accent
                                border.width: 2
                            }
                        }

                        AmbientIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: "sun"
                            size: 26
                            color: root.theme.muted
                        }
                    }
                }
            }

            Column {
                width: parent.width
                spacing: 10

                SectionHeader {
                    iconName: "sound_on"
                    titleText: "Audio"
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

                    PillButton {
                        implicitWidth: 112
                        icon: "play"
                        text: "Flip"
                        onClicked: app.playFlipSound()
                    }

                    PillButton {
                        implicitWidth: 128
                        icon: "bell"
                        text: "Chime"
                        onClicked: app.playChime()
                    }
                }
            }

            Column {
                width: parent.width
                spacing: 10

                SectionHeader {
                    iconName: "pomodoro"
                    titleText: "Pomodoro"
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
                            height: 50
                            radius: 25
                            color: active ? root.theme.alpha(root.theme.accent, 0.22) : root.theme.cardBottom
                            border.color: active ? root.theme.accent : root.theme.cardBorder
                            border.width: 1

                            Text {
                                anchors.centerIn: parent
                                text: modelData.label
                                color: active ? root.theme.accent : root.theme.text
                                font.family: root.theme.fontFamily
                                font.pixelSize: 17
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
                    height: 52

                    SectionHeader {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        iconName: "calendar"
                        titleText: "Calendars"
                    }

                    Row {
                        anchors.right: parent.right
                        spacing: 4

                        IconButton {
                            visible: app.calendars && app.calendars.length > 0
                            icon: "sync"
                            label: "Sync calendars"
                            iconColor: app.syncingCalendars ? root.theme.accent : root.theme.muted
                            onClicked: app.syncCalendars()
                        }

                        IconButton {
                            icon: root.addCalOpen ? "close" : "plus"
                            label: "Add calendar"
                            iconColor: root.theme.text
                            onClicked: root.addCalOpen = !root.addCalOpen
                        }
                    }
                }

                Column {
                    visible: root.addCalOpen
                    width: parent.width
                    spacing: 10

                    Field {
                        id: calNameInput
                        width: parent.width
                        placeholderText: "Name"
                    }

                    Field {
                        id: calUrlInput
                        width: parent.width
                        placeholderText: "https://…/calendar.ics"
                        inputMethodHints: Qt.ImhUrlCharactersOnly | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                    }

                    Row {
                        Repeater {
                            model: root.calColors

                            Item {
                                required property string modelData
                                width: 48
                                height: 48

                                Rectangle {
                                    anchors.centerIn: parent
                                    width: 34
                                    height: 34
                                    radius: 17
                                    color: parent.modelData
                                    border.color: root.selectedCalColor === parent.modelData ? root.theme.text : "transparent"
                                    border.width: 3
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    onClicked: root.selectedCalColor = parent.modelData
                                }
                            }
                        }
                    }

                    PillButton {
                        readonly property bool ready: calNameInput.text.trim() !== "" && calUrlInput.text.trim() !== ""
                        implicitWidth: parent.width
                        enabled: ready
                        text: "Add calendar"
                        fill: ready ? root.theme.accent : root.theme.cardBottom
                        iconColor: ready ? root.theme.onAccent : root.theme.muted
                        onClicked: {
                            app.addCalendar(calNameInput.text.trim(), calUrlInput.text.trim(), root.selectedCalColor)
                            calNameInput.text = ""
                            calUrlInput.text = ""
                            root.addCalOpen = false
                        }
                    }
                }

                Repeater {
                    model: app.calendars

                    Panel {
                        id: calRow
                        required property var modelData
                        width: col.width
                        height: Math.max(68, calText.implicitHeight + 24)
                        border.color: modelData.lastError ? root.theme.alpha(root.theme.danger, 0.45) : root.theme.cardBorder

                        Rectangle {
                            id: calDot
                            anchors.left: parent.left
                            anchors.leftMargin: 18
                            anchors.verticalCenter: parent.verticalCenter
                            width: 14
                            height: 14
                            radius: 7
                            color: calRow.modelData.color || root.theme.accent
                            opacity: calRow.modelData.enabled ? 1.0 : 0.35
                        }

                        Column {
                            id: calText
                            anchors.left: calDot.right
                            anchors.right: calActions.left
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: 14
                            anchors.rightMargin: 8
                            spacing: 2

                            BodyText {
                                width: parent.width
                                text: calRow.modelData.name || "Calendar"
                                color: calRow.modelData.enabled ? root.theme.text : root.theme.muted
                                font.pixelSize: 18
                                elide: Text.ElideRight
                            }

                            BodyText {
                                width: parent.width
                                text: calRow.modelData.lastError ? calRow.modelData.lastError : ((calRow.modelData.eventCount || 0) + " events")
                                color: calRow.modelData.lastError ? root.theme.danger : root.theme.muted
                                font.pixelSize: 15
                                wrapMode: Text.Wrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                            }
                        }

                        Row {
                            id: calActions
                            anchors.right: parent.right
                            anchors.rightMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 4

                            Switch {
                                anchors.verticalCenter: parent.verticalCenter
                                on: calRow.modelData.enabled

                                MouseArea {
                                    anchors.fill: parent
                                    anchors.margins: -8
                                    onClicked: app.toggleCalendar(calRow.modelData.id)
                                }
                            }

                            IconButton {
                                icon: "trash"
                                label: "Delete"
                                iconSize: 24
                                iconColor: root.theme.muted
                                onClicked: app.removeCalendar(calRow.modelData.id)
                            }
                        }
                    }
                }
            }

            Item { width: 1; height: 14 }
        }
    }
}
