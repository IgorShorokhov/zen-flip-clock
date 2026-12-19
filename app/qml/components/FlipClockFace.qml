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
    property color cardTop: "#141418"
    property color cardBottom: "#0B0B0E"
    property color cardBorder: "#23232A"
    property color textColor: "#F2F2F0"
    property color seamColor: "#000000"
    property bool isDark: true
    property string fontFamily: ""
    property real cardSpacing: 16
    property bool forceHorizontal: false
    property bool showSecondsCard: false
    property bool showAmPmOnTopCard: true

    readonly property bool isPortrait: !forceHorizontal && (height > width * 1.06)

    readonly property real _portraitGap: Math.max(12, Math.round(Math.min(width, height) * 0.042))
    readonly property real _landscapeGap: Math.max(14, Math.round(Math.min(width, height) * 0.048))

    readonly property real _pMainH: showSeconds
        ? Math.min((height - _portraitGap * 2) * 0.40, width * 0.90)
        : Math.min((height - _portraitGap) * 0.48, width * 0.92)
    readonly property real _pCardW: Math.min(width, _pMainH * 1.06)
    readonly property real _pSecH: Math.max(54, Math.round(_pMainH * 0.34))

    readonly property real _lCardsCount: showSeconds && showSecondsCard ? 2.65 : 2.0
    readonly property real _lAvailW: width - _landscapeGap * (showSeconds ? 2 : 1)
    readonly property real _lCardW: Math.min(_lAvailW / _lCardsCount, height * 0.96)
    readonly property real _lCardH: Math.min(height, _lCardW * 1.04)
    readonly property real _lSecW: _lCardW * 0.56
    readonly property real _lSecH: _lCardH * 0.56

    readonly property real activeCardW: isPortrait ? _pCardW : _lCardW
    readonly property real activeCardH: isPortrait ? _pMainH : _lCardH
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
            : (root.activeCardW * 2 + root.activeGap + (root.showSeconds ? (root.showSecondsCard ? (root._lSecW + root.activeGap) : 0) : 0))
        height: root.isPortrait
            ? (root.activeCardH * 2 + root.activeGap + (root.showSeconds ? (root._pSecH + root.activeGap) : 0))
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
            visible: root.showSeconds && (root.isPortrait || root.showSecondsCard)
            x: root.isPortrait
                ? (deck.width - width) / 2
                : (root.activeCardW * 2 + root.activeGap * 2)
            y: root.isPortrait
                ? (root.activeCardH * 2 + root.activeGap * 2)
                : (deck.height - height)
            width: root.isPortrait ? Math.max(88, root._pSecH * 1.65) : root._lSecW
            height: root.isPortrait ? root._pSecH : root._lSecH
            text: root.secondText
            cardTop: root.cardTop
            cardBottom: root.cardBottom
            cardBorder: root.cardBorder
            textColor: root.textColor
            seamColor: root.seamColor
            isDark: root.isDark
            fontFamily: root.fontFamily
            fontPixelSize: Math.max(16, Math.round(height * 0.56))
            cornerRadius: Math.max(10, Math.round(height * 0.16))
            seamHeight: Math.max(1, Math.round(height * 0.02))
            flipDuration: 260
            animateOnChange: visible
        }
    }
}
