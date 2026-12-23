import QtQuick

Item {
    id: root

    required property var theme
    property string hourText: "00"
    property string minuteText: "00"
    property string secondText: "00"
    property bool showSeconds: false
    property bool forceHorizontal: false
    property real offsetX: 0
    property real offsetY: 0
    property color cardBorder: theme.cardBorder
    property string topLabel: ""
    property string bottomLabel: ""
    property string sideLabel: ""
    property color sideLabelColor: theme.muted
    property real sideLabelSize: 0

    readonly property bool stacked: !forceHorizontal && height > width * 1.06
    readonly property int cardCount: showSeconds ? 3 : 2
    readonly property real gap: Math.max(12, Math.round(Math.min(width, height) * 0.036))
    readonly property real _slotW: stacked ? width : (width - gap * (cardCount - 1)) / cardCount
    readonly property real _slotH: stacked ? (height - gap * (cardCount - 1)) / cardCount : height
    readonly property real cardW: Math.floor(Math.min(_slotW, _slotH * 1.75))
    readonly property real cardH: Math.floor(Math.min(_slotH, _slotW * 1.3))

    function _before(value) {
        var n = parseInt(value, 10)
        if (isNaN(n))
            return "00"
        var prev = (n + 59) % 60
        return prev < 10 ? ("0" + prev) : String(prev)
    }

    function triggerFlip() {
        minuteCard.triggerFlip(_before(minuteText))
        if (secondCard.visible)
            secondCard.triggerFlip(_before(secondText))
    }

    component Card: FlipCard {
        property int place: 0

        x: root.stacked ? 0 : place * (root.cardW + root.gap)
        y: root.stacked ? place * (root.cardH + root.gap) : 0
        width: root.cardW
        height: root.cardH
        cardTop: root.theme.cardTop
        cardBottom: root.theme.cardBottom
        cardBorder: root.cardBorder
        textColor: root.theme.text
        seamColor: root.theme.seam
        isDark: root.theme.isDark
        fontFamily: root.theme.digitFontFamily
        labelFamily: root.theme.fontFamily
        labelColor: root.theme.muted
        sideLabel: place === root.cardCount - 1 ? root.sideLabel : ""
        sideLabelColor: root.sideLabelColor
        sideLabelSize: root.sideLabelSize > 0 ? root.sideLabelSize : labelSize
    }

    Item {
        anchors.centerIn: parent
        anchors.horizontalCenterOffset: root.offsetX
        anchors.verticalCenterOffset: root.offsetY
        width: root.stacked ? root.cardW : root.cardW * root.cardCount + root.gap * (root.cardCount - 1)
        height: root.stacked ? root.cardH * root.cardCount + root.gap * (root.cardCount - 1) : root.cardH

        Behavior on anchors.horizontalCenterOffset {
            NumberAnimation { duration: 1200; easing.type: Easing.InOutSine }
        }
        Behavior on anchors.verticalCenterOffset {
            NumberAnimation { duration: 1200; easing.type: Easing.InOutSine }
        }

        Card {
            text: root.hourText
            topLabel: root.topLabel
            bottomLabel: root.bottomLabel
        }

        Card {
            id: minuteCard
            place: 1
            text: root.minuteText
        }

        Card {
            id: secondCard
            visible: root.showSeconds
            place: 2
            text: root.secondText
            flipDuration: 280
            animateOnChange: visible
        }
    }
}
