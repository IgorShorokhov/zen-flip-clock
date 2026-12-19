import QtQuick

Item {
    id: root

    property string text: "00"
    property color cardTop: "#141418"
    property color cardBottom: "#0B0B0E"
    property color cardBorder: "#23232A"
    property color textColor: "#F2F2F0"
    property color seamColor: "#000000"
    property bool isDark: true
    property real cornerRadius: Math.max(12, Math.round(height * 0.11))
    property real seamHeight: Math.max(2, Math.round(height * 0.011))
    property string fontFamily: ""
    property int fontWeight: Font.DemiBold
    property real fontPixelSize: Math.max(18, Math.round(height * 0.62))
    property real letterSpacing: -fontPixelSize * 0.035
    property string badgeText: ""
    property bool badgeTop: false
    property real badgeOpacity: 0.56
    property int flipDuration: 520
    property bool animateOnChange: true

    property string _oldText: text
    property string _newText: text
    property bool _flipping: false
    property real _progress: 0.0
    property bool _initialized: false

    readonly property real _halfH: Math.floor(height / 2)
    readonly property real _topSplit: 0.48
    readonly property real _topT: Math.min(1.0, Math.max(0.0, _progress / _topSplit))
    readonly property real _botT: Math.min(1.0, Math.max(0.0, (_progress - _topSplit) / (1.0 - _topSplit)))
    readonly property real _topAngle: -90.0 * Math.pow(_topT, 2.2)
    readonly property real _botEase: 1.0 - Math.pow(1.0 - _botT, 3)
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
        border.width: 1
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
                GradientStop { position: 0.0; color: root.isDark ? Qt.lighter(root.cardTop, 1.08) : root.cardTop }
                GradientStop { position: 0.5; color: root.cardTop }
                GradientStop { position: 1.0; color: root.cardBottom }
            }
            border.color: root.cardBorder
            border.width: 1
        }

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: root.cornerRadius * 0.6
            anchors.rightMargin: root.cornerRadius * 0.6
            anchors.topMargin: 1
            height: 1
            color: root.isDark ? Qt.rgba(1, 1, 1, 0.05) : Qt.rgba(1, 1, 1, 0.65)
        }

        Text {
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
            visible: root.badgeText !== "" && root.badgeTop
            text: root.badgeText
            color: root.textColor
            opacity: root.badgeOpacity
            font.family: root.fontFamily
            font.weight: Font.Medium
            font.pixelSize: Math.max(9, Math.round(root.height * 0.085))
            font.letterSpacing: 1.2
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.leftMargin: Math.round(root.width * 0.08)
            anchors.topMargin: Math.round(root.height * 0.075)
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
                GradientStop { position: 1.0; color: root.isDark ? Qt.darker(root.cardBottom, 1.15) : root.cardBottom }
            }
            border.color: root.cardBorder
            border.width: 1
        }

        Text {
            y: -root._halfH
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
            font.weight: Font.Medium
            font.pixelSize: Math.max(9, Math.round(root.height * 0.085))
            font.letterSpacing: 1.2
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            anchors.leftMargin: Math.round(root.width * 0.08)
            anchors.bottomMargin: Math.round(root.height * 0.075)
        }

        Rectangle {
            anchors.fill: parent
            visible: root._flipping
            opacity: root._progress < root._topSplit
                ? (0.52 * root._topT)
                : (0.52 * (1.0 - root._botT * 0.7))
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.92) }
                GradientStop { position: 0.6; color: Qt.rgba(0, 0, 0, 0.42) }
                GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.10) }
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
                GradientStop { position: 0.0; color: root.isDark ? Qt.lighter(root.cardTop, 1.08) : root.cardTop }
                GradientStop { position: 0.5; color: root.cardTop }
                GradientStop { position: 1.0; color: root.cardBottom }
            }
            border.color: root.cardBorder
            border.width: 1
        }

        Text {
            width: root.width
            height: root.height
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
            font.weight: Font.Medium
            font.pixelSize: Math.max(9, Math.round(root.height * 0.085))
            font.letterSpacing: 1.2
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.leftMargin: Math.round(root.width * 0.08)
            anchors.topMargin: Math.round(root.height * 0.075)
        }

        Rectangle {
            anchors.fill: parent
            opacity: 0.62 * root._topT
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.72) }
                GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.25) }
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
                GradientStop { position: 1.0; color: root.isDark ? Qt.darker(root.cardBottom, 1.15) : root.cardBottom }
            }
            border.color: root.cardBorder
            border.width: 1
        }

        Text {
            y: -root._halfH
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
            font.weight: Font.Medium
            font.pixelSize: Math.max(9, Math.round(root.height * 0.085))
            font.letterSpacing: 1.2
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            anchors.leftMargin: Math.round(root.width * 0.08)
            anchors.bottomMargin: Math.round(root.height * 0.075)
        }

        Rectangle {
            anchors.fill: parent
            opacity: 0.42 * (1.0 - root._botEase)
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.85) }
                GradientStop { position: 0.5; color: Qt.rgba(1, 1, 1, 0.16) }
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

    Rectangle {
        anchors.left: parent.left
        y: root._halfH - 5
        width: 3
        height: 10
        radius: 1
        color: root.seamColor
        z: 11
    }

    Rectangle {
        anchors.right: parent.right
        y: root._halfH - 5
        width: 3
        height: 10
        radius: 1
        color: root.seamColor
        z: 11
    }
}
