import QtQuick
import QtQuick.Controls
import "../components"

Item {
    id: root

    required property var theme
    signal settingsRequested()

    property int subTab: 0
    property bool confirmClear: false
    property int newTaskPriority: 2

    readonly property bool configured: app.paired
    readonly property bool landscape: width > height

    function sendCurrent() {
        var t = chatInput.text.trim()
        if (t === "" || app.chatBusy)
            return
        chatInput.text = ""
        app.sendChatMessage(t)
    }

    function addCurrentTask() {
        var t = taskInput.text.trim()
        if (t === "")
            return
        app.addTask(t, newTaskPriority, app.selectedDate, 30)
        taskInput.text = ""
    }

    function actionIcon(type) {
        if (type === "add_block" || type === "update_block")
            return "calendar"
        if (type === "delete_block" || type === "delete_task")
            return "trash"
        if (type === "add_task" || type === "toggle_task")
            return "check"
        return "spark"
    }

    function priorityColor(p) {
        if (p >= 3)
            return root.theme.danger
        if (p === 2)
            return root.theme.warning
        return root.theme.muted
    }

    Timer {
        id: clearConfirmTimer
        interval: 2800
        onTriggered: root.confirmClear = false
    }

    Rectangle {
        anchors.fill: parent
        color: root.theme.bg
    }

    component Tab: Item {
        id: tab
        property int place: 0
        property string title: ""
        readonly property bool active: root.subTab === place

        width: 92
        height: 48
        Accessible.role: Accessible.PageTab
        Accessible.name: title

        Text {
            anchors.centerIn: parent
            text: tab.title
            color: tab.active ? root.theme.accent : root.theme.muted
            font.family: root.theme.fontFamily
            font.pixelSize: 17
            font.weight: Font.DemiBold
        }

        MouseArea {
            anchors.fill: parent
            onClicked: root.subTab = tab.place
        }
    }

    Item {
        id: topHeader
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: root.landscape ? 12 : 22
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        height: 52

        Rectangle {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: 192
            height: 52
            radius: 26
            color: root.theme.cardTop

            Rectangle {
                width: 92
                height: 44
                radius: 22
                y: 4
                x: 4 + root.subTab * 92
                color: root.theme.alpha(root.theme.accent, 0.20)

                Behavior on x {
                    NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                }
            }

            Row {
                anchors.centerIn: parent

                Tab { title: "Chat" }
                Tab { place: 1; title: "Tasks" }
            }
        }

        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 10
            visible: root.subTab === 0

            Text {
                visible: root.configured && app.quotaRemaining >= 0 && app.quotaLimit >= 0
                anchors.verticalCenter: parent.verticalCenter
                text: app.quotaRemaining + "/" + app.quotaLimit
                color: app.quotaRemaining <= 5 ? root.theme.warning : root.theme.muted
                font.family: root.theme.fontFamily
                font.pixelSize: 16
                font.features: ({ "tnum": 1 })
            }

            IconButton {
                visible: app.chatMessages && app.chatMessages.length > 0
                icon: "trash"
                label: "Clear chat"
                fill: root.confirmClear ? root.theme.alpha(root.theme.danger, 0.22) : "transparent"
                iconColor: root.confirmClear ? root.theme.danger : root.theme.muted
                onClicked: {
                    root.confirmClear = !root.confirmClear
                    if (root.confirmClear) {
                        clearConfirmTimer.restart()
                    } else {
                        clearConfirmTimer.stop()
                        app.clearChatHistory()
                    }
                }
            }
        }
    }

    Item {
        id: chatPane
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: topHeader.bottom
        anchors.bottom: parent.bottom
        anchors.topMargin: 12
        anchors.bottomMargin: root.landscape ? 26 : 70
        visible: root.subTab === 0

        Column {
            anchors.centerIn: parent
            width: Math.min(parent.width - 48, 420)
            spacing: 20
            visible: !root.configured && (!app.chatMessages || app.chatMessages.length === 0)

            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: "Вставьте ссылку, чтобы подключить планировщик"
                color: root.theme.text
                font.family: root.theme.fontFamily
                font.pixelSize: 20
            }

            IconButton {
                anchors.horizontalCenter: parent.horizontalCenter
                implicitWidth: 190
                implicitHeight: 58
                icon: "key"
                text: "Подключить"
                fontFamily: root.theme.fontFamily
                fill: root.theme.accent
                iconColor: root.theme.onAccent
                onClicked: root.settingsRequested()
            }
        }

        Column {
            anchors.centerIn: parent
            width: Math.min(parent.width - 48, 420)
            visible: root.configured && (!app.chatMessages || app.chatMessages.length === 0)

            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: "Напишите, что нужно успеть, и планировщик разложит это по времени"
                color: root.theme.muted
                font.family: root.theme.fontFamily
                font.pixelSize: 18
                lineHeight: 1.25
            }
        }

        ListView {
            id: msgList
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: errorBanner.visible ? errorBanner.top : composer.top
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            anchors.bottomMargin: 8
            clip: true
            spacing: 10
            model: app.chatMessages
            visible: root.configured || (app.chatMessages && app.chatMessages.length > 0)

            property bool stick: true

            function toEnd() {
                if (stick)
                    positionViewAtEnd()
            }

            onCountChanged: {
                stick = true
                Qt.callLater(toEnd)
            }
            onContentHeightChanged: Qt.callLater(toEnd)
            onHeightChanged: Qt.callLater(toEnd)
            onMovementEnded: stick = atYEnd

            delegate: Item {
                required property var modelData
                readonly property bool isUser: modelData.role === "user"
                readonly property var actionsList: modelData.actions || []
                readonly property string appliedState: modelData.appliedState || "none"
                readonly property string messageId: modelData.id || ""
                readonly property bool fromClaude: appliedState === "remote" || appliedState === "undone"
                width: msgList.width
                height: bubbleCol.implicitHeight

                Column {
                    id: bubbleCol
                    width: Math.floor(Math.min(parent.width * 0.90, 560))
                    anchors.right: isUser ? parent.right : undefined
                    anchors.left: isUser ? undefined : parent.left
                    spacing: 6

                    Rectangle {
                        width: Math.min(bubbleCol.width, msgText.implicitWidth + 32)
                        height: msgText.implicitHeight + 26
                        radius: 20
                        color: isUser
                            ? root.theme.alpha(root.theme.accent, 0.22)
                            : root.theme.cardTop
                        border.color: isUser
                            ? root.theme.alpha(root.theme.accent, 0.36)
                            : root.theme.cardBorder
                        border.width: 1
                        anchors.right: isUser ? parent.right : undefined

                        Text {
                            id: msgText
                            anchors.centerIn: parent
                            width: Math.min(implicitWidth, bubbleCol.width - 32)
                            text: modelData.text || ""
                            color: root.theme.text
                            font.family: root.theme.fontFamily
                            font.pixelSize: 17
                            lineHeight: 1.28
                            wrapMode: Text.Wrap
                        }
                    }

                    Row {
                        visible: fromClaude
                        spacing: 10

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: appliedState === "undone" ? "Claude, отменено" : "Claude изменил план"
                            color: root.theme.muted
                            font.family: root.theme.fontFamily
                            font.pixelSize: 15
                        }

                        IconButton {
                            visible: appliedState === "remote"
                            implicitWidth: 124
                            implicitHeight: 44
                            text: "Отменить"
                            fontFamily: root.theme.fontFamily
                            fill: root.theme.cardTop
                            iconColor: root.theme.text
                            onClicked: app.undoEdit(messageId)
                        }
                    }

                    Rectangle {
                        visible: !isUser && actionsList.length > 0
                        width: bubbleCol.width
                        height: proposalCol.implicitHeight + 32
                        radius: 20
                        color: root.theme.cardBottom
                        border.color: appliedState === "applied"
                            ? root.theme.alpha(root.theme.success, 0.45)
                            : root.theme.cardBorder
                        border.width: 1

                        Column {
                            id: proposalCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 16
                            spacing: 12

                            Repeater {
                                model: actionsList

                                Row {
                                    required property var modelData
                                    width: proposalCol.width
                                    spacing: 12

                                    AmbientIcon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        name: root.actionIcon(modelData.type || "")
                                        size: 24
                                        color: root.theme.accent
                                    }

                                    Text {
                                        width: parent.width - 36
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: modelData.summary || modelData.type || ""
                                        color: root.theme.text
                                        font.family: root.theme.fontFamily
                                        font.pixelSize: 17
                                        wrapMode: Text.Wrap
                                    }
                                }
                            }

                            Row {
                                width: parent.width
                                spacing: 10
                                visible: appliedState === "pending"

                                IconButton {
                                    implicitWidth: 56
                                    icon: "close"
                                    label: "Dismiss"
                                    fill: root.theme.cardTop
                                    iconColor: root.theme.muted
                                    onClicked: app.dismissProposal(messageId)
                                }

                                IconButton {
                                    implicitWidth: parent.width - 66
                                    icon: "check"
                                    text: "Добавить в план"
                                    fontFamily: root.theme.fontFamily
                                    fill: root.theme.accent
                                    iconColor: root.theme.onAccent
                                    onClicked: app.applyProposal(messageId)
                                }
                            }

                            AmbientIcon {
                                visible: appliedState === "applied" || appliedState === "dismissed"
                                anchors.right: parent.right
                                name: appliedState === "applied" ? "check" : "close"
                                size: 24
                                color: appliedState === "applied" ? root.theme.success : root.theme.muted
                            }
                        }
                    }
                }
            }
        }

        Row {
            anchors.left: parent.left
            anchors.leftMargin: 22
            anchors.bottom: errorBanner.visible ? errorBanner.top : composer.top
            anchors.bottomMargin: 10
            spacing: 6
            visible: app.chatBusy

            Repeater {
                model: 3

                Rectangle {
                    required property int index
                    width: 10
                    height: 10
                    radius: 5
                    color: root.theme.accent
                    opacity: 0.35

                    SequentialAnimation on opacity {
                        loops: Animation.Infinite
                        running: app.chatBusy
                        PauseAnimation { duration: index * 180 }
                        NumberAnimation { to: 1.0; duration: 320 }
                        NumberAnimation { to: 0.3; duration: 320 }
                    }
                }
            }
        }

        Rectangle {
            id: errorBanner
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: composer.top
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            anchors.bottomMargin: 8
            height: errText.implicitHeight + 24
            radius: 18
            visible: app.chatError !== ""
            color: root.theme.alpha(root.theme.danger, 0.14)
            border.color: root.theme.alpha(root.theme.danger, 0.42)
            border.width: 1

            Text {
                id: errText
                anchors.centerIn: parent
                width: parent.width - 24
                text: app.chatError
                color: root.theme.danger
                font.family: root.theme.fontFamily
                font.pixelSize: 16
                wrapMode: Text.Wrap
            }
        }

        Rectangle {
            id: composer
            visible: root.configured
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            height: 60
            radius: 30
            color: root.theme.cardTop
            border.color: chatInput.activeFocus ? root.theme.alpha(root.theme.accent, 0.55) : root.theme.cardBorder
            border.width: 1

            TextField {
                id: chatInput
                anchors.left: parent.left
                anchors.right: sendBtn.left
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 20
                anchors.rightMargin: 8
                placeholderText: "Что спланировать?"
                placeholderTextColor: root.theme.muted
                color: root.theme.text
                font.family: root.theme.fontFamily
                font.pixelSize: 18
                background: null
                enabled: !app.chatBusy
                onAccepted: root.sendCurrent()
            }

            IconButton {
                id: sendBtn
                readonly property bool ready: chatInput.text.trim() !== "" && !app.chatBusy
                anchors.right: parent.right
                anchors.rightMargin: 4
                anchors.verticalCenter: parent.verticalCenter
                enabled: ready
                icon: "send"
                label: "Send"
                fill: ready ? root.theme.accent : "transparent"
                iconColor: ready ? root.theme.onAccent : root.theme.muted
                onClicked: root.sendCurrent()
            }
        }
    }

    Item {
        id: tasksPane
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: topHeader.bottom
        anchors.bottom: parent.bottom
        anchors.topMargin: 12
        anchors.bottomMargin: root.landscape ? 26 : 70
        visible: root.subTab === 1

        ListView {
            id: tasksList
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: taskComposer.top
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            anchors.bottomMargin: 10
            clip: true
            spacing: 8
            model: app.tasks

            delegate: Rectangle {
                required property var modelData
                width: tasksList.width
                height: Math.max(64, taskTitle.implicitHeight + 30)
                radius: 18
                color: modelData.done ? root.theme.alpha(root.theme.cardBottom, 0.72) : root.theme.cardTop
                border.color: root.theme.cardBorder
                border.width: 1
                opacity: modelData.done ? 0.56 : 1.0

                Rectangle {
                    id: checkCircle
                    anchors.left: parent.left
                    anchors.leftMargin: 18
                    anchors.verticalCenter: parent.verticalCenter
                    width: 30
                    height: 30
                    radius: 15
                    color: modelData.done ? root.theme.accent : "transparent"
                    border.color: modelData.done ? root.theme.accent : root.priorityColor(modelData.priority || 1)
                    border.width: 2

                    AmbientIcon {
                        visible: !!modelData.done
                        anchors.centerIn: parent
                        name: "check"
                        size: 20
                        color: root.theme.onAccent
                    }

                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -12
                        onClicked: app.toggleTaskDone(modelData.id)
                    }
                }

                Text {
                    id: taskTitle
                    anchors.left: checkCircle.right
                    anchors.right: delTaskBtn.left
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 16
                    anchors.rightMargin: 4
                    text: modelData.title || ""
                    color: root.theme.text
                    font.family: root.theme.fontFamily
                    font.pixelSize: 18
                    font.weight: Font.Medium
                    font.strikeout: !!modelData.done
                    elide: Text.ElideRight
                    maximumLineCount: 3
                    wrapMode: Text.Wrap
                }

                IconButton {
                    id: delTaskBtn
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    icon: "trash"
                    label: "Delete"
                    iconSize: 24
                    iconColor: root.theme.muted
                    onClicked: app.deleteTask(modelData.id)
                }
            }
        }

        Text {
            anchors.centerIn: parent
            visible: !app.tasks || app.tasks.length === 0
            text: "Задач пока нет"
            color: root.theme.muted
            font.family: root.theme.fontFamily
            font.pixelSize: 18
        }

        Rectangle {
            id: taskComposer
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            height: 60
            radius: 30
            color: root.theme.cardTop
            border.color: taskInput.activeFocus ? root.theme.alpha(root.theme.accent, 0.55) : root.theme.cardBorder
            border.width: 1

            IconButton {
                id: prioBtn
                anchors.left: parent.left
                anchors.leftMargin: 4
                anchors.verticalCenter: parent.verticalCenter
                label: "Priority"
                onClicked: root.newTaskPriority = (root.newTaskPriority % 3) + 1

                Rectangle {
                    anchors.centerIn: parent
                    width: 18
                    height: 18
                    radius: 9
                    color: root.priorityColor(root.newTaskPriority)
                }
            }

            TextField {
                id: taskInput
                anchors.left: prioBtn.right
                anchors.right: addTaskBtn.left
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 4
                anchors.rightMargin: 8
                placeholderText: "Новая задача"
                placeholderTextColor: root.theme.muted
                color: root.theme.text
                font.family: root.theme.fontFamily
                font.pixelSize: 18
                background: null
                onAccepted: root.addCurrentTask()
            }

            IconButton {
                id: addTaskBtn
                readonly property bool ready: taskInput.text.trim() !== ""
                anchors.right: parent.right
                anchors.rightMargin: 4
                anchors.verticalCenter: parent.verticalCenter
                enabled: ready
                icon: "plus"
                label: "Add task"
                fill: ready ? root.theme.accent : "transparent"
                iconColor: ready ? root.theme.onAccent : root.theme.muted
                onClicked: root.addCurrentTask()
            }
        }
    }
}
