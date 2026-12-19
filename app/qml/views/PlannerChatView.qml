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

    readonly property bool configured: app.hasApiKey && app.apiBaseUrl !== ""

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

    Item {
        id: topHeader
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: Math.max(16, Math.round(parent.height * 0.028))
        anchors.leftMargin: 18
        anchors.rightMargin: 18
        height: 44

        Rectangle {
            id: segToggle
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: 96
            height: 36
            radius: 18
            color: root.theme.cardTop
            border.color: root.theme.cardBorder
            border.width: 1

            Rectangle {
                width: 44
                height: 30
                radius: 15
                y: 3
                x: root.subTab === 0 ? 3 : 49
                color: root.theme.alpha(root.theme.accent, 0.22)

                Behavior on x {
                    NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                }
            }

            Row {
                anchors.fill: parent
                anchors.leftMargin: 3
                anchors.rightMargin: 3

                Item {
                    width: 45
                    height: 36

                    AmbientIcon {
                        anchors.centerIn: parent
                        name: "spark"
                        size: 16
                        color: root.subTab === 0 ? root.theme.accent : root.theme.muted
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: root.subTab = 0
                    }
                }

                Item {
                    width: 45
                    height: 36

                    AmbientIcon {
                        anchors.centerIn: parent
                        name: "check"
                        size: 16
                        color: root.subTab === 1 ? root.theme.accent : root.theme.muted
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: root.subTab = 1
                    }
                }
            }
        }

        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            Rectangle {
                visible: root.subTab === 0 && app.quotaRemaining >= 0 && app.quotaLimit >= 0
                anchors.verticalCenter: parent.verticalCenter
                height: 28
                width: quotaText.implicitWidth + 18
                radius: 14
                color: root.theme.cardTop
                border.color: root.theme.cardBorder
                border.width: 1

                Text {
                    id: quotaText
                    anchors.centerIn: parent
                    text: app.quotaRemaining + "/" + app.quotaLimit
                    color: app.quotaRemaining <= 5 ? root.theme.warning : root.theme.muted
                    font.family: root.theme.monoFamily
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    font.features: ({ "tnum": 1 })
                }
            }

            Rectangle {
                visible: root.subTab === 0 && (app.chatMessages && app.chatMessages.length > 0)
                anchors.verticalCenter: parent.verticalCenter
                width: 34
                height: 34
                radius: 17
                color: root.confirmClear ? root.theme.alpha(root.theme.danger, 0.22) : root.theme.cardTop
                border.color: root.confirmClear ? root.theme.danger : root.theme.cardBorder
                border.width: 1

                AmbientIcon {
                    anchors.centerIn: parent
                    name: "trash"
                    size: 16
                    color: root.confirmClear ? root.theme.danger : root.theme.muted
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        if (root.confirmClear) {
                            root.confirmClear = false
                            clearConfirmTimer.stop()
                            app.clearChatHistory()
                        } else {
                            root.confirmClear = true
                            clearConfirmTimer.restart()
                        }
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
        anchors.topMargin: 10
        anchors.bottomMargin: 64
        visible: root.subTab === 0

        Column {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -24
            spacing: 14
            visible: !root.configured && (!app.chatMessages || app.chatMessages.length === 0)

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 56
                height: 56
                radius: 28
                color: root.theme.cardTop
                border.color: root.theme.cardBorder
                border.width: 1

                AmbientIcon {
                    anchors.centerIn: parent
                    name: "key"
                    size: 24
                    color: root.theme.accent
                }
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "API Key"
                color: root.theme.muted
                font.family: root.theme.fontFamily
                font.pixelSize: 13
                font.weight: Font.Medium
            }

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                height: 40
                width: 48
                radius: 20
                color: root.theme.accent

                AmbientIcon {
                    anchors.centerIn: parent
                    name: "settings"
                    size: 18
                    color: root.theme.isDark ? "#0A0A0D" : "#FFFFFF"
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.settingsRequested()
                }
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

            onCountChanged: Qt.callLater(function() { msgList.positionViewAtEnd() })

            delegate: Item {
                required property var modelData
                readonly property bool isUser: modelData.role === "user"
                readonly property var actionsList: modelData.actions || []
                readonly property string appliedState: modelData.appliedState || "none"
                width: msgList.width
                height: bubbleCol.implicitHeight

                Column {
                    id: bubbleCol
                    width: Math.min(parent.width * 0.86, 460)
                    anchors.right: isUser ? parent.right : undefined
                    anchors.left: isUser ? undefined : parent.left
                    spacing: 6

                    Rectangle {
                        width: Math.min(bubbleCol.width, msgText.implicitWidth + 28)
                        height: msgText.implicitHeight + 20
                        radius: 16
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
                            width: Math.min(implicitWidth, bubbleCol.width - 28)
                            text: modelData.text || ""
                            color: root.theme.text
                            font.family: root.theme.fontFamily
                            font.pixelSize: 13
                            lineHeight: 1.32
                            wrapMode: Text.Wrap
                        }
                    }

                    Rectangle {
                        visible: !isUser && actionsList.length > 0
                        width: bubbleCol.width
                        height: proposalCol.implicitHeight + 22
                        radius: 16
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
                            anchors.margins: 12
                            spacing: 8

                            Repeater {
                                model: actionsList

                                Row {
                                    required property var modelData
                                    width: proposalCol.width
                                    spacing: 8

                                    AmbientIcon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        name: root.actionIcon(modelData.type || "")
                                        size: 14
                                        color: root.theme.accent
                                    }

                                    Text {
                                        width: parent.width - 22
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: modelData.summary || modelData.type || ""
                                        color: root.theme.text
                                        font.family: root.theme.fontFamily
                                        font.pixelSize: 12
                                        wrapMode: Text.Wrap
                                    }
                                }
                            }

                            Row {
                                anchors.right: parent.right
                                spacing: 8
                                visible: appliedState === "pending"

                                Rectangle {
                                    width: 34
                                    height: 30
                                    radius: 15
                                    color: root.theme.cardTop
                                    border.color: root.theme.cardBorder
                                    border.width: 1

                                    AmbientIcon {
                                        anchors.centerIn: parent
                                        name: "close"
                                        size: 14
                                        color: root.theme.muted
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        onClicked: app.dismissProposal(modelData.id)
                                    }
                                }

                                Rectangle {
                                    width: 44
                                    height: 30
                                    radius: 15
                                    color: root.theme.accent

                                    AmbientIcon {
                                        anchors.centerIn: parent
                                        name: "check"
                                        size: 15
                                        color: root.theme.isDark ? "#0A0A0D" : "#FFFFFF"
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        onClicked: app.applyProposal(modelData.id)
                                    }
                                }
                            }

                            AmbientIcon {
                                visible: appliedState === "applied" || appliedState === "dismissed"
                                anchors.right: parent.right
                                name: appliedState === "applied" ? "check" : "close"
                                size: 15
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
                    width: 7
                    height: 7
                    radius: 3.5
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
            height: errText.implicitHeight + 14
            radius: 12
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
                font.pixelSize: 12
                wrapMode: Text.Wrap
            }
        }

        Rectangle {
            id: composer
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            height: 48
            radius: 24
            color: root.theme.cardTop
            border.color: chatInput.activeFocus ? root.theme.alpha(root.theme.accent, 0.55) : root.theme.cardBorder
            border.width: 1

            TextField {
                id: chatInput
                anchors.left: parent.left
                anchors.right: sendBtn.left
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 16
                anchors.rightMargin: 8
                placeholderText: "..."
                placeholderTextColor: root.theme.muted
                color: root.theme.text
                font.family: root.theme.fontFamily
                font.pixelSize: 14
                background: null
                enabled: !app.chatBusy
                onAccepted: root.sendCurrent()
            }

            Rectangle {
                id: sendBtn
                anchors.right: parent.right
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                width: 36
                height: 36
                radius: 18
                color: (chatInput.text.trim() !== "" && !app.chatBusy) ? root.theme.accent : root.theme.cardBottom
                opacity: (chatInput.text.trim() !== "" && !app.chatBusy) ? 1.0 : 0.45

                AmbientIcon {
                    anchors.centerIn: parent
                    name: "send"
                    size: 16
                    color: (chatInput.text.trim() !== "" && !app.chatBusy)
                        ? (root.theme.isDark ? "#0A0A0D" : "#FFFFFF")
                        : root.theme.muted
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: chatInput.text.trim() !== "" && !app.chatBusy
                    onClicked: root.sendCurrent()
                }
            }
        }
    }

    Item {
        id: tasksPane
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: topHeader.bottom
        anchors.bottom: parent.bottom
        anchors.topMargin: 10
        anchors.bottomMargin: 64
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
                height: 50
                radius: 14
                color: modelData.done ? root.theme.alpha(root.theme.cardBottom, 0.72) : root.theme.cardTop
                border.color: root.theme.cardBorder
                border.width: 1
                opacity: modelData.done ? 0.56 : 1.0

                Rectangle {
                    id: checkCircle
                    anchors.left: parent.left
                    anchors.leftMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    width: 22
                    height: 22
                    radius: 11
                    color: modelData.done ? root.theme.accent : "transparent"
                    border.color: modelData.done ? root.theme.accent : root.priorityColor(modelData.priority || 1)
                    border.width: 1.8

                    AmbientIcon {
                        visible: !!modelData.done
                        anchors.centerIn: parent
                        name: "check"
                        size: 13
                        color: root.theme.isDark ? "#0A0A0D" : "#FFFFFF"
                    }

                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -8
                        onClicked: app.toggleTaskDone(modelData.id)
                    }
                }

                Text {
                    anchors.left: checkCircle.right
                    anchors.right: delTaskBtn.left
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 12
                    anchors.rightMargin: 8
                    text: modelData.title || ""
                    color: root.theme.text
                    font.family: root.theme.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.Medium
                    font.strikeout: !!modelData.done
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }

                Rectangle {
                    id: delTaskBtn
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    width: 30
                    height: 30
                    radius: 15
                    color: "transparent"

                    AmbientIcon {
                        anchors.centerIn: parent
                        name: "trash"
                        size: 15
                        color: root.theme.muted
                        opacity: 0.65
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: app.deleteTask(modelData.id)
                    }
                }
            }
        }

        Column {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -20
            spacing: 10
            visible: !app.tasks || app.tasks.length === 0
            opacity: 0.45

            AmbientIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                name: "check"
                size: 30
                color: root.theme.muted
            }
        }

        Rectangle {
            id: taskComposer
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            height: 48
            radius: 24
            color: root.theme.cardTop
            border.color: taskInput.activeFocus ? root.theme.alpha(root.theme.accent, 0.55) : root.theme.cardBorder
            border.width: 1

            Rectangle {
                id: prioBtn
                anchors.left: parent.left
                anchors.leftMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                width: 30
                height: 30
                radius: 15
                color: "transparent"

                Rectangle {
                    anchors.centerIn: parent
                    width: 10
                    height: 10
                    radius: 5
                    color: root.priorityColor(root.newTaskPriority)
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.newTaskPriority = (root.newTaskPriority % 3) + 1
                }
            }

            TextField {
                id: taskInput
                anchors.left: prioBtn.right
                anchors.right: addTaskBtn.left
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 4
                anchors.rightMargin: 8
                placeholderText: "+"
                placeholderTextColor: root.theme.muted
                color: root.theme.text
                font.family: root.theme.fontFamily
                font.pixelSize: 14
                background: null
                onAccepted: root.addCurrentTask()
            }

            Rectangle {
                id: addTaskBtn
                anchors.right: parent.right
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                width: 36
                height: 36
                radius: 18
                color: taskInput.text.trim() !== "" ? root.theme.accent : root.theme.cardBottom
                opacity: taskInput.text.trim() !== "" ? 1.0 : 0.45

                AmbientIcon {
                    anchors.centerIn: parent
                    name: "plus"
                    size: 18
                    color: taskInput.text.trim() !== ""
                        ? (root.theme.isDark ? "#0A0A0D" : "#FFFFFF")
                        : root.theme.muted
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: taskInput.text.trim() !== ""
                    onClicked: root.addCurrentTask()
                }
            }
        }
    }
}
