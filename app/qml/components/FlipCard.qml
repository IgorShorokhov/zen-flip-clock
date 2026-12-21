import QtQuick

Item {
    id: root

    property string text: "00"
    property color cardTop: "#171717"
    property color cardBottom: "#131313"
    property color cardBorder: "transparent"
    property color textColor: "#EAEAE8"
    property color seamColor: "#000000"
    property bool isDark: true
    property real cornerRadius: Math.max(12, Math.round(Math.min(height, width) * 0.085))
    property real seamHeight: Math.max(2, Math.round(height * 0.012))
    property string fontFamily: "Barlow Condensed"
    property int fontWeight: Font.Light
    property real fontPixelSize: Math.max(18, Math.round(Math.min(height * 0.98, width * 1.04)))
    property real letterSpacing: fontPixelSize * 0.01
    property real digitYOffset: -Math.round(fontPixelSize * 0.052)
    property string labelFamily: ""
    property color labelColor: textColor
    property real labelSize: Math.max(15, Math.min(22, Math.round(height * 0.055)))
    property string topLabel: ""
    property string bottomLabel: ""
    property string sideLabel: ""
    property color sideLabelColor: labelColor
    property real sideLabelSize: labelSize
    property int flipDuration: 560
    property bool animateOnChange: true
    property bool showBorder: !isDark

    property string _oldText: text
    property string _newText: text
    property bool _flipping: false
    property real _progress: 0.0
    property bool _initialized: false

    readonly property real _halfH: Math.floor(height / 2)
    readonly property real _topSplit: 0.49
    readonly property real _topT: Math.min(1.0, Math.max(0.0, _progress / _topSplit))
    readonly property real _botT: Math.min(1.0, Math.max(0.0, (_progress - _topSplit) / (1.0 - _topSplit)))
    readonly property real _topAngle: -90.0 * Math.pow(_topT, 2.0)
    readonly property real _botEase: 1.0 - Math.pow(1.0 - _botT, 3.0)
    readonly property real _botAngle: 90.0 * (1.0 - _botEase)

    onTextChanged: {
        if (!_initialized) {
            _oldText = text
            _newText = text
            return
        }
        if (text === _newText)
            return
        if (!animateOnChange) {
            _flipping = false
            _progress = 0.0
            _oldText = text
            _newText = text
            return
        }
        _startFlip(_newText, text)
    }

    Component.onCompleted: {
        _oldText = text
        _newText = text
        _initialized = true
    }

    function _startFlip(fromVal, toVal) {
        flipAnim.stop()
        _oldText = fromVal
        _newText = toVal
        _progress = 0.0
        _flipping = true
        flipAnim.start()
    }

    function _tilt(angle, originY) {
        var rad = angle * Math.PI / 180
        var sin = Math.sin(rad)
        var lens = -sin / (height * 10)
        var shift = Qt.matrix4x4(1, 0, 0, width / 2, 0, 1, 0, originY, 0, 0, 1, 0, 0, 0, 0, 1)
        var back = Qt.matrix4x4(1, 0, 0, -width / 2, 0, 1, 0, -originY, 0, 0, 1, 0, 0, 0, 0, 1)
        var fold = Qt.matrix4x4(1, 0, 0, 0, 0, Math.cos(rad), 0, 0, 0, 0, 1, 0, 0, lens, 0, 1)
        return shift.times(fold).times(back)
    }

    function triggerFlip(previewFrom) {
        var fromVal = (previewFrom !== undefined && previewFrom !== "") ? previewFrom : text
        _startFlip(fromVal, text)
    }

    NumberAnimation {
        id: flipAnim
        target: root
        property: "_progress"
        from: 0.0
        to: 1.0
        duration: root.flipDuration
        easing.type: Easing.Linear
        onFinished: {
            root._oldText = root._newText
            root._flipping = false
            root._progress = 0.0
        }
    }

    component Half: Item {
        id: half

        property bool upper: true
        property string value: ""

        width: root.width
        height: upper ? root._halfH : root.height - root._halfH
        clip: true

        Item {
            y: half.upper ? 0 : -root._halfH
            width: root.width
            height: root.height

            Rectangle {
                anchors.fill: parent
                radius: root.cornerRadius
                border.color: root.cardBorder
                border.width: root.showBorder ? 1 : 0
                gradient: Gradient {
                    GradientStop { position: 0.0; color: root.cardTop }
                    GradientStop { position: 0.5; color: half.upper ? root.cardTop : root.cardBottom }
                    GradientStop { position: 1.0; color: root.cardBottom }
                }
            }

            Text {
                width: parent.width
                height: parent.height
                y: root.digitYOffset
                text: half.value
                color: root.textColor
                font.family: root.fontFamily
                font.weight: root.fontWeight
                font.pixelSize: root.fontPixelSize
                font.letterSpacing: root.letterSpacing
                font.features: ({ "tnum": 1, "lnum": 1 })
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                renderType: Text.CurveRendering
            }

            Label {
                visible: half.upper && text !== ""
                text: root.topLabel
                anchors.left: parent.left
                anchors.top: parent.top
            }

            Label {
                visible: !half.upper && text !== ""
                text: root.bottomLabel
                anchors.left: parent.left
                anchors.bottom: parent.bottom
            }

            Label {
                visible: !half.upper && text !== ""
                text: root.sideLabel
                color: root.sideLabelColor
                font.pixelSize: root.sideLabelSize
                anchors.right: parent.right
                anchors.bottom: parent.bottom
            }
        }
    }

    component Label: Text {
        anchors.leftMargin: Math.max(14, Math.round(root.cornerRadius * 0.75))
        anchors.rightMargin: anchors.leftMargin
        anchors.topMargin: Math.max(10, Math.round(root.cornerRadius * 0.5))
        anchors.bottomMargin: anchors.topMargin
        color: root.labelColor
        font.family: root.labelFamily
        font.pixelSize: root.labelSize
        font.weight: Font.Medium
        font.features: ({ "tnum": 1 })
    }

    Half {
        value: root._newText
    }

    Half {
        y: root._halfH
        upper: false
        value: root._flipping ? root._oldText : root._newText

        Rectangle {
            anchors.fill: parent
            visible: root._flipping
            opacity: root._progress < root._topSplit
                ? (0.42 * root._topT)
                : (0.42 * (1.0 - root._botT * 0.8))
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.85) }
                GradientStop { position: 0.65; color: Qt.rgba(0, 0, 0, 0.35) }
                GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.05) }
            }
        }
    }

    Half {
        id: topFlap
        visible: root._flipping && root._progress <= root._topSplit
        value: root._oldText
        transform: Matrix4x4 { matrix: root._tilt(root._topAngle, topFlap.height) }

        Rectangle {
            anchors.fill: parent
            opacity: 0.50 * root._topT
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.72) }
                GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.22) }
            }
        }
    }

    Half {
        id: bottomFlap
        y: root._halfH
        upper: false
        visible: root._flipping && root._progress > root._topSplit
        value: root._newText
        transform: Matrix4x4 { matrix: root._tilt(root._botAngle, 0) }

        Rectangle {
            anchors.fill: parent
            opacity: 0.36 * (1.0 - root._botEase)
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.80) }
                GradientStop { position: 0.55; color: Qt.rgba(1, 1, 1, 0.12) }
                GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.0) }
            }
        }
    }

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        y: root._halfH - Math.floor(root.seamHeight / 2)
        height: root.seamHeight
        color: root.seamColor
        z: 10
    }
}
