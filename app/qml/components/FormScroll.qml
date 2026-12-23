import QtQuick

Flickable {
    id: root

    boundsBehavior: Flickable.StopAtBounds

    function showFocused() {
        var item = root.Window.activeFocusItem
        var owner = item
        while (owner && owner !== root.contentItem)
            owner = owner.parent
        if (!owner)
            return
        var top = item.mapToItem(root.contentItem, 0, 0).y
        if (top - 12 < contentY)
            contentY = Math.max(0, top - 12)
        else if (top + item.height + 12 > contentY + height)
            contentY = Math.min(Math.max(0, contentHeight - height), top + item.height + 12 - height)
    }

    onHeightChanged: Qt.callLater(showFocused)

    Connections {
        target: root.Window.window
        function onActiveFocusItemChanged() {
            Qt.callLater(root.showFocused)
        }
    }
}
