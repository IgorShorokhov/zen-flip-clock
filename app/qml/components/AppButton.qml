import QtQuick

Item {
    id: root

    required property var theme
    property string kind: "standard"
    property string icon: ""
    property string text: ""
    property string label: ""
    property string role: "labelLarge"
    property real iconSize: 24
    property real sidePadding: text === "" ? 0 : (icon !== "" ? 20 : 24)
    property real restRadius: Math.min(width, height) / 2
    property real pressRadius: Math.min(restRadius, Math.max(8, Math.min(width, height) * 0.22))
    property bool selected: false
    property bool stacked: false
    property color container: {
        switch (kind) {
        case "filled": return theme.primary
        case "tonal": return theme.secondaryContainer
        case "surface": return theme.containerHigh
        case "danger": return theme.errorContainer
        case "fab": return theme.tertiaryContainer
        default: return selected ? theme.secondaryContainer : "transparent"
        }
    }
    property color content: {
        switch (kind) {
        case "filled": return theme.textOnPrimary
        case "tonal": return theme.textOnSecondaryContainer
        case "surface": return theme.textOnSurface
        case "danger": return theme.textOnErrorContainer
        case "fab": return theme.textOnTertiaryContainer
        case "text": return theme.primary
        default: return selected ? theme.textOnSecondaryContainer : theme.textOnSurfaceVariant
        }
    }
    readonly property bool pressed: area.pressed && enabled

    signal clicked()
    signal held()

    implicitHeight: 48
    implicitWidth: text === "" ? 48 : row.implicitWidth + sidePadding * 2

    Accessible.role: Accessible.Button
    Accessible.name: label !== "" ? label : text
    Accessible.focusable: true
    Accessible.onPressAction: root.clicked()

    activeFocusOnTab: true
    Keys.onReturnPressed: root.clicked()
    Keys.onSpacePressed: root.clicked()

    Rectangle {
        id: shape
        anchors.fill: parent
        radius: root.pressed ? root.pressRadius : root.restRadius
        color: root.enabled ? root.container
            : (root.container.a > 0 ? root.theme.alpha(root.theme.textOnSurface, 0.1) : "transparent")
        border.width: root.activeFocus ? 2 : 0
        border.color: root.theme.primary

        Behavior on radius {
            NumberAnimation { duration: 260; easing.type: Easing.BezierSpline; easing.bezierCurve: root.theme.spatialFast }
        }
        Behavior on color {
            ColorAnimation { duration: 160 }
        }

        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: root.content
            opacity: root.pressed ? 0.12 : (hover.hovered && root.enabled ? 0.08 : 0)

            Behavior on opacity {
                NumberAnimation { duration: 120 }
            }
        }
    }

    Grid {
        id: row
        anchors.centerIn: parent
        columns: root.stacked || root.text === "" || root.icon === "" ? 1 : 2
        columnSpacing: 8
        rowSpacing: 4
        horizontalItemAlignment: Grid.AlignHCenter
        verticalItemAlignment: Grid.AlignVCenter
        opacity: root.enabled ? 1 : 0.38

        AmbientIcon {
            visible: root.icon !== ""
            name: root.icon
            size: root.iconSize
            color: root.enabled ? root.content : root.theme.textOnSurface
        }

        AppText {
            visible: root.text !== ""
            theme: root.theme
            role: root.role
            text: root.text
            color: root.enabled ? root.content : root.theme.textOnSurface
        }
    }

    HoverHandler {
        id: hover
        cursorShape: Qt.PointingHandCursor
    }

    MouseArea {
        id: area
        anchors.fill: parent
        anchors.margins: Math.min(0, (Math.min(root.width, root.height) - 48) / 2)
        onClicked: root.clicked()
        onPressAndHold: root.held()
    }
}
