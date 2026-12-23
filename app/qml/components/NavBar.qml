import QtQuick

Rectangle {
    id: root

    required property var theme
    property bool rail: false
    property int currentIndex: 0
    property real safeStart: 0
    property real safeEnd: 0
    property bool badge: false

    readonly property var items: [
        { icon: "stopwatch", name: "Секундомер" },
        { icon: "clock", name: "Часы" },
        { icon: "pomodoro", name: "Помодоро" },
        { icon: "plan", name: "План" },
        { icon: "chat", name: "Чат" }
    ]
    readonly property bool tight: rail && height < 372
    readonly property real cell: rail
        ? Math.min(68, (height - 16 - gear.height) / items.length)
        : width / items.length

    signal picked(int index)
    signal settingsRequested()

    color: rail ? theme.surface : theme.container

    component Destination: Item {
        id: dest
        property string iconName: ""
        property string title: ""
        property bool active: false
        property bool dot: false
        signal tapped()

        Accessible.role: Accessible.PageTab
        Accessible.name: title
        Accessible.checked: active
        Accessible.onPressAction: dest.tapped()

        Column {
            anchors.centerIn: parent
            spacing: root.tight ? 0 : 2

            Item {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 56
                height: root.tight ? 28 : 32

                Rectangle {
                    anchors.centerIn: parent
                    width: dest.active ? 56 : 32
                    height: parent.height
                    radius: height / 2
                    color: root.theme.secondaryContainer
                    opacity: dest.active ? 1 : (tap.pressed ? 0.5 : 0)

                    Behavior on width {
                        NumberAnimation { duration: 320; easing.type: Easing.BezierSpline; easing.bezierCurve: root.theme.spatialFast }
                    }
                    Behavior on opacity {
                        NumberAnimation { duration: 140 }
                    }
                }

                AmbientIcon {
                    anchors.centerIn: parent
                    name: dest.active ? dest.iconName + "_fill" : dest.iconName
                    size: 24
                    color: dest.active ? root.theme.textOnSecondaryContainer : root.theme.textOnSurfaceVariant
                }

                Rectangle {
                    visible: dest.dot
                    x: 36
                    y: 4
                    width: 8
                    height: 8
                    radius: 4
                    color: root.theme.error
                }
            }

            AppText {
                anchors.horizontalCenter: parent.horizontalCenter
                theme: root.theme
                role: "labelMedium"
                strong: dest.active
                width: Math.min(implicitWidth, dest.width - 4)
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: 10
                text: dest.title
                color: dest.active ? root.theme.textOnSurface : root.theme.textOnSurfaceVariant
            }
        }

        MouseArea {
            id: tap
            anchors.fill: parent
            onClicked: dest.tapped()
        }
    }

    Repeater {
        model: root.items

        Destination {
            required property int index
            required property var modelData
            x: root.rail ? root.safeStart : index * root.cell
            y: root.rail ? 8 + index * root.cell : 0
            width: root.rail ? root.width - root.safeStart : root.cell
            height: root.rail ? root.cell : root.height - root.safeEnd
            iconName: modelData.icon
            title: modelData.name
            active: index === root.currentIndex
            onTapped: root.picked(index)
        }
    }

    Item {
        id: gear
        visible: root.rail
        x: root.safeStart
        width: root.width - root.safeStart
        height: 48
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 4

        AppButton {
            anchors.centerIn: parent
            theme: root.theme
            icon: "settings"
            label: "Настройки"
            onClicked: root.settingsRequested()
        }

        Rectangle {
            visible: root.badge
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: 11
            anchors.verticalCenterOffset: -11
            width: 8
            height: 8
            radius: 4
            color: root.theme.error
        }
    }
}
