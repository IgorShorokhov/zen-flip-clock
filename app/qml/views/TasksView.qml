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
    signal settingsRequested()
    signal tabPicked(int index)

    property int newTaskPriority: 2

    readonly property bool landscape: width > height
    readonly property var tasks: app.tasks || []
    readonly property int openCount: tasks.filter(function(t) { return !t.done }).length
    readonly property real paneWidth: landscape ? Math.min(280, (width - insetLeft - insetRight) * 0.36) : width - 32

    function addCurrentTask() {
        var t = taskInput.text.trim()
        if (t === "")
            return
        app.addTask(t, newTaskPriority, app.selectedDate, 30)
        taskInput.text = ""
    }

    function priorityColor(p) {
        if (p >= 3)
            return root.theme.error
        if (p === 2)
            return root.theme.warning
        return root.theme.outline
    }

    function priorityName(p) {
        if (p >= 3)
            return "Важная"
        if (p === 2)
            return "Обычная"
        return "Не срочно"
    }

    function dateName(iso) {
        var parts = (iso || "").split("-")
        if (parts.length !== 3)
            return ""
        var months = ["янв", "фев", "мар", "апр", "мая", "июн", "июл", "авг", "сен", "окт", "ноя", "дек"]
        return parseInt(parts[2], 10) + " " + months[parseInt(parts[1], 10) - 1]
    }

    function noteFor(task) {
        var out = [priorityName(task.priority || 1)]
        if (task.dueDate)
            out.push("до " + dateName(task.dueDate))
        if (task.estMin > 0)
            out.push(task.estMin + " мин")
        return out.join(", ")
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
        spacing: root.landscape ? 12 : 4

        PlanTabs {
            width: parent.width
            theme: root.theme
            currentIndex: 2
            gearVisible: !root.landscape
            badge: root.badge
            onPicked: function(index) { root.tabPicked(index) }
            onSettingsRequested: root.settingsRequested()
        }

        AppText {
            visible: root.tasks.length > 0
            x: 4
            theme: root.theme
            role: "titleSmall"
            digits: true
            text: root.openCount > 0 ? "Осталось " + root.openCount + " из " + root.tasks.length : "Всё сделано"
            color: root.theme.textOnSurfaceVariant
        }
    }

    Item {
        id: composer
        x: pane.x
        y: root.landscape
            ? pane.y + pane.height + 12
            : root.height - root.insetBottom - 12 - height
        width: pane.width
        height: root.landscape ? 120 : 56

        AppField {
            id: taskInput
            width: parent.width - (root.landscape ? 0 : 120)
            x: root.landscape ? 0 : 60
            theme: root.theme
            label: "Новая задача"
            onAccepted: root.addCurrentTask()
        }

        AppButton {
            id: prioBtn
            y: root.landscape ? 64 : 0
            width: root.landscape ? parent.width - 64 : 56
            height: 56
            theme: root.theme
            kind: "surface"
            restRadius: 16
            icon: root.newTaskPriority === 1 ? "flag" : "flag_fill"
            text: root.landscape ? root.priorityName(root.newTaskPriority) : ""
            label: "Важность: " + root.priorityName(root.newTaskPriority)
            content: root.priorityColor(root.newTaskPriority)
            onClicked: root.newTaskPriority = (root.newTaskPriority % 3) + 1
        }

        AppButton {
            anchors.right: parent.right
            y: root.landscape ? 64 : 0
            width: 56
            height: 56
            theme: root.theme
            kind: "filled"
            restRadius: 16
            icon: "plus"
            label: "Добавить задачу"
            enabled: taskInput.text.trim() !== ""
            onClicked: root.addCurrentTask()
        }
    }

    ListView {
        id: tasksList
        x: root.landscape ? pane.x + pane.width + 16 : 16
        y: root.landscape ? root.insetTop + 12 : pane.y + pane.height + 8
        width: root.width - x - root.insetRight - (root.landscape ? 12 : 16)
        height: root.landscape ? root.height - y : composer.y - y - 12
        clip: true
        spacing: 2
        model: root.tasks
        footer: Item { width: 1; height: root.landscape ? 12 + root.insetBottom : 0 }

        delegate: ListRow {
            required property var modelData
            required property int index
            width: tasksList.width
            theme: root.theme
            fill: modelData.done ? root.theme.containerLow : root.theme.container
            first: index === 0
            last: index === root.tasks.length - 1
            leadingSpace: 48
            title: modelData.title || ""
            titleColor: modelData.done ? root.theme.textOnSurfaceVariant : root.theme.textOnSurface
            titleLines: 3
            struck: !!modelData.done
            note: modelData.done ? "" : root.noteFor(modelData)
            noteColor: modelData.priority >= 3 ? root.theme.error : root.theme.textOnSurfaceVariant

            leading: CheckCircle {
                x: -4
                anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                theme: root.theme
                checked: !!modelData.done
                rim: root.priorityColor(modelData.priority || 1)
                label: "Сделано: " + (modelData.title || "")
                onToggled: app.toggleTaskDone(modelData.id)
            }

            AppButton {
                theme: root.theme
                icon: "trash"
                iconSize: 20
                label: "Удалить задачу"
                onClicked: app.deleteTask(modelData.id)
            }
        }
    }

    EmptyState {
        visible: root.tasks.length === 0
        width: Math.min(360, tasksList.width - 32)
        x: tasksList.x + (tasksList.width - width) / 2
        y: tasksList.y + (tasksList.height - height) / 2
        theme: root.theme
        icon: "tasks"
        title: "Задач пока нет"
        note: "Запишите дело, у которого ещё нет времени в плане"
    }
}
