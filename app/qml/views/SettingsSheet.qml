import QtQuick
import "../components"

Item {
    id: root

    required property var theme

    property string current: "planner"
    property bool addCalOpen: false
    property bool confirmUnpair: false
    property string selectedCalColor: calColors[0]

    readonly property bool wide: width >= 680
    readonly property var calColors: ["#8EA4FF", "#7EC8B5", "#E5B567", "#D46A6A", "#B392D4", "#82C28F"]
    readonly property var pomoPresets: [
        { label: "25/5", work: 25, shortB: 5, longB: 15, rounds: 4 },
        { label: "50/10", work: 50, shortB: 10, longB: 20, rounds: 2 },
        { label: "15/3", work: 15, shortB: 3, longB: 10, rounds: 4 },
        { label: "30/5", work: 30, shortB: 5, longB: 15, rounds: 3 }
    ]
    readonly property int activePreset: pomoPresets.findIndex(function(p) {
        return p.work === app.pomodoroWorkMin && p.shortB === app.pomodoroShortBreakMin
    })
    readonly property var sections: [
        { id: "planner", name: "Планировщик", icon: "spark", tone: root.theme.primary, note: app.paired ? (app.accountName || app.serverHost) : "Не подключён" },
        { id: "theme", name: "Оформление", icon: "palette", tone: root.theme.categoryColor("rest"), note: (app.theme.name || "") },
        { id: "clock", name: "Часы", icon: "clock", tone: root.theme.categoryColor("study"), note: app.is24Hour ? "24 часа" : "12 часов" },
        { id: "sound", name: "Звук", icon: "sound_on", tone: root.theme.categoryColor("meeting"), note: app.flipSoundEnabled ? "Включён" : "Выключен" },
        { id: "pomodoro", name: "Помодоро", icon: "pomodoro", tone: root.theme.categoryColor("sport"), note: app.pomodoroWorkMin + " мин фокуса" },
        { id: "calendars", name: "Календари", icon: "calendar", tone: root.theme.categoryColor("routine"), note: (app.calendars || []).length > 0 ? "Подключено: " + app.calendars.length : "Нет" },
        { id: "update", name: "Обновления", icon: "update", tone: root.theme.categoryColor("health"), note: app.updateAvailable ? "Есть версия " + app.updateVersion : "Версия " + app.appVersion }
    ]

    function show(section) {
        if (section !== "")
            current = section
        Qt.callLater(function() {
            if (root.wide || section === "") {
                var place = root.sections.findIndex(function(s) { return s.id === root.current })
                var rowEnd = 40 + (place + 1) * 70
                menu.contentY = Math.max(0, Math.min(menu.contentHeight - menu.height, rowEnd - menu.height + 24))
                scroll.contentY = 0
                return
            }
            var blocks = { planner: plannerBox, theme: themeBox, clock: clockBox, sound: soundBox, pomodoro: pomodoroBox, calendars: calendarsBox, update: updateBox }
            for (var name in blocks)
                blocks[name].forceLayout()
            col.forceLayout()
            if (blocks[section])
                scroll.contentY = Math.max(0, Math.min(scroll.contentHeight - scroll.height, blocks[section].y))
        })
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

    component Section: Column {
        property string name: ""
        property string title: ""
        visible: !root.wide || root.current === name
        width: parent ? parent.width : 0
        spacing: 2

        AppText {
            x: 4
            height: 40
            theme: root.theme
            role: root.wide ? "titleLarge" : "titleSmall"
            text: parent.title
            color: root.wide ? root.theme.textOnSurface : root.theme.primary
        }
    }

    component Note: AppText {
        theme: root.theme
        role: "bodyMedium"
        width: parent ? parent.width - 8 : 0
        x: 4
        wrapMode: Text.Wrap
        color: root.theme.textOnSurfaceVariant
    }

    component Gap: Item {
        width: 1
        height: 6
    }

    component Wide: AppButton {
        theme: root.theme
        width: parent ? parent.width : 0
        height: 56
        role: "titleMedium"
        restRadius: 28
    }

    Flickable {
        id: menu
        visible: root.wide
        x: 24
        width: visible ? 264 : 0
        height: parent.height
        contentWidth: width
        contentHeight: menuCol.height + 24
        clip: true

        Column {
            id: menuCol
            width: parent.width
            spacing: 2

            AppText {
                x: 4
                height: 40
                theme: root.theme
                role: "titleLarge"
                text: "Настройки"
            }

            Repeater {
                model: root.sections.length

                ListRow {
                    required property int index
                    readonly property var item: root.sections[index]
                    theme: root.theme
                    first: index === 0
                    last: index === root.sections.length - 1
                    icon: item.icon
                    iconTint: item.tone
                    title: item.name
                    titleLines: 1
                    note: item.note
                    noteColor: item.id === "update" && app.updateAvailable ? root.theme.error : root.theme.textOnSurfaceVariant
                    tappable: true
                    selected: root.current === item.id
                    onTapped: {
                        root.current = item.id
                        scroll.contentY = 0
                    }
                }
            }
        }
    }

    FormScroll {
        id: scroll
        x: root.wide ? menu.x + menu.width + 24 : 16
        width: root.width - x - (root.wide ? 24 : 16)
        height: parent.height
        contentWidth: width
        contentHeight: col.height + 32
        clip: true

        Column {
            id: col
            width: parent.width
            spacing: 16

            Section {
                id: plannerBox
                name: "planner"
                title: "Планировщик"

                ListRow {
                    visible: app.paired
                    theme: root.theme
                    last: false
                    icon: "spark"
                    title: app.accountName !== "" ? app.accountName : app.serverHost
                    note: {
                        if (app.syncMessage !== "")
                            return app.syncMessage
                        return app.syncState === "syncing" ? "Обмен с сервером" : "План на сервере и на телефоне совпадает"
                    }
                    noteColor: app.syncState === "revoked" ? root.theme.error
                        : (app.syncState === "offline" ? root.theme.warning : root.theme.textOnSurfaceVariant)

                    AppButton {
                        visible: app.syncState === "offline"
                        theme: root.theme
                        icon: "sync"
                        label: "Повторить обмен"
                        onClicked: app.syncPlanNow()
                    }
                }

                ListRow {
                    visible: app.paired
                    theme: root.theme
                    first: false
                    icon: "close"
                    iconTint: root.theme.error
                    title: root.confirmUnpair ? "Нажмите ещё раз, чтобы отвязать" : "Отвязать телефон"
                    titleColor: root.theme.error
                    note: "План останется на телефоне"
                    tappable: true
                    onTapped: {
                        root.confirmUnpair = !root.confirmUnpair
                        if (root.confirmUnpair)
                            unpairTimer.restart()
                        else
                            app.unpair()
                    }
                }

                Note {
                    visible: !app.paired
                    text: "Вставьте ссылку, которую вам прислали. План будет храниться и на телефоне, и на сервере."
                }

                Gap { visible: linkField.visible }

                AppField {
                    id: linkField
                    visible: !app.paired || app.syncState === "revoked"
                    width: parent.width
                    theme: root.theme
                    label: "Ссылка для подключения"
                    failed: app.pairError !== ""
                    inputMethodHints: Qt.ImhUrlCharactersOnly | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                    enabled: !app.pairing
                    onAccepted: root.pair()
                }

                Note {
                    visible: linkField.visible && app.pairError !== ""
                    color: root.theme.error
                    text: app.pairError
                }

                Gap { visible: linkField.visible }

                Wide {
                    visible: linkField.visible
                    kind: "filled"
                    enabled: !app.pairing
                    text: {
                        if (app.pairing)
                            return "Подключаю"
                        return linkField.text.trim() === "" ? "Вставить из буфера" : "Подключить"
                    }
                    onClicked: root.pair()
                }
            }

            Section {
                id: themeBox
                name: "theme"
                title: "Оформление"

                Grid {
                    id: themeGrid
                    width: parent.width
                    columns: width > 520 ? 3 : 2
                    spacing: 8

                    Repeater {
                        model: app.availableThemes

                        Rectangle {
                            id: swatch
                            required property var modelData
                            readonly property bool active: app.themeId === modelData.id
                            width: Math.floor((themeGrid.width - themeGrid.spacing * (themeGrid.columns - 1)) / themeGrid.columns)
                            height: 88
                            radius: active ? 28 : 20
                            color: modelData.surfaceContainer || modelData.cardTop
                            border.width: active ? 2 : 0
                            border.color: modelData.primary || modelData.accent

                            Accessible.role: Accessible.RadioButton
                            Accessible.name: modelData.name
                            Accessible.checked: active

                            Behavior on radius {
                                NumberAnimation { duration: 260; easing.type: Easing.BezierSpline; easing.bezierCurve: root.theme.spatialFast }
                            }

                            Rectangle {
                                id: sample
                                x: 12
                                anchors.verticalCenter: parent.verticalCenter
                                width: 48
                                height: 60
                                radius: 12
                                color: swatch.modelData.bg

                                Text {
                                    anchors.centerIn: parent
                                    anchors.verticalCenterOffset: -2
                                    text: "9"
                                    color: swatch.modelData.text
                                    font.family: root.theme.digitFontFamily
                                    font.pixelSize: 48
                                    font.weight: Font.Light
                                }
                            }

                            Column {
                                anchors.left: sample.right
                                anchors.leftMargin: 12
                                anchors.right: parent.right
                                anchors.rightMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 6

                                AppText {
                                    width: parent.width
                                    theme: root.theme
                                    role: "titleSmall"
                                    text: swatch.modelData.name || swatch.modelData.id
                                    color: swatch.modelData.onSurface || swatch.modelData.text
                                    elide: Text.ElideRight
                                }

                                Row {
                                    spacing: 4

                                    Repeater {
                                        model: [swatch.modelData.primary, swatch.modelData.secondaryContainer, swatch.modelData.tertiaryContainer]

                                        Rectangle {
                                            required property var modelData
                                            width: 14
                                            height: 14
                                            radius: 7
                                            color: modelData || "transparent"
                                        }
                                    }
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                onClicked: app.setTheme(swatch.modelData.id)
                            }
                        }
                    }
                }

                Gap {}

                ListRow {
                    theme: root.theme
                    icon: app.ambientDim > 0.25 ? "moon" : "sun"
                    iconTint: root.theme.categoryColor("meeting")
                    title: ""
                    note: ""
                    Accessible.name: "Яркость"

                    AppSlider {
                        width: scroll.width - 84
                        theme: root.theme
                        from: 0.0
                        to: 0.7
                        value: 0.7 - app.ambientDim
                        Accessible.name: "Яркость"
                        onMoved: app.ambientDim = Math.max(0.0, Math.min(0.7, 0.7 - value))
                    }
                }
            }

            Section {
                id: clockBox
                name: "clock"
                title: "Часы"

                SwitchRow {
                    theme: root.theme
                    last: false
                    icon: "clock"
                    title: "24-часовой формат"
                    checked: app.is24Hour
                    onTapped: app.is24Hour = !app.is24Hour
                }

                SwitchRow {
                    theme: root.theme
                    first: false
                    last: false
                    icon: "stopwatch"
                    title: "Секунды"
                    checked: app.showSeconds
                    onTapped: app.showSeconds = !app.showSeconds
                }

                SwitchRow {
                    theme: root.theme
                    first: false
                    last: false
                    icon: "calendar"
                    title: "Дата"
                    checked: app.showDate
                    onTapped: app.showDate = !app.showDate
                }

                SwitchRow {
                    theme: root.theme
                    first: false
                    icon: "battery"
                    title: "Заряд батареи"
                    checked: app.showBattery
                    onTapped: app.showBattery = !app.showBattery
                }

                Gap {}

                SwitchRow {
                    theme: root.theme
                    last: false
                    icon: "sun"
                    title: "Не гасить экран"
                    checked: app.keepScreenOn
                    onTapped: app.keepScreenOn = !app.keepScreenOn
                }

                SwitchRow {
                    theme: root.theme
                    first: false
                    icon: "oled"
                    title: "Защита от выгорания"
                    note: "Раз в минуту сдвигает цифры на пару точек"
                    checked: app.oledShiftEnabled
                    onTapped: app.oledShiftEnabled = !app.oledShiftEnabled
                }
            }

            Section {
                id: soundBox
                name: "sound"
                title: "Звук"

                SwitchRow {
                    theme: root.theme
                    last: false
                    icon: "sound_on"
                    title: "Перелистывание"
                    note: "Щелчок каждую минуту"
                    checked: app.flipSoundEnabled
                    onTapped: {
                        app.flipSoundEnabled = !app.flipSoundEnabled
                        app.playFlipSound()
                    }
                }

                SwitchRow {
                    theme: root.theme
                    first: false
                    icon: "bell"
                    title: "Бой часов"
                    note: "В начале каждого часа"
                    checked: app.chimeEnabled
                    onTapped: {
                        app.chimeEnabled = !app.chimeEnabled
                        if (app.chimeEnabled)
                            app.playChime()
                    }
                }
            }

            Section {
                id: pomodoroBox
                name: "pomodoro"
                title: "Помодоро"

                Segments {
                    width: parent.width
                    theme: root.theme
                    segmentHeight: 48
                    options: root.pomoPresets.map(function(p) { return p.label })
                    currentIndex: root.activePreset
                    onPicked: function(index) {
                        var p = root.pomoPresets[index]
                        root.commitPomodoro(p.work, p.shortB, p.longB, p.rounds)
                    }
                }

                Gap {}

                StepperRow {
                    theme: root.theme
                    last: false
                    title: "Фокус"
                    value: app.pomodoroWorkMin + " мин"
                    onStepped: function(d) {
                        root.commitPomodoro(app.pomodoroWorkMin + d * 5, app.pomodoroShortBreakMin, app.pomodoroLongBreakMin, app.pomodoroRoundsTotal)
                    }
                }

                StepperRow {
                    theme: root.theme
                    first: false
                    last: false
                    title: "Короткий перерыв"
                    value: app.pomodoroShortBreakMin + " мин"
                    onStepped: function(d) {
                        root.commitPomodoro(app.pomodoroWorkMin, app.pomodoroShortBreakMin + d, app.pomodoroLongBreakMin, app.pomodoroRoundsTotal)
                    }
                }

                StepperRow {
                    theme: root.theme
                    first: false
                    last: false
                    title: "Длинный перерыв"
                    value: app.pomodoroLongBreakMin + " мин"
                    onStepped: function(d) {
                        root.commitPomodoro(app.pomodoroWorkMin, app.pomodoroShortBreakMin, app.pomodoroLongBreakMin + d * 5, app.pomodoroRoundsTotal)
                    }
                }

                StepperRow {
                    theme: root.theme
                    first: false
                    title: "Подходов до длинного"
                    value: String(app.pomodoroRoundsTotal)
                    onStepped: function(d) {
                        root.commitPomodoro(app.pomodoroWorkMin, app.pomodoroShortBreakMin, app.pomodoroLongBreakMin, app.pomodoroRoundsTotal + d)
                    }
                }
            }

            Section {
                id: calendarsBox
                name: "calendars"
                title: "Календари"

                Repeater {
                    model: app.calendars

                    ListRow {
                        id: calRow
                        required property var modelData
                        required property int index
                        theme: root.theme
                        first: index === 0
                        last: false
                        icon: "calendar"
                        iconTint: Qt.color(modelData.color || String(root.theme.primary))
                        title: modelData.name || "Календарь"
                        note: modelData.lastError ? modelData.lastError : "Событий: " + (modelData.eventCount || 0)
                        noteColor: modelData.lastError ? root.theme.error : root.theme.textOnSurfaceVariant
                        tappable: true
                        onTapped: app.toggleCalendar(modelData.id)

                        AppButton {
                            theme: root.theme
                            icon: "trash"
                            iconSize: 20
                            label: "Удалить календарь"
                            anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                            onClicked: app.removeCalendar(calRow.modelData.id)
                        }

                        AppSwitch {
                            theme: root.theme
                            on: calRow.modelData.enabled
                            anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                        }
                    }
                }

                ListRow {
                    theme: root.theme
                    first: !app.calendars || app.calendars.length === 0
                    icon: root.addCalOpen ? "close" : "plus"
                    title: root.addCalOpen ? "Не добавлять" : "Добавить календарь"
                    note: root.addCalOpen ? "" : "По ссылке .ics"
                    tappable: true
                    onTapped: root.addCalOpen = !root.addCalOpen
                }

                Column {
                    visible: root.addCalOpen
                    width: parent.width
                    topPadding: 8
                    spacing: 8

                    AppField {
                        id: calNameInput
                        width: parent.width
                        theme: root.theme
                        label: "Название"
                    }

                    AppField {
                        id: calUrlInput
                        width: parent.width
                        theme: root.theme
                        label: "Ссылка на .ics"
                        inputMethodHints: Qt.ImhUrlCharactersOnly | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                    }

                    Row {
                        Repeater {
                            model: root.calColors

                            Item {
                                id: dot
                                required property string modelData
                                readonly property bool active: root.selectedCalColor === modelData
                                width: 48
                                height: 48
                                Accessible.role: Accessible.RadioButton
                                Accessible.name: "Цвет календаря"
                                Accessible.checked: active

                                Rectangle {
                                    anchors.centerIn: parent
                                    width: 36
                                    height: 36
                                    radius: dot.active ? 12 : 18
                                    color: dot.modelData

                                    Behavior on radius {
                                        NumberAnimation { duration: 200 }
                                    }

                                    AmbientIcon {
                                        visible: dot.active
                                        anchors.centerIn: parent
                                        name: "check"
                                        size: 20
                                        color: root.theme.textOnTone
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    onClicked: root.selectedCalColor = dot.modelData
                                }
                            }
                        }
                    }

                    Wide {
                        kind: "filled"
                        enabled: calNameInput.text.trim() !== "" && calUrlInput.text.trim() !== ""
                        text: "Добавить календарь"
                        onClicked: {
                            app.addCalendar(calNameInput.text.trim(), calUrlInput.text.trim(), root.selectedCalColor)
                            calNameInput.text = ""
                            calUrlInput.text = ""
                            root.addCalOpen = false
                        }
                    }
                }
            }

            Section {
                id: updateBox
                name: "update"
                title: "Обновления"

                ListRow {
                    theme: root.theme
                    icon: app.updateAvailable ? "download" : "update"
                    iconTint: root.theme.categoryColor("health")
                    title: app.updateAvailable ? "Версия " + app.updateVersion : "Версия " + app.appVersion
                    note: app.updateMessage
                    noteColor: app.updateState === "error" ? root.theme.error : root.theme.textOnSurfaceVariant
                }

                Note {
                    visible: app.updateAvailable && app.updateNotes !== ""
                    topPadding: 8
                    text: app.updateNotes
                }

                Gap {}

                WaveProgress {
                    visible: app.updateState === "downloading"
                    width: parent.width
                    height: 24
                    value: app.updateProgress
                    tone: root.theme.primary
                    rest: root.theme.track
                }

                Wide {
                    kind: app.updateAvailable ? "filled" : "tonal"
                    enabled: app.updateState !== "checking" && app.updateState !== "downloading" && app.updateState !== "installing"
                    text: {
                        if (app.updateState === "downloading")
                            return "Скачиваю " + Math.round(app.updateProgress * 100) + "%"
                        if (app.updateState === "installing")
                            return "Устанавливаю"
                        if (app.updateState === "checking")
                            return "Проверяю"
                        return app.updateAvailable ? "Скачать и установить" : "Проверить обновления"
                    }
                    onClicked: app.updateAvailable ? app.installUpdate() : app.checkUpdate()
                }
            }
        }
    }
}
