import QtQuick

ListRow {
    id: root

    property bool checked: false

    tappable: true
    Accessible.role: Accessible.CheckBox
    Accessible.checked: checked

    AppSwitch {
        theme: root.theme
        on: root.checked
        pressed: root.pressed
    }
}
