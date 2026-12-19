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

    readonly property var categoryIds: ["deep", "study", "meeting", "health", "admin", "rest"]

    readonly property string todayIso: {
        var d = new Date()
        var m = d.getMonth() + 1
        var day = d.getDate()
        return d.getFullYear() + "-" + (m < 10 ? "0" + m : m) + "-" + (day < 10 ? "0" + day : day)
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

    function fmtMin(m) {
        var clamped = Math.max(0, Math.min(1439, m))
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
        anchors.topMargin: Math.max(16, Math.round(parent.height * 0.028))
        anchors.leftMargin: 18
        anchors.rightMargin: 18
        height: 44

        Row {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4

            Rectangle {
                width: 34
                height: 34
                radius: 17
                color: prevArea.pressed ? root.theme.surfacePressed : "transparent"

                AmbientIcon {
                    anchors.centerIn: parent
                    name: "chevron_left"
                    size: 18
                    color: root.theme.muted
                }

                MouseArea {
                    id: prevArea
                    anchors.fill: parent
                    onClicked: app.shiftSelectedDate(-1)
                }
            }

            Rectangle {
                height: 32
                width: dateLabel.implicitWidth + 20
                radius: 16
                color: root.isToday ? root.theme.alpha(root.theme.accent, 0.16) : root.theme.cardTop
                border.color: root.isToday ? root.theme.alpha(root.theme.accent, 0.35) : root.theme.cardBorder
                border.width: 1

                Text {
                    id: dateLabel
                    anchors.centerIn: parent
                    text: root.shortDateLabel(app.selectedDate)
                    color: root.isToday ? root.theme.accent : root.theme.text
                    font.family: root.theme.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: app.setSelectedDate(root.todayIso)
                }
            }

            Rectangle {
                width: 34
                height: 34
                radius: 17
                color: nextArea.pressed ? root.theme.surfacePressed : "transparent"

                AmbientIcon {
                    anchors.centerIn: parent
                    name: "chevron_right"
                    size: 18
                    color: root.theme.muted
                }

                MouseArea {
                    id: nextArea
                    anchors.fill: parent
                    onClicked: app.shiftSelectedDate(1)
                }
            }
        }

        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

            Rectangle {
                width: 36
                height: 36
                radius: 18
                color: syncArea.pressed ? root.theme.surfacePressed : root.theme.cardTop
                border.color: root.theme.cardBorder
                border.width: 1

                AmbientIcon {
                    anchors.centerIn: parent
                    name: "sync"
                    size: 17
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
                    id: syncArea
                    anchors.fill: parent
                    onClicked: app.syncCalendars()
                }
            }

            Rectangle {
                width: 36
                height: 36
                radius: 18
                color: root.theme.accent
                scale: addArea.pressed ? 0.93 : 1.0

                Behavior on scale {
                    NumberAnimation { duration: 120 }
                }

                AmbientIcon {
                    anchors.centerIn: parent
                    name: "plus"
                    size: 18
                    color: root.theme.isDark ? "#0A0A0D" : "#FFFFFF"
                }

                MouseArea {
                    id: addArea
                    anchors.fill: parent
                    onClicked: root.openNewBlock()
                }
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
                height: 24
                width: allDayRow.implicitWidth + 16
                radius: 12
                color: root.theme.cardTop
                border.color: root.theme.alpha(modelData.color || root.theme.accent, 0.45)
                border.width: 1

                Row {
                    id: allDayRow
                    anchors.centerIn: parent
                    spacing: 6

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 6
                        height: 6
                        radius: 3
                        color: modelData.color || root.theme.accent
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData.title || ""
                        color: root.theme.text
                        font.family: root.theme.fontFamily
                        font.pixelSize: 11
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
        anchors.bottomMargin: 66
        anchors.leftMargin: 20
        anchors.rightMargin: 20
        clip: true
        spacing: 10
        model: root.timelineItems

        delegate: Item {
            required property var modelData
            width: timelineList.width
            height: Math.max(58, cardRect.implicitHeight)

            readonly property bool isBlock: modelData.kind === "block"
            readonly property color itemColor: modelData.color || root.theme.accent

            Column {
                id: timeCol
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: 46
                spacing: 2

                Text {
                    text: root.fmtMin(modelData.startMin)
                    color: modelData.done ? root.theme.muted : root.theme.text
                    font.family: root.theme.monoFamily
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    font.features: ({ "tnum": 1 })
                }

                Text {
                    text: root.fmtMin(modelData.endMin)
                    color: root.theme.muted
                    font.family: root.theme.monoFamily
                    font.pixelSize: 10
                    opacity: 0.72
                    font.features: ({ "tnum": 1 })
                }
            }

            Rectangle {
                id: railLine
                anchors.left: timeCol.right
                anchors.leftMargin: 10
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: 2
                radius: 1
                color: root.theme.alpha(itemColor, modelData.done ? 0.25 : 0.78)
            }

            Rectangle {
                id: cardRect
                anchors.left: railLine.right
                anchors.leftMargin: 12
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                implicitHeight: Math.max(54, contentCol.implicitHeight + 22)
                radius: 14
                color: isBlock
                    ? (modelData.done ? root.theme.alpha(root.theme.cardBottom, 0.75) : root.theme.cardTop)
                    : root.theme.alpha(itemColor, root.theme.isDark ? 0.11 : 0.10)
                border.color: isBlock
                    ? root.theme.cardBorder
                    : root.theme.alpha(itemColor, 0.30)
                border.width: 1
                opacity: modelData.done ? 0.56 : 1.0

                Column {
                    id: contentCol
                    anchors.left: parent.left
                    anchors.right: actionIcon.left
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 14
                    anchors.rightMargin: 10
                    spacing: 3

                    Text {
                        width: parent.width
                        text: modelData.title
                        color: root.theme.text
                        font.family: root.theme.fontFamily
                        font.pixelSize: 14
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
                        font.pixelSize: 11
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }
                }

                Item {
                    id: actionIcon
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    width: 24
                    height: 24

                    Rectangle {
                        visible: isBlock
                        anchors.centerIn: parent
                        width: 20
                        height: 20
                        radius: 10
                        color: modelData.done ? itemColor : "transparent"
                        border.color: modelData.done ? itemColor : root.theme.muted
                        border.width: 1.5

                        AmbientIcon {
                            visible: modelData.done
                            anchors.centerIn: parent
                            name: "check"
                            size: 13
                            color: root.theme.isDark ? "#0A0A0D" : "#FFFFFF"
                        }
                    }

                    AmbientIcon {
                        visible: !isBlock
                        anchors.centerIn: parent
                        name: "calendar"
                        size: 15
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
        }
    }

    Column {
        anchors.centerIn: parent
        spacing: 12
        visible: root.timelineItems.length === 0 && root.allDayEvents.length === 0
        opacity: 0.55

        AmbientIcon {
            anchors.horizontalCenter: parent.horizontalCenter
            name: "calendar"
            size: 32
            color: root.theme.muted
        }

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 40
            height: 40
            radius: 20
            color: root.theme.cardTop
            border.color: root.theme.cardBorder
            border.width: 1

            AmbientIcon {
                anchors.centerIn: parent
                name: "plus"
                size: 18
                color: root.theme.text
            }

            MouseArea {
                anchors.fill: parent
                onClicked: root.openNewBlock()
            }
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

    Rectangle {
        id: editorCard
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.editorOpen ? 24 : -420
        width: Math.min(parent.width - 28, 460)
        height: editorCol.implicitHeight + 36
        radius: 22
        color: root.theme.surfaceElevated
        border.color: root.theme.cardBorder
        border.width: 1
        visible: root.editorOpen || anchors.bottomMargin > -410
        z: 31

        Behavior on anchors.bottomMargin {
            NumberAnimation { duration: 280; easing.type: Easing.OutQuint }
        }

        Column {
            id: editorCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 18
            spacing: 12

            Item {
                width: parent.width
                height: 34

                Row {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    AmbientIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        name: root.editId === "" ? "plus" : "edit"
                        size: 17
                        color: root.theme.accent
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.editId === "" ? "New Block" : "Edit Block"
                        color: root.theme.text
                        font.family: root.theme.fontFamily
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                    }
                }

                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    Rectangle {
                        visible: root.editId !== ""
                        width: 32
                        height: 32
                        radius: 16
                        color: root.theme.alpha(root.theme.danger, 0.14)

                        AmbientIcon {
                            anchors.centerIn: parent
                            name: "trash"
                            size: 16
                            color: root.theme.danger
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: {
                                app.deleteBlock(root.editId)
                                root.editorOpen = false
                            }
                        }
                    }

                    Rectangle {
                        width: 32
                        height: 32
                        radius: 16
                        color: root.theme.cardBottom

                        AmbientIcon {
                            anchors.centerIn: parent
                            name: "close"
                            size: 16
                            color: root.theme.muted
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: root.editorOpen = false
                        }
                    }
                }
            }

            TextField {
                id: titleInput
                width: parent.width
                height: 42
                placeholderText: "Focus block"
                placeholderTextColor: root.theme.muted
                color: root.theme.text
                font.family: root.theme.fontFamily
                font.pixelSize: 14
                leftPadding: 14
                rightPadding: 14
                background: Rectangle {
                    radius: 12
                    color: root.theme.cardBottom
                    border.color: titleInput.activeFocus ? root.theme.accent : root.theme.cardBorder
                    border.width: 1
                }
                onAccepted: root.saveEditor()
            }

            Row {
                width: parent.width
                spacing: 10

                Rectangle {
                    width: (parent.width - 10) / 2
                    height: 42
                    radius: 12
                    color: root.theme.cardBottom
                    border.color: root.theme.cardBorder
                    border.width: 1

                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: 6
                        anchors.rightMargin: 6

                        Rectangle {
                            width: 30
                            height: 30
                            radius: 15
                            anchors.verticalCenter: parent.verticalCenter
                            color: "transparent"

                            AmbientIcon {
                                anchors.centerIn: parent
                                name: "chevron_left"
                                size: 15
                                color: root.theme.muted
                            }

                            MouseArea {
                                anchors.fill: parent
                                onClicked: {
                                    root.editStartMin = Math.max(0, root.editStartMin - 15)
                                    if (root.editEndMin <= root.editStartMin)
                                        root.editEndMin = Math.min(1440, root.editStartMin + 15)
                                }
                            }
                        }

                        Text {
                            width: parent.width - 60
                            anchors.verticalCenter: parent.verticalCenter
                            horizontalAlignment: Text.AlignHCenter
                            text: root.fmtMin(root.editStartMin)
                            color: root.theme.text
                            font.family: root.theme.monoFamily
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                        }

                        Rectangle {
                            width: 30
                            height: 30
                            radius: 15
                            anchors.verticalCenter: parent.verticalCenter
                            color: "transparent"

                            AmbientIcon {
                                anchors.centerIn: parent
                                name: "chevron_right"
                                size: 15
                                color: root.theme.muted
                            }

                            MouseArea {
                                anchors.fill: parent
                                onClicked: {
                                    root.editStartMin = Math.min(1425, root.editStartMin + 15)
                                    if (root.editEndMin <= root.editStartMin)
                                        root.editEndMin = Math.min(1440, root.editStartMin + 15)
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    width: (parent.width - 10) / 2
                    height: 42
                    radius: 12
                    color: root.theme.cardBottom
                    border.color: root.theme.cardBorder
                    border.width: 1

                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: 6
                        anchors.rightMargin: 6

                        Rectangle {
                            width: 30
                            height: 30
                            radius: 15
                            anchors.verticalCenter: parent.verticalCenter
                            color: "transparent"

                            AmbientIcon {
                                anchors.centerIn: parent
                                name: "chevron_left"
                                size: 15
                                color: root.theme.muted
                            }

                            MouseArea {
                                anchors.fill: parent
                                onClicked: root.editEndMin = Math.max(root.editStartMin + 15, root.editEndMin - 15)
                            }
                        }

                        Text {
                            width: parent.width - 60
                            anchors.verticalCenter: parent.verticalCenter
                            horizontalAlignment: Text.AlignHCenter
                            text: root.fmtMin(root.editEndMin)
                            color: root.theme.text
                            font.family: root.theme.monoFamily
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                        }

                        Rectangle {
                            width: 30
                            height: 30
                            radius: 15
                            anchors.verticalCenter: parent.verticalCenter
                            color: "transparent"

                            AmbientIcon {
                                anchors.centerIn: parent
                                name: "chevron_right"
                                size: 15
                                color: root.theme.muted
                            }

                            MouseArea {
                                anchors.fill: parent
                                onClicked: root.editEndMin = Math.min(1440, root.editEndMin + 15)
                            }
                        }
                    }
                }
            }

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 12

                Repeater {
                    model: root.categoryIds

                    Rectangle {
                        required property string modelData
                        readonly property bool selected: root.editCategory === modelData
                        width: 28
                        height: 28
                        radius: 14
                        color: root.theme.alpha(root.theme.categoryColor(modelData), selected ? 0.28 : 0.10)
                        border.color: selected ? root.theme.categoryColor(modelData) : "transparent"
                        border.width: 2

                        Rectangle {
                            anchors.centerIn: parent
                            width: 10
                            height: 10
                            radius: 5
                            color: root.theme.categoryColor(modelData)
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: root.editCategory = modelData
                        }
                    }
                }
            }

            TextField {
                id: notesInput
                width: parent.width
                height: 38
                placeholderText: "Notes"
                placeholderTextColor: root.theme.muted
                color: root.theme.text
                font.family: root.theme.fontFamily
                font.pixelSize: 13
                leftPadding: 14
                rightPadding: 14
                background: Rectangle {
                    radius: 12
                    color: root.theme.cardBottom
                    border.color: notesInput.activeFocus ? root.theme.accent : root.theme.cardBorder
                    border.width: 1
                }
            }

            Rectangle {
                width: parent.width
                height: 44
                radius: 22
                color: titleInput.text.trim() !== "" ? root.theme.accent : root.theme.cardBottom
                opacity: titleInput.text.trim() !== "" ? 1.0 : 0.5

                Row {
                    anchors.centerIn: parent
                    spacing: 6

                    AmbientIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        name: "check"
                        size: 18
                        color: titleInput.text.trim() !== ""
                            ? (root.theme.isDark ? "#0A0A0D" : "#FFFFFF")
                            : root.theme.muted
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: titleInput.text.trim() !== ""
                    onClicked: root.saveEditor()
                }
            }
        }
    }
}
