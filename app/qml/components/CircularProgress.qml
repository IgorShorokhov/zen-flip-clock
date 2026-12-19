import QtQuick
import QtQuick.Shapes

Item {
    id: root

    property real progress: 0.0
    property real strokeWidth: 4
    property color trackColor: "#1B1B22"
    property color progressColor: "#8EA4FF"
    property bool animated: true

    readonly property real clamped: Math.max(0.0, Math.min(1.0, progress))
    property real _displayProgress: clamped

    onClampedChanged: {
        if (animated) {
            animProgress.to = clamped
            animProgress.restart()
        } else {
            _displayProgress = clamped
        }
    }

    NumberAnimation {
        id: animProgress
        target: root
        property: "_displayProgress"
        duration: 280
        easing.type: Easing.OutCubic
    }

    readonly property real cx: width / 2
    readonly property real cy: height / 2
    readonly property real rad: Math.max(4, Math.min(width, height) / 2 - strokeWidth - 2)

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            fillColor: "transparent"
            strokeColor: root.trackColor
            strokeWidth: root.strokeWidth
            capStyle: ShapePath.RoundCap

            PathAngleArc {
                centerX: root.cx
                centerY: root.cy
                radiusX: root.rad
                radiusY: root.rad
                startAngle: -90
                sweepAngle: 360
            }
        }

        ShapePath {
            fillColor: "transparent"
            strokeColor: root.progressColor
            strokeWidth: root.strokeWidth
            capStyle: ShapePath.RoundCap

            PathAngleArc {
                centerX: root.cx
                centerY: root.cy
                radiusX: root.rad
                radiusY: root.rad
                startAngle: -90
                sweepAngle: root._displayProgress >= 0.999 ? 359.95 : (360 * root._displayProgress)
            }
        }
    }
}
