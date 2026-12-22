import QtQuick
import QtQuick.Controls
import "../components"

Item {
    id: root

    required property var theme
    signal settingsRequested()

    property bool editorOpen: false
    property string editId: ""
    property string editTitle: ""
    property int editStartMin: 600
    property int editEndMin: 660
    property string editCategory: "deep"
    property bool editDone: false
    property string editNotes: ""

    readonly property bool landscape: width > height
    readonly property var categories: [
        { id: "deep", name: "Deep work" },
        { id: "study", name: "Study" },
        { id: "meeting", name: "Meeting" },
        { id: "sport", name: "Sport" },
        { id: "health", name: "Health" },
        { id: "routine", name: "Routine" },
        { id: "rest", name: "Rest" },
        { id: "other", name: "Other" }
    ]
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
                color: evs[i].color || String(root.theme.accent),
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
        titleInput.forceActiveFocus()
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

    Rectangle {
        anchors.fill: parent
        color: root.theme.bg
    }

    Item {
        id: headerBar
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: root.landscape ? 12 : 22
        anchors.leftMargin: 10
        anchors.rightMargin: 16
        height: 52

        Row {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter

            IconButton {
                icon: "chevron_left"
                label: "Previous day"
                iconColor: root.theme.text
                onClicked: app.shiftSelectedDate(-1)
            }

            IconButton {
                implicitWidth: dateLabel.implicitWidth + 24
                label: dateLabel.text
                onClicked: app.setSelectedDate(root.todayIso)

                Text {
                    id: dateLabel
                    anchors.centerIn: parent
                    text: root.shortDateLabel(app.selectedDate)
                    color: root.isToday ? root.theme.accent : root.theme.text
                    font.family: root.theme.fontFamily
                    font.pixelSize: 21
                    font.weight: Font.DemiBold
                }
            }

            IconButton {
                icon: "chevron_right"
                label: "Next day"
                iconColor: root.theme.text
                onClicked: app.shiftSelectedDate(1)
            }
        }

        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            IconButton {
                visible: app.calendars && app.calendars.length > 0
                icon: "sync"
                label: "Sync calendars"
                iconColor: app.syncingCalendars ? root.theme.accent : root.theme.muted
                onClicked: app.syncCalendars()

                RotationAnimation on rotation {
                    from: 0
                    to: 360
                    duration: 950
                    loops: Animation.Infinite
                    running: app.syncingCalendars
                    onStopped: parent.rotation = 0
                }
            }

            IconButton {
                icon: "plus"
                label: "New Block"
                fill: root.theme.accent
                iconColor: root.theme.onAccent
                onClicked: root.openNewBlock()
            }
        }
    }

    Flow {
        id: allDayStrip
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: headerBar.bottom
        anchors.topMargin: 8
        anchors.leftMargin: 20
        anchors.rightMargin: 20
        spacing: 6
        visible: root.allDayEvents.length > 0

        Repeater {
            model: root.allDayEvents

            Rectangle {
                required property var modelData
                height: 36
                width: allDayRow.implicitWidth + 26
                radius: 18
                color: root.theme.cardTop
                border.color: root.theme.alpha(modelData.color || root.theme.accent, 0.45)
                border.width: 1

                Row {
                    id: allDayRow
                    anchors.centerIn: parent
                    spacing: 6

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 9
                        height: 9
                        radius: 4.5
                        color: modelData.color || root.theme.accent
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData.title || ""
                        color: root.theme.text
                        font.family: root.theme.fontFamily
                        font.pixelSize: 16
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }
                }
            }
        }
    }

    ListView {
        id: timelineList
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: allDayStrip.visible ? allDayStrip.bottom : headerBar.bottom
        anchors.bottom: parent.bottom
        anchors.topMargin: 12
        anchors.bottomMargin: root.landscape ? 26 : 70
        anchors.leftMargin: 18
        anchors.rightMargin: 16
        clip: true
        spacing: 10
        model: root.timelineItems
        header: Item { width: 1; height: 8 }
        footer: Item { width: 1; height: 8 }

        delegate: Item {
            id: entry
            required property var modelData
            required property int index
            readonly property var marker: root.nowMarker && root.nowMarker.index === index ? root.nowMarker : null
            readonly property real markerY: !marker ? 0
                : marker.place < 0 ? -timelineList.spacing / 2
                : marker.place > 0 ? height + timelineList.spacing / 2
                : Math.round(height * marker.part)
            width: timelineList.width
            height: cardRect.implicitHeight

            readonly property bool isBlock: modelData.kind === "block"
            readonly property color itemColor: modelData.color || root.theme.accent

            Column {
                id: timeCol
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: 56
                spacing: 3

                Text {
                    text: root.fmtMin(modelData.startMin)
                    color: modelData.done ? root.theme.muted : root.theme.text
                    font.family: root.theme.fontFamily
                    font.pixelSize: 18
                    font.weight: Font.Medium
                    font.features: ({ "tnum": 1 })
                }

                Text {
                    text: root.fmtMin(modelData.endMin)
                    color: root.theme.muted
                    font.family: root.theme.fontFamily
                    font.pixelSize: 15
                    font.features: ({ "tnum": 1 })
                }
            }

            Rectangle {
                id: railLine
                anchors.left: timeCol.right
                anchors.leftMargin: 10
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: 4
                radius: 2
                color: root.theme.alpha(itemColor, modelData.done ? 0.25 : 0.78)
            }

            Rectangle {
                id: cardRect
                anchors.left: railLine.right
                anchors.leftMargin: 12
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                implicitHeight: Math.max(68, contentCol.implicitHeight + 28)
                radius: 18
                color: isBlock
                    ? (modelData.done ? root.theme.alpha(root.theme.cardBottom, 0.75) : root.theme.cardTop)
                    : root.theme.alpha(itemColor, root.theme.isDark ? 0.11 : 0.10)
                border.color: isBlock
                    ? root.theme.cardBorder
                    : root.theme.alpha(itemColor, 0.30)
                border.width: 1
                opacity: modelData.done ? 0.56 : 1.0

                Rectangle {
                    visible: entry.marker !== null && entry.marker.place === 0
                    x: 0
                    y: entry.markerY - 1
                    width: parent.width
                    height: 2
                    color: root.theme.danger
                }

                Column {
                    id: contentCol
                    anchors.left: parent.left
                    anchors.right: actionIcon.left
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 16
                    anchors.rightMargin: 12
                    spacing: 4

                    Text {
                        width: parent.width
                        text: modelData.title
                        color: root.theme.text
                        font.family: root.theme.fontFamily
                        font.pixelSize: 18
                        font.weight: Font.Medium
                        font.strikeout: modelData.done
                        elide: Text.ElideRight
                        maximumLineCount: 2
                        wrapMode: Text.Wrap
                    }

                    Text {
                        visible: modelData.subtitle !== ""
                        width: parent.width
                        text: modelData.subtitle
                        color: root.theme.muted
                        font.family: root.theme.fontFamily
                        font.pixelSize: 15
                        elide: Text.ElideRight
                        maximumLineCount: 2
                        wrapMode: Text.Wrap
                    }
                }

                Item {
                    id: actionIcon
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    width: 30
                    height: 30

                    Rectangle {
                        visible: isBlock
                        anchors.centerIn: parent
                        width: 30
                        height: 30
                        radius: 15
                        color: modelData.done ? itemColor : "transparent"
                        border.color: modelData.done ? itemColor : root.theme.muted
                        border.width: 2

                        AmbientIcon {
                            visible: modelData.done
                            anchors.centerIn: parent
                            name: "check"
                            size: 20
                            color: root.theme.onAccent
                        }
                    }

                    AmbientIcon {
                        visible: !isBlock
                        anchors.centerIn: parent
                        name: "calendar"
                        size: 26
                        color: itemColor
                        opacity: 0.72
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: isBlock
                    onClicked: app.toggleBlockDone(modelData.id)
                    onPressAndHold: root.openEditBlock(modelData)
                }
            }

            Rectangle {
                visible: entry.marker !== null
                x: railLine.x
                y: entry.markerY - 1
                width: (entry.marker && entry.marker.place === 0 ? cardRect.x : entry.width) - x
                height: 2
                color: root.theme.danger

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    x: -3
                    width: 10
                    height: 10
                    radius: 5
                    color: root.theme.danger
                }
            }
        }
    }

    Column {
        anchors.centerIn: parent
        spacing: 18
        visible: root.timelineItems.length === 0 && root.allDayEvents.length === 0

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "На этот день ничего нет"
            color: root.theme.muted
            font.family: root.theme.fontFamily
            font.pixelSize: 18
        }

        IconButton {
            anchors.horizontalCenter: parent.horizontalCenter
            implicitWidth: 176
            implicitHeight: 56
            icon: "plus"
            text: "New Block"
            fontFamily: root.theme.fontFamily
            fill: root.theme.cardTop
            iconColor: root.theme.text
            onClicked: root.openNewBlock()
        }
    }

    Rectangle {
        anchors.fill: parent
        color: root.theme.backdrop
        visible: root.editorOpen
        opacity: root.editorOpen ? 1.0 : 0.0
        z: 30

        Behavior on opacity {
            NumberAnimation { duration: 180 }
        }

        MouseArea {
            anchors.fill: parent
            onClicked: root.editorOpen = false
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
        font.pixelSize: 18
        background: Rectangle {
            radius: 16
            color: root.theme.cardBottom
            border.color: field.activeFocus ? root.theme.accent : root.theme.cardBorder
            border.width: 1
        }
    }

    component TimeStepper: Rectangle {
        id: stepper
        property int minutes: 0
        property string label: ""
        signal stepped(int delta)

        height: 60
        radius: 16
        color: root.theme.cardBottom
        border.color: root.theme.cardBorder
        border.width: 1

        IconButton {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            icon: "chevron_left"
            label: stepper.label + " -15"
            iconColor: root.theme.text
            onClicked: stepper.stepped(-15)
        }

        Text {
            anchors.centerIn: parent
            text: root.fmtMin(stepper.minutes)
            color: root.theme.text
            font.family: root.theme.fontFamily
            font.pixelSize: 21
            font.weight: Font.Medium
            font.features: ({ "tnum": 1 })
        }

        IconButton {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            icon: "chevron_right"
            label: stepper.label + " +15"
            iconColor: root.theme.text
            onClicked: stepper.stepped(15)
        }
    }

    Rectangle {
        id: editorCard
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.editorOpen ? 12 : -height - 10
        width: Math.min(parent.width - 20, 560)
        height: Math.min(editorCol.implicitHeight + 36, parent.height - 24)
        radius: 26
        color: root.theme.surfaceElevated
        border.color: root.theme.cardBorder
        border.width: 1
        visible: root.editorOpen || anchors.bottomMargin > -height
        z: 31

        Behavior on anchors.bottomMargin {
            NumberAnimation { duration: 280; easing.type: Easing.OutQuint }
        }

        MouseArea {
            anchors.fill: parent
        }

        Flickable {
            anchors.fill: parent
            anchors.margins: 18
            contentWidth: width
            contentHeight: editorCol.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: editorCol
                width: parent.width
                spacing: 14

                Item {
                    width: parent.width
                    height: 52

                    Text {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.editId === "" ? "New Block" : "Edit Block"
                        color: root.theme.text
                        font.family: root.theme.fontFamily
                        font.pixelSize: 21
                        font.weight: Font.DemiBold
                    }

                    Row {
                        anchors.right: parent.right
                        spacing: 8

                        IconButton {
                            visible: root.editId !== ""
                            icon: "trash"
                            label: "Delete"
                            iconColor: root.theme.danger
                            onClicked: {
                                app.deleteBlock(root.editId)
                                root.editorOpen = false
                            }
                        }

                        IconButton {
                            icon: "close"
                            label: "Close"
                            iconColor: root.theme.muted
                            onClicked: root.editorOpen = false
                        }
                    }
                }

                Field {
                    id: titleInput
                    width: parent.width
                    placeholderText: "Focus block"
                    onAccepted: root.saveEditor()
                }

                Row {
                    width: parent.width
                    spacing: 10

                    TimeStepper {
                        width: (parent.width - 10) / 2
                        label: "Start"
                        minutes: root.editStartMin
                        onStepped: function(delta) {
                            root.editStartMin = Math.max(0, Math.min(1425, root.editStartMin + delta))
                            if (root.editEndMin <= root.editStartMin)
                                root.editEndMin = Math.min(1440, root.editStartMin + 15)
                        }
                    }

                    TimeStepper {
                        width: (parent.width - 10) / 2
                        label: "End"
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

                        IconButton {
                            id: chip
                            required property var modelData
                            readonly property bool selected: root.editCategory === modelData.id
                            readonly property color tone: root.theme.categoryColor(modelData.id)
                            implicitWidth: chipRow.implicitWidth + 30
                            implicitHeight: 44
                            label: modelData.name
                            fill: root.theme.alpha(tone, selected ? 0.26 : 0.0)
                            border.color: selected ? tone : root.theme.cardBorder
                            border.width: 1
                            onClicked: root.editCategory = modelData.id

                            Row {
                                id: chipRow
                                anchors.centerIn: parent
                                spacing: 8

                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 11
                                    height: 11
                                    radius: 5.5
                                    color: chip.tone
                                }

                                Text {
                                    text: chip.modelData.name
                                    color: root.theme.text
                                    font.family: root.theme.fontFamily
                                    font.pixelSize: 16
                                }
                            }
                        }
                    }
                }

                Field {
                    id: notesInput
                    width: parent.width
                    placeholderText: "Notes"
                }

                IconButton {
                    readonly property bool ready: titleInput.text.trim() !== ""
                    implicitWidth: parent.width
                    implicitHeight: 58
                    enabled: ready
                    icon: "check"
                    text: root.editId === "" ? "Add" : "Save"
                    fontFamily: root.theme.fontFamily
                    fill: ready ? root.theme.accent : root.theme.cardBottom
                    iconColor: ready ? root.theme.onAccent : root.theme.muted
                    onClicked: root.saveEditor()
                }
            }
        }
    }
}
