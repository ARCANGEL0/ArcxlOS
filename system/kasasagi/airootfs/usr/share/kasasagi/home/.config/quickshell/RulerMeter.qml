import QtQuick

// Volume meter: tick ruler (5% / 10% / 100%), a line to the level, a marker. Same look as the volume OSD.
Item {
    id: ruler
    property real value: 0
    readonly property real level: Math.max(0, Math.min(1, value))
    readonly property real endX: Math.round(level * (width - 1))
    implicitHeight: 18

    Repeater {
        model: 21
        delegate: Rectangle {
            required property int index
            x: Math.round(index / 20 * (ruler.width - 1))
            width: 1
            height: index === 20 ? ruler.height * 0.8 : index % 2 === 0 ? ruler.height * 0.55 : ruler.height * 0.28
            anchors.bottom: parent.bottom
            color: index <= Math.round(ruler.level * 20) ? Theme.fg : Theme.border
        }
    }

    Rectangle {
        y: ruler.height - 2
        width: ruler.endX
        height: 2
        color: Theme.fg
    }

    Rectangle {
        x: Math.min(ruler.width - 2, ruler.endX - 1)
        width: 2
        height: ruler.height
        color: Theme.accent
        Behavior on x {
            NumberAnimation { duration: 90 }
        }
    }
}
