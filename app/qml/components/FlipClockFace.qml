import QtQuick

Item {
    id: root

    property string hourText: "00"
    property string minuteText: "00"
    property string secondText: "00"
    property string ampmText: ""
    property bool showSeconds: false
    property real offsetX: 0
    property real offsetY: 0
    property color cardTop: "#171717"
    property color cardBottom: "#131313"
    property color cardBorder: "transparent"
    property color textColor: "#EAEAE8"
    property color seamColor: "#000000"
    property bool isDark: true
    property string fontFamily: "Barlow Condensed"
    property real cardSpacing: 16
    property bool forceHorizontal: false
    property bool showSecondsCard: false
    property bool showAmPmOnTopCard: true

    readonly property bool isPortrait: !forceHorizontal && (height > width * 1.06)
    readonly property int cardCount: (showSeconds && showSecondsCard) ? 3 : 2

    readonly property real _portraitGap: Math.max(12, Math.round(Math.min(width, height) * 0.042))
    readonly property real _landscapeGap: Math.max(14, Math.round(Math.min(width, height) * 0.048))

    readonly property real _pAvailH: height - _portraitGap * (cardCount - 1)
    readonly property real _pCardH: Math.min(_pAvailH / cardCount, width * 0.96)
    readonly property real _pCardW: Math.min(width * 0.94, _pCardH * 0.98)

    readonly property real _lAvailW: width - _landscapeGap * (cardCount - 1)
    readonly property real _lCardW: Math.min(_lAvailW / cardCount, height * 0.98)
    readonly property real _lCardH: Math.min(height, _lCardW * 0.98)

    readonly property real activeCardW: isPortrait ? _pCardW : _lCardW
    readonly property real activeCardH: isPortrait ? _pCardH : _lCardH
    readonly property real activeGap: isPortrait ? _portraitGap : _landscapeGap

    function _prevTwoDigit(val, modulus) {
        var n = parseInt(val, 10)
        if (isNaN(n))
            return "00"
        var prev = (n - 1 + modulus) % modulus
        return prev < 10 ? ("0" + prev) : String(prev)
    }

    function triggerFlip() {
        minuteCard.triggerFlip(_prevTwoDigit(minuteText, 60))
        if (secCard.visible)
            secCard.triggerFlip(_prevTwoDigit(secondText, 60))
    }

    Item {
        id: deck
        anchors.centerIn: parent
        anchors.horizontalCenterOffset: root.offsetX
        anchors.verticalCenterOffset: root.offsetY
        width: root.isPortrait
            ? root.activeCardW
            : (root.activeCardW * root.cardCount + root.activeGap * (root.cardCount - 1))
        height: root.isPortrait
            ? (root.activeCardH * root.cardCount + root.activeGap * (root.cardCount - 1))
            : root.activeCardH

        Behavior on anchors.horizontalCenterOffset {
            NumberAnimation { duration: 1200; easing.type: Easing.InOutSine }
        }
        Behavior on anchors.verticalCenterOffset {
            NumberAnimation { duration: 1200; easing.type: Easing.InOutSine }
        }

        FlipCard {
            id: hourCard
            x: 0
            y: 0
            width: root.activeCardW
            height: root.activeCardH
            text: root.hourText
            cardTop: root.cardTop
            cardBottom: root.cardBottom
            cardBorder: root.cardBorder
            textColor: root.textColor
            seamColor: root.seamColor
            isDark: root.isDark
            fontFamily: root.fontFamily
            badgeText: root.showAmPmOnTopCard ? root.ampmText : ""
            badgeTop: true
        }

        FlipCard {
            id: minuteCard
            x: root.isPortrait ? 0 : (root.activeCardW + root.activeGap)
            y: root.isPortrait ? (root.activeCardH + root.activeGap) : 0
            width: root.activeCardW
            height: root.activeCardH
            text: root.minuteText
            cardTop: root.cardTop
            cardBottom: root.cardBottom
            cardBorder: root.cardBorder
            textColor: root.textColor
            seamColor: root.seamColor
            isDark: root.isDark
            fontFamily: root.fontFamily
        }

        FlipCard {
            id: secCard
            visible: root.cardCount === 3
            x: root.isPortrait ? 0 : (root.activeCardW * 2 + root.activeGap * 2)
            y: root.isPortrait ? (root.activeCardH * 2 + root.activeGap * 2) : 0
            width: root.activeCardW
            height: root.activeCardH
            text: root.secondText
            cardTop: root.cardTop
            cardBottom: root.cardBottom
            cardBorder: root.cardBorder
            textColor: root.textColor
            seamColor: root.seamColor
            isDark: root.isDark
            fontFamily: root.fontFamily
            flipDuration: 280
            animateOnChange: visible
        }
    }
}
