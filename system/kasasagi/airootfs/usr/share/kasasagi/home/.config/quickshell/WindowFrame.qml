import QtQuick

// A window's lit double rule (the hatched windows: power menu, cheat sheet, switcher, prompt island): a 2 px line in
// the active frame colour, a dark gap, and a thin dimmer line inside it, over the HatchShadow in the resting colour.
// Covert has no frames.
//   WindowFrame { anchors.fill: parent }
Item {
    id: wf
    property color color: Theme.frameHot
    visible: !Theme.icons
    Rectangle {
        anchors.fill: parent
        color: "transparent"
        border.width: 2
        border.color: wf.color
    }
    Rectangle {
        anchors.fill: parent
        anchors.margins: 4
        color: "transparent"
        border.width: 1
        border.color: wf.color
        opacity: 0.55
    }
}
