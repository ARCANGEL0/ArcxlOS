import QtQuick

// Covert's selection corners around an item. anchors.fill the item, set `on`; `out` pushes them outside the
// edges (0 inside a clipped list). Covert only unless `always`.
Item {
    id: root
    property bool on: false
    property real out: 0
    property real arm: 8           // the length of each corner's two strokes
    property real weight: 1.5      // their thickness
    property color ink: Theme.fg
    // every mode (keyboard cursor, NavSpot)
    property bool always: false

    visible: (Theme.icons || always) && opacity > 0
    opacity: on ? 1 : 0
    Behavior on opacity {
        NumberAnimation { duration: Theme.motionMs; easing.type: Theme.motionEase }
    }
    property real spread: on ? 0 : 4
    Behavior on spread {
        NumberAnimation { duration: Theme.motionMs; easing.type: Theme.motionEase }
    }

    readonly property real d: out + spread

    component Corner: Item {
        id: c
        property bool atRight: false
        property bool atBottom: false
        width: root.arm
        height: root.arm
        x: atRight ? root.width + root.d - width : -root.d
        y: atBottom ? root.height + root.d - height : -root.d
        Rectangle {
            width: parent.width
            height: root.weight
            y: c.atBottom ? parent.height - height : 0
            color: root.ink
        }
        Rectangle {
            width: root.weight
            height: parent.height
            x: c.atRight ? parent.width - width : 0
            color: root.ink
        }
    }

    Corner {}
    Corner { atRight: true }
    Corner { atBottom: true }
    Corner { atRight: true; atBottom: true }
}
