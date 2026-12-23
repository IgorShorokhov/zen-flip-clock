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
    signal settingsRequested(string section)

    property bool confirmClear: false

    readonly property bool configured: app.paired
    readonly property bool landscape: width > height
    readonly property var messages: app.chatMessages || []
    readonly property bool blank: messages.length === 0
    readonly property string quotaText: configured && app.quotaRemaining >= 0 && app.quotaLimit >= 0
        ? "Осталось " + app.quotaRemaining + " из " + app.quotaLimit + " запросов"
        : ""
    readonly property real paneWidth: landscape ? 200 : width - 32
    readonly property real feedX: landscape ? insetLeft + 12 + paneWidth + 16 : 16
    readonly property real feedWidth: width - feedX - insetRight - (landscape ? 12 : 16)

    function sendCurrent() {
        var t = chatInput.text.trim()
        if (t === "" || app.chatBusy)
            return
        chatInput.text = ""
        app.sendChatMessage(t)
    }

    function clearTapped() {
        confirmClear = !confirmClear
        if (confirmClear) {
            clearConfirmTimer.restart()
        } else {
            clearConfirmTimer.stop()
            app.clearChatHistory()
        }
    }

    function actionIcon(type) {
        if (type === "add_block" || type === "update_block")
            return "plan"
        if (type === "delete_block" || type === "delete_task")
            return "trash"
        if (type === "add_task" || type === "toggle_task")
            return "tasks"
        return "spark"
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

    TopBar {
        id: topBar
        visible: !root.landscape
        x: 16
        y: root.insetTop
        width: root.width - 32
        theme: root.theme
        title: "Чат"
        subtitle: root.quotaText
        badge: root.badge
        onSettingsRequested: root.settingsRequested("")

        AppButton {
            visible: !root.blank
            theme: root.theme
            kind: root.confirmClear ? "danger" : "standard"
            icon: "trash"
            text: root.confirmClear ? "Очистить" : ""
            label: "Очистить чат"
            onClicked: root.clearTapped()
        }
    }

    Column {
        visible: root.landscape
        x: root.insetLeft + 12
        y: root.insetTop + 12
        width: root.paneWidth
        spacing: 4

        AppText {
            x: 4
            theme: root.theme
            role: "titleLarge"
            text: "Чат"
        }

        AppText {
            x: 4
            width: parent.width - 4
            visible: root.quotaText !== ""
            theme: root.theme
            role: "bodyMedium"
            digits: true
            wrapMode: Text.Wrap
            color: root.theme.textOnSurfaceVariant
            text: root.quotaText
        }
    }

    AppButton {
        visible: root.landscape && !root.blank
        x: root.insetLeft + 12
        y: root.height - root.insetBottom - 12 - height
        width: root.paneWidth
        height: 56
        theme: root.theme
        kind: root.confirmClear ? "danger" : "surface"
        restRadius: 16
        icon: "trash"
        text: root.confirmClear ? "Точно?" : "Очистить чат"
        onClicked: root.clearTapped()
    }

    EmptyState {
        visible: root.blank
        width: Math.min(360, root.feedWidth - 32)
        x: root.feedX + (root.feedWidth - width) / 2
        y: msgList.y + (msgList.height - height) / 2
        theme: root.theme
        icon: "spark"
        title: root.configured ? "Что нужно успеть?" : "Планировщик не подключён"
        note: root.configured
            ? "Напишите дела своими словами, и они разложатся по времени"
            : "Вставьте ссылку, которую вам прислали, и чат заработает"
        action: root.configured ? "" : "Подключить"
        onTriggered: root.settingsRequested("planner")
    }

    ListView {
        id: msgList
        x: root.feedX
        y: root.landscape ? root.insetTop : topBar.y + topBar.height
        width: root.feedWidth
        height: errorBanner.y - y - 8
        clip: true
        spacing: 12
        model: root.messages
        header: Item { width: 1; height: 12 }
        footer: Item {
            width: 1
            height: app.chatBusy ? 44 : 4

            Row {
                visible: app.chatBusy
                x: 16
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                Repeater {
                    model: 3

                    Rectangle {
                        required property int index
                        width: 10
                        height: 10
                        radius: 5
                        color: root.theme.primary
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
        }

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
            id: message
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
                width: Math.floor(Math.min(parent.width * (message.isUser ? 0.84 : 0.94), 560))
                x: message.isUser ? parent.width - width : 0
                spacing: 2

                Rectangle {
                    x: message.isUser ? bubbleCol.width - width : 0
                    width: message.actionsList.length > 0 ? bubbleCol.width : Math.min(bubbleCol.width, msgText.implicitWidth + 32)
                    height: msgText.implicitHeight + 24
                    topLeftRadius: 20
                    topRightRadius: 20
                    bottomLeftRadius: message.isUser ? 20 : 4
                    bottomRightRadius: message.isUser ? 4 : (message.actionsList.length > 0 ? 4 : 20)
                    color: message.isUser ? root.theme.primaryContainer : root.theme.container

                    AppText {
                        id: msgText
                        x: 16
                        y: 12
                        width: Math.min(implicitWidth, bubbleCol.width - 32)
                        theme: root.theme
                        role: "bodyLarge"
                        text: message.modelData.text || ""
                        color: message.isUser ? root.theme.textOnPrimaryContainer : root.theme.textOnSurface
                        wrapMode: Text.Wrap
                    }
                }

                Row {
                    visible: message.fromClaude
                    spacing: 4

                    AppText {
                        height: 48
                        leftPadding: 4
                        theme: root.theme
                        role: "bodyMedium"
                        text: message.appliedState === "undone" ? "Правка Claude отменена" : "Claude изменил план"
                        color: root.theme.textOnSurfaceVariant
                    }

                    AppButton {
                        visible: message.appliedState === "remote"
                        theme: root.theme
                        kind: "text"
                        sidePadding: 12
                        text: "Отменить"
                        onClicked: app.undoEdit(message.messageId)
                    }
                }

                Repeater {
                    model: message.isUser ? 0 : message.actionsList.length

                    ListRow {
                        required property int index
                        readonly property var step: message.actionsList[index] || ({})
                        width: bubbleCol.width
                        theme: root.theme
                        first: false
                        last: false
                        icon: root.actionIcon(step.type || "")
                        title: step.summary || step.type || ""
                        titleLines: 3
                    }
                }

                Rectangle {
                    visible: message.actionsList.length > 0 && !message.isUser
                    width: bubbleCol.width
                    height: message.appliedState === "pending" ? 72 : 48
                    topLeftRadius: 4
                    topRightRadius: 4
                    bottomLeftRadius: 20
                    bottomRightRadius: 20
                    color: root.theme.container

                    Row {
                        visible: message.appliedState === "pending"
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4

                        AppButton {
                            theme: root.theme
                            kind: "text"
                            sidePadding: 16
                            text: "Не надо"
                            onClicked: app.dismissProposal(message.messageId)
                        }

                        AppButton {
                            theme: root.theme
                            kind: "filled"
                            text: "Добавить в план"
                            onClicked: app.applyProposal(message.messageId)
                        }
                    }

                    Row {
                        visible: message.appliedState !== "pending"
                        x: 16
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8

                        AmbientIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: message.appliedState === "applied" ? "check" : "close"
                            size: 20
                            color: message.appliedState === "applied" ? root.theme.success : root.theme.textOnSurfaceVariant
                        }

                        AppText {
                            theme: root.theme
                            role: "labelLarge"
                            text: message.appliedState === "applied" ? "Добавлено в план" : "Не добавлено"
                            color: root.theme.textOnSurfaceVariant
                        }
                    }
                }
            }
        }
    }

    Rectangle {
        id: errorBanner
        x: root.feedX
        y: composer.y - (shownText ? height + 8 : 0)
        width: root.feedWidth
        height: shownText ? errText.implicitHeight + 24 : 0
        radius: root.theme.cornerL
        visible: shownText
        color: root.theme.errorContainer
        readonly property bool shownText: app.chatError !== ""

        AppText {
            id: errText
            x: 16
            y: 12
            width: parent.width - 32
            theme: root.theme
            role: "bodyMedium"
            text: app.chatError
            color: root.theme.textOnErrorContainer
            wrapMode: Text.Wrap
        }
    }

    Item {
        id: composer
        visible: root.configured
        x: root.feedX
        y: root.height - root.insetBottom - 12 - height
        width: root.feedWidth
        height: root.configured ? 56 : 0

        AppField {
            id: chatInput
            width: parent.width - 64
            theme: root.theme
            placeholderText: "Что спланировать?"
            Accessible.name: "Сообщение планировщику"
            enabled: !app.chatBusy
            onAccepted: root.sendCurrent()

            background: Rectangle {
                radius: 28
                color: root.theme.containerHigh
                border.width: chatInput.activeFocus ? 2 : 0
                border.color: root.theme.primary
            }
        }

        AppButton {
            anchors.right: parent.right
            width: 56
            height: 56
            theme: root.theme
            kind: "filled"
            icon: "send_fill"
            label: "Отправить"
            enabled: chatInput.text.trim() !== "" && !app.chatBusy
            onClicked: root.sendCurrent()
        }
    }
}
