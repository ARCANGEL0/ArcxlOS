import QtQuick

// Makes a control reachable by the panel keys. Put one inside the control:
//   NavSpot { activate: () => toggle(); adjust: d => setLevel(level + d * 5) }
// activate: Enter / Space; adjust(step): H / L. DropPanel walks the showing ones in reading order (J / K).
// `solid` rows get a white bar under them; bind the text colour to `boxed`.
Item {
    id: spot
    objectName: "navspot"
    anchors.fill: parent
    z: -1
    property var activate: null
    property var adjust: null
    property bool solid: false
    readonly property bool boxed: solid && current && !Theme.icons
    // set by DropPanel
    property bool current: false
    // how far the plate and brackets reach past the control
    property real pad: 4

    Rectangle {
        x: -spot.pad
        y: -spot.pad
        width: spot.width + spot.pad * 2
        height: spot.height + spot.pad * 2
        visible: spot.solid
        color: Theme.icons ? Qt.alpha(Theme.select, 0.1) : Theme.select
        opacity: spot.current ? 1 : 0
        Behavior on opacity {
            NumberAnimation { duration: 90 }
        }
    }
    Brackets {
        anchors.fill: parent
        always: true
        on: spot.current
        out: spot.solid ? spot.pad + 3 : 3
        arm: 7
        weight: Theme.icons ? 1.5 : 2
        ink: Theme.icons ? Theme.fg : Theme.select
    }
}
