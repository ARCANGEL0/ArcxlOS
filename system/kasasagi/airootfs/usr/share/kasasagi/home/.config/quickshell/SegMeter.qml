import QtQuick

// Block meter, value 0..1 lights segments from the left (the sliders).
Item {
    id: meter
    property real value: 0
    property color fill: Theme.accentFg
    property color track: Theme.border
    property int gap: 2
    readonly property int count: Math.max(1, Math.floor((width + gap) / 10))
    readonly property int lit: Math.round(Math.max(0, Math.min(1, value)) * count)
    implicitHeight: 14

    Repeater {
        model: meter.count
        delegate: Rectangle {
            required property int index
            readonly property real w: (meter.width - (meter.count - 1) * meter.gap) / meter.count
            x: Math.round(index * (w + meter.gap))
            width: Math.round((index + 1) * (w + meter.gap) - meter.gap) - x
            height: meter.height
            color: index < meter.lit ? meter.fill : meter.track
        }
    }
}
