import QtQuick

// Covert's voice trace: bars either side of a centre line swinging with the sound. The Infolink call's, and
// covert SIGNAL's spectrum.
Item {
    id: trace
    property var levels: []
    property int n: 56
    readonly property real slot: width / n
    readonly property real energy: levels.length ? levels.reduce((t, v) => t + v, 0) / levels.length : 0

    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: 1
        color: Theme.lift
    }
    Repeater {
        model: trace.n
        Rectangle {
            required property int index
            readonly property real centre: 1 - Math.pow(Math.abs(index - (trace.n - 1) / 2) / ((trace.n - 1) / 2), 1.6)
            readonly property real own: trace.levels.length ? (trace.levels[(index * 7) % trace.levels.length] ?? 0) : 0
            readonly property real lv: Math.min(1, (0.25 + 0.75 * centre) * (0.35 * trace.energy + 0.9 * own) * 1.8)
            x: Math.round(index * trace.slot)
            width: Math.max(1, Math.round(trace.slot * 0.5))
            height: Math.max(1, Math.round(lv * trace.height))
            anchors.verticalCenter: parent.verticalCenter
            color: Theme.soft
            Behavior on height {
                NumberAnimation { duration: 70 }
            }
        }
    }
}
