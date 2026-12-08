import QtQuick
import QtQuick.Layouts

// Empty inventory slot: outlined box, an X, a caption.
Item {
    id: slot
    property string text
    Layout.fillWidth: true
    implicitHeight: 44

    Rectangle {
        anchors.fill: parent
        color: "transparent"
        border.width: 1
        border.color: Theme.border
    }
    Item {
        id: lines
        anchors.fill: parent
        anchors.margins: 1
        clip: true
        readonly property real diag: Math.sqrt(width * width + height * height)
        readonly property real ang: Math.atan2(height, width)
        readonly property real gap: (label.implicitWidth + 16) / 2 / Math.cos(ang)
        readonly property real seg: Math.max(0, diag / 2 - gap)

        Repeater {
            model: [[1, 1], [1, -1], [-1, 1], [-1, -1]]
            Rectangle {
                required property var modelData
                readonly property real a: lines.ang * modelData[1]
                readonly property real d: (lines.gap + lines.seg / 2) * modelData[0]
                width: lines.seg
                height: 1
                color: Theme.border
                x: lines.width / 2 + d * Math.cos(a) - width / 2
                y: lines.height / 2 + d * Math.sin(a)
                rotation: a * 180 / Math.PI
            }
        }
    }
    BarText {
        id: label
        anchors.centerIn: parent
        text: slot.text
        color: Theme.muted
        font.pixelSize: Theme.fontSize - 2
        font.letterSpacing: 1
    }
}
