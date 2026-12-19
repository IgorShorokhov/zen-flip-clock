import QtQuick
import QtQuick.Effects

Item {
    id: root

    property string name: ""
    property color color: "#F2F2F0"
    property real size: 22
    property bool tintEnabled: true

    implicitWidth: size
    implicitHeight: size
    width: size
    height: size

    readonly property bool useEffect: tintEnabled
        && root.name !== ""
        && GraphicsInfo.api !== GraphicsInfo.Software
        && GraphicsInfo.api !== GraphicsInfo.Unknown

    readonly property real dpr: Math.max(1, Screen.devicePixelRatio || 1)

    Image {
        id: iconImage
        anchors.fill: parent
        source: root.name !== "" ? ("qrc:/icons/" + root.name + ".svg") : ""
        sourceSize: Qt.size(Math.max(16, Math.ceil(root.width * root.dpr * 2)),
                            Math.max(16, Math.ceil(root.height * root.dpr * 2)))
        fillMode: Image.PreserveAspectFit
        smooth: true
        mipmap: true
        asynchronous: false
        visible: !root.useEffect
        opacity: root.useEffect ? 1.0 : Math.min(1.0, root.color.a)
    }

    Loader {
        id: effectLoader
        anchors.fill: parent
        active: root.useEffect
        sourceComponent: Component {
            MultiEffect {
                source: iconImage
                colorization: 1.0
                colorizationColor: root.color
                brightness: 0.0
                autoPaddingEnabled: false
            }
        }
    }
}
