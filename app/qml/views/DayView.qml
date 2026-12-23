import QtQuick
import QtQuick.Controls
import "../components"

Item {
    id: root

    required property var theme
    property real insetLeft: 0
    property real insetTop: 0
    property real insetRight: 0
    property real insetBottom: 0
    property bool badge: false
    property Item sheetHost: root
    property real sheetSafeBottom: 0
    property real sheetSafeSide: 0
    signal settingsRequested()
    signal tabPicked(int index)

    property bool editorOpen: false
    property string editId: ""
    property string editTitle: ""
    property int editStartMin: 600
    property int editEndMin: 660
    property string editCategory: "deep"
    property bool editDone: false
    property string editNotes: ""

    readonly property bool landscape: width > height
    readonly property var categories: ["deep", "study", "meeting", "sport", "health", "routine", "rest", "other"]
    readonly property int doneCount: (app.dayBlocks || []).filter(function(b) { return b.done }).length
    readonly property int blockCount: (app.dayBlocks || []).length
    readonly property real paneWidth: landscape ? Math.min(280, (width - insetLeft - insetRight) * 0.36) : width - 32
    property string _lastToday: ""

    readonly property string todayIso: {
        var tick = app.dateText
        var d = new Date()
        var m = d.getMonth() + 1
        var day = d.getDate()
        return d.getFullYear() + "-" + (m < 10 ? "0" + m : m) + "-" + (day < 10 ? "0" + day : day)
    }

    onTodayIsoChanged: {
        if (_lastToday !== "" && app.selectedDate === _lastToday)
            app.setSelectedDate(todayIso)
        _lastToday = todayIso
    }

    readonly property bool isToday: app.selectedDate === todayIso

    readonly property var allDayEvents: {
        var out = []
        var evs = app.calendarEvents || []
        for (var i = 0; i < evs.length; i++) {
            if (evs[i].allDay)
                out.push(evs[i])
        }
        return out
    }

    readonly property var timelineItems: {
        var out = []
        var evs = app.calendarEvents || []
        for (var i = 0; i < evs.length; i++) {
            if (evs[i].allDay)
                continue
            out.push({
                kind: "event",
                id: evs[i].id || "",
                title: evs[i].title || "",
                startMin: evs[i].startMin || 0,
                endMin: evs[i].endMin || 0,
                color: evs[i].color || String(root.theme.primary),
                subtitle: evs[i].location || evs[i].calendarName || "",
                done: false,
                category: "",
                notes: ""
            })
        }
        var blks = app.dayBlocks || []
        for (var j = 0; j < blks.length; j++) {
            var b = blks[j]
            out.push({
                kind: "block",
                id: b.id || "",
                title: b.title || "",
                startMin: b.startMin || 0,
                endMin: b.endMin || 0,
                color: String(root.theme.categoryColor(b.category || "deep")),
                subtitle: b.notes || "",
                done: !!b.done,
                category: b.category || "deep",
                notes: b.notes || ""
            })
        }
        out.sort(function(a, b) {
            if (a.startMin !== b.startMin)
                return a.startMin - b.startMin
            return a.endMin - b.endMin
        })
        return out
    }

    readonly property var nowMarker: {
        var items = root.timelineItems
        if (!root.isToday || items.length === 0)
            return null
        var minute = app.nowSec / 60
        var active = -1
        for (var i = 0; i < items.length; i++) {
            if (items[i].startMin <= minute && minute < items[i].endMin
                    && (active < 0 || items[i].startMin >= items[active].startMin))
                active = i
        }
        if (active >= 0)
            return { index: active, place: 0, part: (minute - items[active].startMin) / (items[active].endMin - items[active].startMin) }
        for (var j = 0; j < items.length; j++) {
            if (items[j].startMin > minute)
                return { index: j, place: -1, part: 0 }
        }
        return { index: items.length - 1, place: 1, part: 1 }
    }

    function showNow() {
        if (root.nowMarker)
            timelineList.positionViewAtIndex(root.nowMarker.index, ListView.Center)
    }

    function fmtMin(m) {
        var clamped = Math.max(0, Math.min(1440, m))
        var hh = Math.floor(clamped / 60)
        var mm = clamped % 60
        return (hh < 10 ? "0" + hh : hh) + ":" + (mm < 10 ? "0" + mm : mm)
    }

    function shortDateLabel(iso) {
        if (!iso || iso.length < 10)
            return iso || ""
        var parts = iso.split("-")
        if (parts.length !== 3)
            return iso
        var d = new Date(parseInt(parts[0], 10), parseInt(parts[1], 10) - 1, parseInt(parts[2], 10))
        var days = ["Вс", "Пн", "Вт", "Ср", "Чт", "Пт", "Сб"]
        var months = ["янв", "фев", "мар", "апр", "май", "июн", "июл", "авг", "сен", "окт", "ноя", "дек"]
        return days[d.getDay()] + ", " + d.getDate() + " " + months[d.getMonth()]
    }

    function openNewBlock() {
        editId = ""
        var now = new Date()
        var rounded = Math.ceil((now.getHours() * 60 + now.getMinutes()) / 15) * 15
        if (rounded > 1350)
            rounded = 540
        editStartMin = isToday ? rounded : 600
        editEndMin = Math.min(1425, editStartMin + 60)
        editTitle = ""
        editCategory = "deep"
        editDone = false
        editNotes = ""
        titleInput.text = ""
        notesInput.text = ""
        editorOpen = true
    }

    function openEditBlock(item) {
        editId = item.id
        editTitle = item.title
        editStartMin = item.startMin
        editEndMin = item.endMin
        editCategory = item.category || "deep"
        editDone = item.done
        editNotes = item.notes || ""
        titleInput.text = editTitle
        notesInput.text = editNotes
        editorOpen = true
    }

    function saveEditor() {
        var cleanTitle = titleInput.text.trim()
        if (cleanTitle === "")
            return
        var s = Math.max(0, Math.min(1425, editStartMin))
        var e = Math.max(s + 15, Math.min(1440, editEndMin))
        if (editId === "")
            app.addBlock(cleanTitle, s, e, editCategory, notesInput.text.trim())
        else
            app.updateBlock(editId, cleanTitle, s, e, editCategory, editDone, notesInput.text.trim())
        editorOpen = false
    }

    function closePopups() {
        editorOpen = false
    }

    onEditorOpenChanged: {
        if (editorOpen)
            editor.open()
        else {
            editor.close()
            titleInput.focus = false
            notesInput.focus = false
        }
    }

    Rectangle {
        anchors.fill: parent
        color: root.theme.bg
    }

    Column {
        id: pane
        x: root.insetLeft + (root.landscape ? 12 : 16)
        y: root.insetTop + (root.landscape ? 4 : 0)
        width: root.paneWidth
        spacing: root.landscape ? 8 : 0

        PlanTabs {
            width: parent.width
            theme: root.theme
            currentIndex: 1
            gearVisible: !root.landscape
            badge: root.badge
            onPicked: function(index) { root.tabPicked(index) }
            onSettingsRequested: root.settingsRequested()
        }

        Item {
            width: parent.width
            height: 48

            AppButton {
                id: prevDay
                x: -8
                theme: root.theme
                icon: "chevron_left"
                label: "Предыдущий день"
                onClicked: app.shiftSelectedDate(-1)
            }

            AppButton {
                id: dateButton
                x: root.landscape ? (parent.width - width) / 2 : prevDay.x + prevDay.width
                theme: root.theme
                sidePadding: 8
                role: "titleLarge"
                text: root.shortDateLabel(app.selectedDate)
                label: "Вернуться к сегодняшнему дню"
                content: root.isToday ? root.theme.primary : root.theme.textOnSurface
                onClicked: {
                    app.setSelectedDate(root.todayIso)
                    Qt.callLater(root.showNow)
                }
            }

            AppButton {
                id: nextDay
                x: root.landscape ? parent.width - width + 8 : dateButton.x + dateButton.width
                theme: root.theme
                icon: "chevron_right"
                label: "Следующий день"
                onClicked: app.shiftSelectedDate(1)
            }

            AppText {
                visible: !root.landscape && root.blockCount > 0
                anchors.right: syncButton.visible ? syncButton.left : parent.right
                anchors.rightMargin: syncButton.visible ? 0 : 4
                anchors.verticalCenter: parent.verticalCenter
                theme: root.theme
                role: "titleSmall"
                digits: true
                text: root.doneCount + " из " + root.blockCount
                color: root.theme.textOnSurfaceVariant
            }

            AppButton {
                id: syncButton
                visible: !root.landscape && app.calendars && app.calendars.length > 0
                anchors.right: parent.right
                anchors.rightMargin: -8
                theme: root.theme
                icon: "sync"
                label: "Обновить календари"
                onClicked: app.syncCalendars()

                RotationAnimation on rotation {
                    from: 0
                    to: 360
                    duration: 950
                    loops: Animation.Infinite
                    running: app.syncingCalendars
                    onStopped: syncButton.rotation = 0
                }
            }
        }

        Column {
            visible: root.landscape && root.blockCount > 0
            width: parent.width
            spacing: 4

            AppText {
                theme: root.theme
                role: "titleSmall"
                digits: true
                text: "Сделано " + root.doneCount + " из " + root.blockCount
                color: root.theme.textOnSurfaceVariant
            }

            WaveProgress {
                width: parent.width
                value: root.blockCount > 0 ? root.doneCount / root.blockCount : 0
                wavy: false
                tone: root.theme.primary
                rest: root.theme.track
            }
        }

        Flow {
            visible: root.allDayEvents.length > 0
            width: parent.width
            topPadding: 4
            bottomPadding: 4
            spacing: 8

            Repeater {
                model: root.allDayEvents

                Rectangle {
                    required property var modelData
                    height: 32
                    width: Math.min(pane.width, allDayText.implicitWidth + 24)
                    radius: root.theme.cornerS
                    color: root.theme.tonal(modelData.color ? Qt.color(modelData.color) : root.theme.primary)

                    AppText {
                        id: allDayText
                        x: 12
                        width: parent.width - 24
                        anchors.verticalCenter: parent.verticalCenter
                        theme: root.theme
                        role: "labelLarge"
                        text: modelData.title || ""
                        elide: Text.ElideRight
                    }
                }
            }
        }

        AppButton {
            visible: root.landscape && app.calendars && app.calendars.length > 0
            x: -8
            theme: root.theme
            icon: "sync"
            text: app.syncingCalendars ? "Обновляю календари" : "Обновить календари"
            sidePadding: 12
            enabled: !app.syncingCalendars
            onClicked: app.syncCalendars()
        }
    }

    ListView {
        id: timelineList
        x: root.landscape ? pane.x + pane.width + 16 : 16
        y: root.landscape ? root.insetTop + 12 : pane.y + pane.height + 4
        width: root.width - x - root.insetRight - (root.landscape ? 12 : 16)
        height: root.height - y - (root.landscape ? 0 : root.insetBottom)
        clip: true
        spacing: 6
        model: root.timelineItems
        header: Item { width: 1; height: root.landscape ? 0 : 4 }
        footer: Item { width: 1; height: root.landscape ? 12 + root.insetBottom : 88 }

        delegate: Item {
            id: entry
            required property var modelData
            required property int index
            readonly property var marker: root.nowMarker && root.nowMarker.index === index ? root.nowMarker : null
            readonly property real markerY: !marker ? 0
                : marker.place < 0 ? -timelineList.spacing / 2
                : marker.place > 0 ? height + timelineList.spacing / 2
                : Math.round(height * marker.part)
            readonly property bool isBlock: modelData.kind === "block"
            readonly property color tone: Qt.color(modelData.color || String(root.theme.primary))

            width: timelineList.width
            height: card.height

            Column {
                id: timeCol
                x: 0
                y: 14
                width: 52

                AppText {
                    theme: root.theme
                    role: "titleSmall"
                    digits: true
                    text: root.fmtMin(modelData.startMin)
                    color: modelData.done ? root.theme.textOnSurfaceVariant : root.theme.textOnSurface
                }

                AppText {
                    theme: root.theme
                    role: "bodyMedium"
                    digits: true
                    text: root.fmtMin(modelData.endMin)
                    color: root.theme.textOnSurfaceVariant
                }
            }

            ListRow {
                id: card
                x: 60
                width: parent.width - x
                height: Math.max(68, implicitTextHeight)
                readonly property real implicitTextHeight: titleText.implicitHeight + (noteText.visible ? noteText.implicitHeight : 0) + 28
                theme: root.theme
                fill: modelData.done ? root.theme.containerLow : root.theme.tonal(entry.tone)
                tappable: entry.isBlock
                Accessible.name: modelData.title + ", " + root.fmtMin(modelData.startMin) + "–" + root.fmtMin(modelData.endMin)
                onTapped: root.openEditBlock(modelData)
                onHeld: root.openEditBlock(modelData)

                leading: Column {
                    x: 4
                    width: card.width - 76
                    anchors.verticalCenter: parent ? parent.verticalCenter : undefined

                    AppText {
                        id: titleText
                        width: parent.width
                        theme: root.theme
                        role: "titleMedium"
                        text: modelData.title
                        color: modelData.done ? root.theme.textOnSurfaceVariant : root.theme.textOnSurface
                        font.strikeout: modelData.done
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }

                    AppText {
                        id: noteText
                        visible: modelData.subtitle !== ""
                        width: parent.width
                        theme: root.theme
                        role: "bodyMedium"
                        text: modelData.subtitle
                        color: root.theme.textOnSurfaceVariant
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }
                }

                CheckCircle {
                    visible: entry.isBlock
                    theme: root.theme
                    checked: modelData.done
                    tone: entry.tone
                    rim: entry.tone
                    label: "Сделано: " + modelData.title
                    onToggled: app.toggleBlockDone(modelData.id)
                }

                Item {
                    visible: !entry.isBlock
                    width: 48
                    height: 48

                    AmbientIcon {
                        anchors.centerIn: parent
                        name: "calendar"
                        size: 20
                        color: entry.tone
                    }
                }
            }

            Item {
                visible: entry.marker !== null
                x: 54
                y: entry.markerY - 1
                width: parent.width - x

                Rectangle {
                    width: entry.marker && entry.marker.place === 0 ? 18 : parent.width
                    height: 2
                    radius: 1
                    color: root.theme.error
                }

                Rectangle {
                    x: -5
                    y: -4
                    width: 10
                    height: 10
                    radius: 5
                    color: root.theme.error
                }
            }
        }
    }

    EmptyState {
        visible: root.timelineItems.length === 0
        width: Math.min(360, timelineList.width - 32)
        x: timelineList.x + (timelineList.width - width) / 2
        y: timelineList.y + (root.height - root.insetBottom - timelineList.y - height) / 2 - (root.landscape ? 0 : 24)
        theme: root.theme
        icon: "plan"
        title: "На этот день планов нет"
        note: "Добавьте первый блок или попросите чат разложить дела по времени"
    }

    AppButton {
        id: fab
        theme: root.theme
        kind: "fab"
        height: 56
        width: root.landscape ? pane.width : 56
        restRadius: 16
        pressRadius: 24
        icon: "plus"
        role: "titleMedium"
        text: root.landscape ? "Новый блок" : ""
        label: "Новый блок"
        x: root.landscape ? pane.x : root.width - root.insetRight - 16 - width
        y: root.height - root.insetBottom - (root.landscape ? 12 : 16) - height
        onClicked: root.openNewBlock()
    }

    component TimeStepper: Rectangle {
        id: stepper
        property int minutes: 0
        property string label: ""
        signal stepped(int delta)

        height: 72
        radius: root.theme.cornerL
        color: root.theme.containerHighest

        AppButton {
            x: stepper.width < 152 ? 0 : 4
            width: stepper.width < 152 ? 40 : 48
            anchors.verticalCenter: parent.verticalCenter
            theme: root.theme
            icon: "minus"
            label: stepper.label + ": на 15 минут раньше"
            content: root.theme.textOnSurface
            onClicked: stepper.stepped(-15)
        }

        Column {
            anchors.centerIn: parent

            AppText {
                anchors.horizontalCenter: parent.horizontalCenter
                theme: root.theme
                role: "bodySmall"
                text: stepper.label
                color: root.theme.textOnSurfaceVariant
            }

            AppText {
                anchors.horizontalCenter: parent.horizontalCenter
                theme: root.theme
                role: stepper.width < 152 ? "titleMedium" : "titleLarge"
                digits: true
                text: root.fmtMin(stepper.minutes)
            }
        }

        AppButton {
            anchors.right: parent.right
            anchors.rightMargin: stepper.width < 152 ? 0 : 4
            width: stepper.width < 152 ? 40 : 48
            anchors.verticalCenter: parent.verticalCenter
            theme: root.theme
            icon: "plus"
            label: stepper.label + ": на 15 минут позже"
            content: root.theme.textOnSurface
            onClicked: stepper.stepped(15)
        }
    }

    SheetDrawer {
        id: editor
        parent: root.sheetHost
        anchors.fill: parent
        z: 50
        safeBottom: root.sheetSafeBottom
        safeSide: root.sheetSafeSide
        theme: root.theme
        safeTop: root.insetTop
        fitContent: true
        contentHeight: editorBody.contentHeight + 16
        maxSheetWidth: root.landscape ? 840 : 640
        onOpenedChanged: {
            if (!opened)
                root.editorOpen = false
        }

        FormScroll {
            id: editorBody
            anchors.fill: parent
            anchors.leftMargin: 24
            anchors.rightMargin: 24
            contentWidth: width
            contentHeight: editorGrid.implicitHeight + 12
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Grid {
                id: editorGrid
                width: parent.width
                columns: root.landscape ? 2 : 1
                columnSpacing: 24
                rowSpacing: 16
                readonly property real cell: root.landscape ? (width - columnSpacing) / 2 : width

                Column {
                    width: editorGrid.cell
                    spacing: 12

                    Item {
                        width: parent.width
                        height: 40

                        AppText {
                            anchors.verticalCenter: parent.verticalCenter
                            theme: root.theme
                            role: "headlineSmall"
                            text: root.editId === "" ? "Новый блок" : "Блок"
                        }

                        AppButton {
                            visible: root.editId !== ""
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            theme: root.theme
                            icon: "trash"
                            label: "Удалить блок"
                            content: root.theme.error
                            onClicked: {
                                app.deleteBlock(root.editId)
                                root.editorOpen = false
                            }
                        }
                    }

                    AppField {
                        id: titleInput
                        width: parent.width
                        theme: root.theme
                        label: "Что делаем"
                        onAccepted: root.saveEditor()
                    }

                    AppField {
                        id: notesInput
                        width: parent.width
                        theme: root.theme
                        label: "Заметка"
                        onAccepted: root.saveEditor()
                    }

                    AppButton {
                        visible: root.landscape
                        width: parent.width
                        height: 56
                        theme: root.theme
                        kind: "filled"
                        role: "titleMedium"
                        enabled: titleInput.text.trim() !== ""
                        text: root.editId === "" ? "Добавить" : "Сохранить"
                        onClicked: root.saveEditor()
                    }
                }

                Column {
                    width: editorGrid.cell
                    spacing: 12

                    Row {
                        width: parent.width
                        spacing: 8

                        TimeStepper {
                            width: (parent.width - 8) / 2
                            label: "Начало"
                            minutes: root.editStartMin
                            onStepped: function(delta) {
                                var length = root.editEndMin - root.editStartMin
                                root.editStartMin = Math.max(0, Math.min(1425, root.editStartMin + delta))
                                root.editEndMin = Math.min(1440, root.editStartMin + length)
                            }
                        }

                        TimeStepper {
                            width: (parent.width - 8) / 2
                            label: "Конец"
                            minutes: root.editEndMin
                            onStepped: function(delta) {
                                root.editEndMin = Math.max(root.editStartMin + 15, Math.min(1440, root.editEndMin + delta))
                            }
                        }
                    }

                    Flow {
                        width: parent.width
                        spacing: 8

                        Repeater {
                            model: root.categories

                            AppButton {
                                id: chip
                                required property string modelData
                                readonly property color tone: root.theme.categoryColor(modelData)
                                readonly property bool active: root.editCategory === modelData
                                theme: root.theme
                                height: 40
                                sidePadding: 14
                                restRadius: active ? 20 : root.theme.cornerS
                                text: root.theme.categoryName(modelData)
                                container: active ? tone : root.theme.tonal(tone)
                                content: active ? (root.theme.isDark ? "#14151A" : "#FFFFFF") : root.theme.textOnSurface
                                onClicked: root.editCategory = modelData
                            }
                        }
                    }

                    AppButton {
                        visible: !root.landscape
                        width: parent.width
                        height: 56
                        theme: root.theme
                        kind: "filled"
                        role: "titleMedium"
                        enabled: titleInput.text.trim() !== ""
                        text: root.editId === "" ? "Добавить" : "Сохранить"
                        onClicked: root.saveEditor()
                    }
                }
            }
        }
    }
}
