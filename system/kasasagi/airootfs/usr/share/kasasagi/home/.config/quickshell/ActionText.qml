import QtQuick
import QtQuick.Layouts

// A word action (CONNECT, FORGET, ...): grey caps, accent on hover. `boxed`: covert's bordered footer button.
BarText {
    id: action
    signal clicked
    property bool boxed: false
    readonly property bool box: boxed && Theme.icons
    // forced colour (e.g. on a highlighted row); transparent: its own
    property color ink: "transparent"
    color: ink.a > 0 ? ink : box ? Theme.fg : hover.hovered ? Theme.accent : Theme.muted
    leftPadding: box ? 12 : 0
    rightPadding: box ? 12 : 0
    topPadding: box ? 5 : 0
    bottomPadding: box ? 5 : 0
    // air under the box so it clears the panel's bottom edge
    Layout.bottomMargin: box ? 6 : 0
    Rectangle {
        visible: action.box
        z: -1
        anchors.fill: parent
        color: hover.hovered ? Theme.lift : Qt.alpha(Theme.chip, 0.85)
        border.width: 1
        border.color: hover.hovered ? Theme.fg : Qt.alpha(Theme.fg, 0.3)
    }
    font.pixelSize: Theme.fontSize - 2
    font.letterSpacing: 1

    HoverHandler {
        id: hover
        cursorShape: Qt.PointingHandCursor
    }
    TapHandler {
        onTapped: action.clicked()
    }
}
