import QtQuick

Text {
    id: root

    required property var theme
    property string role: "bodyLarge"
    property bool strong: false
    property bool digits: false

    readonly property var spec: theme.typeScale[role] || theme.typeScale.bodyLarge

    color: theme.textOnSurface
    font.family: theme.fontFamily
    font.pixelSize: spec[0]
    font.letterSpacing: spec[2]
    font.weight: strong ? Font.DemiBold : spec[3]
    font.features: digits ? ({ "tnum": 1, "lnum": 1 }) : ({})
    lineHeight: spec[1]
    lineHeightMode: Text.FixedHeight
    verticalAlignment: Text.AlignVCenter
}
