import QtQuick

// The title pill in a window's header bar, in Theme.pixelFont.
Rectangle {
    id: pill
    property alias text: label.text
    // false: text only, no box
    property bool boxed: true
    // for panels with their own palette
    property color boxColor: Theme.fg
    property color textColor: boxed ? Theme.bg : Theme.bandTitle

    implicitWidth: label.implicitWidth + (boxed ? 24 : 0)
    implicitHeight: 18
    color: boxed ? pill.boxColor : "transparent"

    BarText {
        id: label
        font.family: Theme.pixelFont
        // covert: Orbitron semibold, wide spacing
        font.weight: Theme.icons ? Font.DemiBold : Font.Normal
        font.variableAxes: Theme.icons ? { "wght": 600 } : {}
        anchors.centerIn: parent
        color: pill.textColor
        font.pixelSize: Theme.icons ? 16 : Theme.fontSize + 6
        font.letterSpacing: Theme.icons ? 3 : 1.5
            }
}
