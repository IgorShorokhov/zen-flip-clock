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
    property bool covered: false
    signal settingsRequested()
    signal tabPicked(int index)
    signal blockRequested()

    readonly property bool landscape: width > height
    readonly property var stage: app.stage
    readonly property string kind: stage.state || "empty"
    readonly property var current: stage.current || ({})
    readonly property var upcoming: stage.upcoming || []
    readonly property bool counting: kind === "running" || kind === "waiting"
    readonly property color stageColor: {
        if (kind === "waiting")
            return theme.textOnSurfaceVariant
        return theme.categoryColor(current.category || "deep")
    }
    readonly property var units: (stage.unitText || "").split(" : ")
    readonly property string statusText: {
        if (kind === "waiting")
            return "Начнётся в " + (current.startText || "")
        if (kind === "running")
            return (current.category === "rest" ? "Отдых до " : "Идёт до ") + (current.endText || "")
        return ""
    }
    readonly property real paneWidth: landscape ? Math.min(280, (width - insetLeft - insetRight) * 0.36) : width - 32
    readonly property real mainX: landscape ? pane.x + pane.width + 16 : 16

    Rectangle {
        anchors.fill: parent
        color: root.theme.bg
    }

    DragHandler {
        target: null
        enabled: !root.landscape && !root.covered
        xAxis.enabled: false
        yAxis.enabled: true
        dragThreshold: 22
        onActiveChanged: {
            if (!active && translation.y < -42)
                root.settingsRequested()
        }
    }

    Column {
        id: pane
        x: root.insetLeft + (root.landscape ? 12 : 16)
        y: root.insetTop + (root.landscape ? 4 : 0)
        width: root.paneWidth

        PlanTabs {
            width: parent.width
            theme: root.theme
            currentIndex: 0
            gearVisible: !root.landscape
            badge: root.badge
            onPicked: function(index) { root.tabPicked(index) }
            onSettingsRequested: root.settingsRequested()
        }

        Item {
            width: 1
            height: root.landscape ? 4 : 8
        }

        Row {
            visible: root.counting
            width: parent.width
            spacing: 8

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 10
                height: 10
                radius: 5
                color: root.stageColor
            }

            AppText {
                width: parent.width - 18
                theme: root.theme
                role: "titleMedium"
                digits: true
                text: root.statusText
                color: root.stageColor
                elide: Text.ElideRight
            }
        }

        AppText {
            visible: root.counting
            width: parent.width
            theme: root.theme
            role: root.landscape ? "titleLarge" : "headlineSmall"
            strong: true
            text: root.current.title || ""
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
        }
    }

    FlipClockFace {
        id: face
        visible: root.counting
        x: root.mainX
        y: root.landscape ? root.insetTop + 12 : pane.y + pane.height + 16
        width: root.width - x - root.insetRight - (root.landscape ? 12 : 16)
        readonly property real room: root.height - root.insetBottom - y - 28
            - (root.landscape ? 12 : nextLabel.height + 28 + Math.min(3, root.upcoming.length) * 70)
        height: root.landscape || room > width * 1.06 ? room : Math.max(120, Math.min(width * 0.66, room))
        theme: root.theme
        forceHorizontal: root.landscape
        bottomLabel: root.units[0] || ""
        sideLabel: root.units[1] || ""
        hourText: root.stage.leftText || "00"
        minuteText: root.stage.rightText || "00"
    }

    WaveProgress {
        id: track
        visible: root.counting
        x: face.x
        y: face.y + face.height + 12
        width: face.width
        value: root.stage.progress || 0
        wavy: root.kind === "running"
        tone: root.kind === "running" ? root.stageColor : root.theme.outline
        rest: root.theme.track
    }

    AppText {
        id: nextLabel
        visible: root.counting
        x: pane.x
        y: root.landscape ? pane.y + pane.height + 12 : track.y + track.height + 12
        height: 28
        theme: root.theme
        role: "titleSmall"
        color: root.theme.textOnSurfaceVariant
        text: root.upcoming.length > 0 ? "Дальше" : "Это последний этап"
    }

    ListView {
        id: nextList
        visible: root.counting
        x: pane.x
        y: nextLabel.y + nextLabel.height
        width: pane.width
        height: root.height - y - root.insetBottom - (root.landscape ? 12 : 16)
        clip: true
        spacing: 2
        boundsBehavior: Flickable.StopAtBounds
        model: root.upcoming.length

        delegate: ListRow {
            required property int index
            readonly property var item: root.upcoming[index] || ({})
            width: nextList.width
            theme: root.theme
            first: index === 0
            last: index === root.upcoming.length - 1
            leadingSpace: 28
            title: item.title || ""
            titleLines: root.landscape ? 1 : 2
            note: (item.startText || "") + ", " + (item.durationMin || 0) + " мин"
            leading: Rectangle {
                x: 4
                anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                width: 10
                height: 10
                radius: 5
                color: root.theme.categoryColor(item.category || "deep")
            }
        }
    }

    EmptyState {
        visible: !root.counting
        width: Math.min(360, root.width - root.insetLeft - root.insetRight - (root.landscape ? root.paneWidth + 56 : 48))
        x: root.landscape
            ? root.mainX + (root.width - root.mainX - root.insetRight - width) / 2
            : (root.width - width) / 2
        y: root.insetTop + (root.height - root.insetTop - root.insetBottom - height) / 2
        theme: root.theme
        icon: root.kind === "finished" ? "check" : "plan"
        title: root.kind === "finished" ? "План на сегодня закончен" : "На сегодня ничего не запланировано"
        note: root.kind === "finished" ? "" : "Добавьте блок, и здесь пойдёт отсчёт"
        action: "Добавить блок"
        onTriggered: root.blockRequested()
    }
}
