import QtQuick
import QtQuick.Controls

TextField {
    id: root

    required property var theme
    property string label: ""
    property bool failed: false
    readonly property bool raised: activeFocus || text !== "" || placeholderText !== ""

    height: 56
    leftPadding: 16
    rightPadding: 16
    topPadding: label !== "" ? 24 : 0
    bottomPadding: label !== "" ? 8 : 0
    color: theme.textOnSurface
    placeholderTextColor: theme.alpha(theme.textOnSurfaceVariant, 0.7)
    selectionColor: theme.primary
    selectedTextColor: theme.textOnPrimary
    font.family: theme.fontFamily
    font.pixelSize: 16
    Accessible.name: label

    background: Rectangle {
        radius: root.theme.cornerL
        color: root.theme.containerHighest
        border.width: root.activeFocus || root.failed ? 2 : 0
        border.color: root.failed ? root.theme.error : root.theme.primary

        AppText {
            visible: root.label !== ""
            x: 16
            y: root.raised ? 7 : (parent.height - height) / 2
            theme: root.theme
            role: root.raised ? "bodySmall" : "bodyLarge"
            text: root.label
            color: root.failed ? root.theme.error : (root.activeFocus ? root.theme.primary : root.theme.textOnSurfaceVariant)

            Behavior on y {
                NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
            }
        }
    }
}
