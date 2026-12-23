import QtQuick
import QtQuick.Shapes

Item {
    id: root

    property real value: 0
    property bool wavy: true
    property color tone: "#B8C4FF"
    property color rest: "#2D2E34"
    property real stroke: 6
    property real wave: wavy ? 3 : 0
    readonly property real wavelength: 32

    implicitHeight: stroke + 8
    Accessible.role: Accessible.ProgressBar
    Accessible.name: Math.round(value * 100) + "%"

    Behavior on wave {
        NumberAnimation { duration: 400; easing.type: Easing.OutCubic }
    }

    readonly property real _half: stroke / 2
    readonly property real _end: _half + Math.max(0, Math.min(1, value)) * (width - stroke)

    function _points(to) {
        var list = []
        var mid = height / 2
        var ramp = Math.max(1, Math.min(wavelength / 2, (to - _half) / 2))
        for (var x = _half; x < to; x += 2) {
            var edge = Math.min(1, (x - _half) / ramp, (to - x) / ramp)
            list.push(Qt.point(x, mid + Math.sin((x - _half) / wavelength * 2 * Math.PI) * wave * edge))
        }
        list.push(Qt.point(Math.max(_half, to), mid))
        return list
    }

    Rectangle {
        x: root.value > 0 ? Math.min(root.width - root.stroke, root._end + root.stroke + 1) : 0
        width: Math.max(root.stroke, root.width - x)
        height: root.stroke
        radius: height / 2
        anchors.verticalCenter: parent.verticalCenter
        color: root.rest
        visible: root.value < 0.995
    }

    Shape {
        anchors.fill: parent
        visible: root.value > 0
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeColor: root.tone
            strokeWidth: root.stroke
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin

            PathPolyline {
                path: root.width > 0 ? root._points(root._end) : []
            }
        }
    }
}
