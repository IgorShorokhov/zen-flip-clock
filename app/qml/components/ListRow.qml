import QtQuick

Item {
    id: root

    required property var theme
    property bool first: true
    property bool last: true
    property string icon: ""
    property color iconTint: theme.primary
    property string title: ""
    property string note: ""
    property color noteColor: theme.textOnSurfaceVariant
    property color fill: theme.container
    property color titleColor: theme.textOnSurface
    property bool struck: false
    property bool tappable: false
    property bool selected: false
    property int titleLines: 2
    property real leadingSpace: icon !== "" ? 56 : 0
    default property alias trailing: trailingRow.data
    property alias leading: leadingBox.data
    readonly property bool pressed: tap.pressed

    signal tapped()
    signal held()

    readonly property real _outer: selected ? height / 2 : theme.cornerLi
    readonly property real _inner: selected ? height / 2 : (tap.pressed ? 12 : theme.cornerXs)

    width: parent ? parent.width : 0
    height: Math.max(56, textCol.implicitHeight + 24)

    Accessible.role: tappable ? Accessible.Button : Accessible.StaticText
    Accessible.name: note !== "" ? title + ", " + note : title
    Accessible.onPressAction: if (tappable) root.tapped()

    Rectangle {
        anchors.fill: parent
        color: root.selected ? root.theme.secondaryContainer : root.fill
        topLeftRadius: root.first ? root._outer : root._inner
        topRightRadius: topLeftRadius
        bottomLeftRadius: root.last ? root._outer : root._inner
        bottomRightRadius: bottomLeftRadius

        Behavior on topLeftRadius {
            NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
        }
        Behavior on bottomLeftRadius {
            NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
        }

        Rectangle {
            anchors.fill: parent
            topLeftRadius: parent.topLeftRadius
            topRightRadius: parent.topRightRadius
            bottomLeftRadius: parent.bottomLeftRadius
            bottomRightRadius: parent.bottomRightRadius
            color: root.theme.textOnSurface
            opacity: tap.pressed ? 0.1 : 0

            Behavior on opacity {
                NumberAnimation { duration: 120 }
            }
        }
    }

    MouseArea {
        id: tap
        anchors.fill: parent
        enabled: root.tappable
        onClicked: root.tapped()
        onPressAndHold: root.held()
    }

    Item {
        id: leadingBox
        x: 12
        width: root.leadingSpace > 0 ? root.leadingSpace - 12 : 0
        height: parent.height

        Rectangle {
            visible: root.icon !== ""
            anchors.verticalCenter: parent.verticalCenter
            width: 36
            height: 36
            radius: 18
            color: root.theme.mix(root.fill, root.iconTint, root.theme.isDark ? 0.24 : 0.18)

            AmbientIcon {
                anchors.centerIn: parent
                name: root.icon
                size: 20
                color: root.iconTint
            }
        }
    }

    Column {
        id: textCol
        anchors.left: parent.left
        anchors.leftMargin: root.leadingSpace > 0 ? root.leadingSpace + 4 : 16
        anchors.right: trailingRow.left
        anchors.rightMargin: trailingRow.width > 0 ? 12 : 4
        anchors.verticalCenter: parent.verticalCenter

        AppText {
            width: parent.width
            theme: root.theme
            role: "bodyLarge"
            text: root.title
            color: root.selected ? root.theme.textOnSecondaryContainer : root.titleColor
            font.strikeout: root.struck
            wrapMode: Text.Wrap
            maximumLineCount: root.titleLines
            elide: Text.ElideRight
        }

        AppText {
            visible: root.note !== ""
            width: parent.width
            theme: root.theme
            role: "bodyMedium"
            digits: true
            text: root.note
            color: root.noteColor
            wrapMode: Text.Wrap
            maximumLineCount: 3
            elide: Text.ElideRight
        }
    }

    Row {
        id: trailingRow
        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: 4
    }
}
