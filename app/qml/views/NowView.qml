import QtQuick
import "../components"

Item {
    id: root

    required property var theme
    signal settingsRequested()

    readonly property bool landscape: width > height
    readonly property var stage: app.stage
    readonly property string kind: stage.state || "empty"
    readonly property var current: stage.current || ({})
    readonly property var upcoming: stage.upcoming || []
    readonly property bool counting: kind === "running" || kind === "waiting"
    readonly property color stageColor: {
        if (kind === "waiting")
            return theme.muted
        if (current.color)
            return current.color
        return theme.categoryColor(current.category || "deep")
    }
    readonly property string statusText: {
        if (kind === "waiting")
            return "До начала"
        if (kind === "running")
            return current.category === "rest" ? "Отдых" : "Сейчас"
        return ""
    }
    readonly property string untilText: {
        if (kind === "waiting")
            return "в " + current.startText
        if (kind === "running")
            return "до " + current.endText
        return ""
    }

    Rectangle {
        anchors.fill: parent
        color: root.theme.bg
    }

    DragHandler {
        target: null
        xAxis.enabled: false
        yAxis.enabled: true
        dragThreshold: 22
        onActiveChanged: {
            if (!active && translation.y < -42)
                root.settingsRequested()
        }
    }

    Column {
        anchors.centerIn: parent
        width: parent.width - 48
        spacing: 12
        visible: !root.counting

        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            text: root.kind === "finished" ? "План на сегодня закончен" : "На сегодня этапов нет"
            color: root.theme.text
            font.family: root.theme.fontFamily
            font.pixelSize: 22
        }

        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            visible: root.kind === "empty"
            text: "Добавьте блоки в план дня, и здесь пойдёт отсчёт"
            color: root.theme.muted
            font.family: root.theme.fontFamily
            font.pixelSize: 17
        }
    }

    Item {
        anchors.fill: parent
        anchors.topMargin: root.landscape ? 14 : 24
        anchors.leftMargin: 22
        anchors.rightMargin: 22
        anchors.bottomMargin: root.landscape ? 30 : 70
        visible: root.counting

        Item {
            id: header
            width: parent.width
            height: 28

            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: root.statusText
                color: root.stageColor
                font.family: root.theme.fontFamily
                font.pixelSize: 19
                font.weight: Font.Medium
            }

            Text {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: root.untilText
                color: root.theme.muted
                font.family: root.theme.fontFamily
                font.pixelSize: 19
                font.features: ({ "tnum": 1 })
            }
        }

        Text {
            id: title
            anchors.top: header.bottom
            anchors.topMargin: root.landscape ? 2 : 10
            width: parent.width
            text: root.current.title || ""
            color: root.theme.text
            font.family: root.theme.fontFamily
            font.pixelSize: root.landscape ? 20 : 25
            font.weight: Font.DemiBold
            wrapMode: Text.Wrap
            maximumLineCount: root.landscape ? 1 : 2
            elide: Text.ElideRight
        }

        FlipClockFace {
            id: face
            anchors.top: title.bottom
            anchors.topMargin: root.landscape ? 8 : 18
            width: parent.width
            height: root.landscape
                ? Math.max(80, parent.height - y - 62)
                : Math.min(parent.height * 0.3, width * 0.66)
            theme: root.theme
            forceHorizontal: true
            hourText: root.stage.leftText || "00"
            minuteText: root.stage.rightText || "00"
        }

        Text {
            id: unit
            anchors.top: face.bottom
            anchors.topMargin: 6
            anchors.horizontalCenter: parent.horizontalCenter
            visible: !root.landscape
            text: root.stage.unitText || ""
            color: root.theme.muted
            font.family: root.theme.fontFamily
            font.pixelSize: 14
        }

        Rectangle {
            id: track
            anchors.top: root.landscape ? face.bottom : unit.bottom
            anchors.topMargin: root.landscape ? 10 : 14
            width: parent.width
            height: 8
            radius: 4
            color: root.theme.track

            Rectangle {
                width: parent.width * (root.stage.progress || 0)
                height: parent.height
                radius: 4
                color: root.stageColor
            }
        }

        Text {
            anchors.top: track.bottom
            anchors.topMargin: 10
            width: parent.width
            visible: root.landscape
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            text: root.upcoming.length > 0
                ? "Потом в " + root.upcoming[0].startText + ": " + root.upcoming[0].title
                : "Это последний этап"
            color: root.theme.muted
            font.family: root.theme.fontFamily
            font.pixelSize: 16
        }

        Text {
            id: nextLabel
            anchors.top: track.bottom
            anchors.topMargin: 22
            visible: !root.landscape
            text: root.upcoming.length > 0 ? "Дальше" : "Это последний этап"
            color: root.theme.muted
            font.family: root.theme.fontFamily
            font.pixelSize: 16
        }

        ListView {
            id: nextList
            anchors.top: nextLabel.bottom
            anchors.topMargin: 10
            anchors.bottom: parent.bottom
            width: parent.width
            visible: !root.landscape
            clip: true
            spacing: 8
            model: root.upcoming.length

            delegate: Rectangle {
                required property int index
                readonly property var item: root.upcoming[index] || ({})
                width: nextList.width
                height: 50
                radius: 14
                color: root.theme.cardTop

                Rectangle {
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    width: 4
                    height: 24
                    radius: 2
                    color: item.color ? item.color : root.theme.categoryColor(item.category || "deep")
                }

                Text {
                    id: startLabel
                    x: 26
                    anchors.verticalCenter: parent.verticalCenter
                    text: item.startText || ""
                    color: root.theme.muted
                    font.family: root.theme.fontFamily
                    font.pixelSize: 16
                    font.features: ({ "tnum": 1 })
                }

                Text {
                    anchors.left: startLabel.right
                    anchors.leftMargin: 12
                    anchors.right: durationLabel.left
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: item.title || ""
                    color: root.theme.text
                    font.family: root.theme.fontFamily
                    font.pixelSize: 16
                    elide: Text.ElideRight
                }

                Text {
                    id: durationLabel
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    text: (item.durationMin || 0) + " мин"
                    color: root.theme.muted
                    font.family: root.theme.fontFamily
                    font.pixelSize: 15
                }
            }
        }
    }
}
