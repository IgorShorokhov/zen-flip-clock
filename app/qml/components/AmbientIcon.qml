import QtQuick

Image {
    id: root

    property string name: ""
    property color color: "#F2F2F0"
    property real size: 24

    readonly property int pixels: Math.ceil(size * Math.max(1, Screen.devicePixelRatio))

    function _hex(part) {
        var text = Math.round(part * 255).toString(16)
        return text.length < 2 ? "0" + text : text
    }

    width: size
    height: size
    sourceSize: Qt.size(pixels, pixels)
    source: name !== "" ? "image://icon/" + name + "/" + _hex(color.a) + _hex(color.r) + _hex(color.g) + _hex(color.b) : ""
}
