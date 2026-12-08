import QtQuick
import QtQuick.Shapes

// Small status tag. kind: caution, danger, info, black, white.
Rectangle {
    id: pill
    property string kind: "caution"
    property alias text: label.text
    property bool blink: false
    property bool icon: false            // render text as an icon-font glyph
    // bare: no box, the label coloured by state (covert)
    property bool bare: false

    property bool triangle: false
    readonly property bool warn: triangle && !bare && (kind === "caution" || kind === "danger")
    readonly property color ink: bare ? (kind === "danger" ? Theme.bad : kind === "caution" ? Theme.warn : Theme.good)
        : kind === "danger" || kind === "black" ? Theme.fg : Theme.ice ? Theme.bg : "#000000"

    implicitWidth: label.implicitWidth + (bare ? 4 : 14 + (warn ? 12 : 0))
    implicitHeight: 26
    color: bare ? "transparent" : kind === "white" ? Theme.fg : kind === "danger" ? Theme.danger : kind === "info" ? Theme.teal : kind === "black" ? "#000000" : Theme.warn
    border.width: kind === "black" && !bare ? 1 : 0
    border.color: Theme.border

    Shape {
        visible: pill.warn
        x: 6
        y: (pill.height - 8) / 2
        width: 9
        height: 8
        ShapePath {
            fillColor: pill.ink
            strokeColor: "transparent"
            startX: 4.5
            startY: 0
            PathLine { x: 9; y: 8 }
            PathLine { x: 0; y: 8 }
        }
    }

    BarText {
        id: label
        x: pill.bare ? 2 : pill.warn ? 19 : 7
        anchors.verticalCenter: parent.verticalCenter
        color: pill.ink
        font.family: pill.icon ? Theme.iconFont : Theme.font
        // a lone glyph runs a bit larger than text
        font.pixelSize: pill.icon && pill.bare ? Theme.fontSize + 3 : Theme.fontSize - 2
        font.weight: Font.Bold
        font.letterSpacing: 1
    }

    SequentialAnimation on opacity {
        running: pill.blink && pill.visible
        loops: Animation.Infinite
        onRunningChanged: if (!running) pill.opacity = 1
        NumberAnimation { to: 0.35; duration: 500 }
        NumberAnimation { to: 1; duration: 500 }
    }
}
