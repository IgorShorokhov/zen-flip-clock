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
    property real cornerRadius: Math.max(10, Math.round(height * 0.085))
    property real seamHeight: Math.max(2, Math.round(height * 0.015))
    property string fontFamily: "Barlow Condensed"
    property int fontWeight: Font.DemiBold
    property real fontPixelSize: Math.max(18, Math.round(height * 0.78))
    property real letterSpacing: fontPixelSize * 0.015
    property real digitYOffset: -Math.round(height * 0.042)
    property string badgeText: ""
    property bool badgeTop: true
    property real badgeOpacity: 0.72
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

    Rectangle {
        anchors.fill: parent
        radius: root.cornerRadius
        color: root.cardBottom
        border.color: root.cardBorder
        border.width: root.showBorder ? 1 : 0
    }

    Item {
        id: staticTopHalf
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: root._halfH
        clip: true

        Rectangle {
            width: root.width
            height: root.height
            radius: root.cornerRadius
            gradient: Gradient {
                GradientStop { position: 0.0; color: root.cardTop }
                GradientStop { position: 0.5; color: root.cardTop }
                GradientStop { position: 1.0; color: root.cardBottom }
            }
            border.color: root.cardBorder
            border.width: root.showBorder ? 1 : 0
        }

        Text {
            width: root.width
            height: root.height
            y: root.digitYOffset
            text: root._newText
            color: root.textColor
            font.family: root.fontFamily
            font.weight: root.fontWeight
            font.pixelSize: root.fontPixelSize
            font.letterSpacing: root.letterSpacing
            font.features: ({ "tnum": 1, "lnum": 1 })
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            renderType: Text.QtRendering
        }

        Text {
            visible: root.badgeText !== "" && root.badgeTop
            text: root.badgeText
            color: root.textColor
            opacity: root.badgeOpacity
            font.family: root.fontFamily
            font.weight: Font.Bold
            font.pixelSize: Math.max(10, Math.round(root.height * 0.095))
            font.letterSpacing: 1.0
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.leftMargin: Math.round(root.width * 0.075)
            anchors.topMargin: Math.round(root.height * 0.06)
        }
    }

    Item {
        id: staticBottomHalf
        anchors.left: parent.left
        anchors.right: parent.right
        y: root._halfH
        height: root.height - root._halfH
        clip: true

        Rectangle {
            y: -root._halfH
            width: root.width
            height: root.height
            radius: root.cornerRadius
            gradient: Gradient {
                GradientStop { position: 0.0; color: root.cardTop }
                GradientStop { position: 0.5; color: root.cardBottom }
                GradientStop { position: 1.0; color: root.cardBottom }
            }
            border.color: root.cardBorder
            border.width: root.showBorder ? 1 : 0
        }

        Text {
            y: -root._halfH + root.digitYOffset
            width: root.width
            height: root.height
            text: root._flipping ? root._oldText : root._newText
            color: root.textColor
            font.family: root.fontFamily
            font.weight: root.fontWeight
            font.pixelSize: root.fontPixelSize
            font.letterSpacing: root.letterSpacing
            font.features: ({ "tnum": 1, "lnum": 1 })
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            renderType: Text.QtRendering
        }

        Text {
            visible: root.badgeText !== "" && !root.badgeTop
            text: root.badgeText
            color: root.textColor
            opacity: root.badgeOpacity
            font.family: root.fontFamily
            font.weight: Font.Bold
            font.pixelSize: Math.max(10, Math.round(root.height * 0.095))
            font.letterSpacing: 1.0
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            anchors.leftMargin: Math.round(root.width * 0.075)
            anchors.bottomMargin: Math.round(root.height * 0.06)
        }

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

    Item {
        id: topFlap
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: root._halfH
        clip: true
        visible: root._flipping && root._progress <= root._topSplit
        transform: Rotation {
            origin.x: topFlap.width / 2
            origin.y: topFlap.height
            axis { x: 1; y: 0; z: 0 }
            angle: root._topAngle
        }

        Rectangle {
            width: root.width
            height: root.height
            radius: root.cornerRadius
            gradient: Gradient {
                GradientStop { position: 0.0; color: root.cardTop }
                GradientStop { position: 0.5; color: root.cardTop }
                GradientStop { position: 1.0; color: root.cardBottom }
            }
            border.color: root.cardBorder
            border.width: root.showBorder ? 1 : 0
        }

        Text {
            width: root.width
            height: root.height
            y: root.digitYOffset
            text: root._oldText
            color: root.textColor
            font.family: root.fontFamily
            font.weight: root.fontWeight
            font.pixelSize: root.fontPixelSize
            font.letterSpacing: root.letterSpacing
            font.features: ({ "tnum": 1, "lnum": 1 })
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            renderType: Text.QtRendering
        }

        Text {
            visible: root.badgeText !== "" && root.badgeTop
            text: root.badgeText
            color: root.textColor
            opacity: root.badgeOpacity
            font.family: root.fontFamily
            font.weight: Font.Bold
            font.pixelSize: Math.max(10, Math.round(root.height * 0.095))
            font.letterSpacing: 1.0
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.leftMargin: Math.round(root.width * 0.075)
            anchors.topMargin: Math.round(root.height * 0.06)
        }

        Rectangle {
            anchors.fill: parent
            opacity: 0.50 * root._topT
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.72) }
                GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.22) }
            }
        }
    }

    Item {
        id: bottomFlap
        anchors.left: parent.left
        anchors.right: parent.right
        y: root._halfH
        height: root.height - root._halfH
        clip: true
        visible: root._flipping && root._progress > root._topSplit
        transform: Rotation {
            origin.x: bottomFlap.width / 2
            origin.y: 0
            axis { x: 1; y: 0; z: 0 }
            angle: root._botAngle
        }

        Rectangle {
            y: -root._halfH
            width: root.width
            height: root.height
            radius: root.cornerRadius
            gradient: Gradient {
                GradientStop { position: 0.0; color: root.cardTop }
                GradientStop { position: 0.5; color: root.cardBottom }
                GradientStop { position: 1.0; color: root.cardBottom }
            }
            border.color: root.cardBorder
            border.width: root.showBorder ? 1 : 0
        }

        Text {
            y: -root._halfH + root.digitYOffset
            width: root.width
            height: root.height
            text: root._newText
            color: root.textColor
            font.family: root.fontFamily
            font.weight: root.fontWeight
            font.pixelSize: root.fontPixelSize
            font.letterSpacing: root.letterSpacing
            font.features: ({ "tnum": 1, "lnum": 1 })
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            renderType: Text.QtRendering
        }

        Text {
            visible: root.badgeText !== "" && !root.badgeTop
            text: root.badgeText
            color: root.textColor
            opacity: root.badgeOpacity
            font.family: root.fontFamily
            font.weight: Font.Bold
            font.pixelSize: Math.max(10, Math.round(root.height * 0.095))
            font.letterSpacing: 1.0
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            anchors.leftMargin: Math.round(root.width * 0.075)
            anchors.bottomMargin: Math.round(root.height * 0.06)
        }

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
        id: hingeSeam
        anchors.left: parent.left
        anchors.right: parent.right
        y: root._halfH - Math.floor(root.seamHeight / 2)
        height: root.seamHeight
        color: root.seamColor
        z: 10
    }
}
