import QtQuick
import QtQuick.Shapes

// Covert's list row tab with an arrow, white when selected. Use `highlight` / `highlightEdge` for the row's fill.
Item {
    id: tab
    property bool on: false
    implicitWidth: 14

    readonly property color highlight: Qt.rgba(1, 1, 1, 0.3)
    readonly property color highlightEdge: Qt.rgba(1, 1, 1, 0.45)

    Rectangle {
        anchors.fill: parent
        color: tab.on ? "#eef0f1" : Theme.lift
        Behavior on color {
            ColorAnimation { duration: 90 }
        }
    }
    Shape {
        anchors.centerIn: parent
        width: 5
        height: 8
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: "transparent"
            fillColor: tab.on ? Theme.selectFg : Qt.alpha(Theme.muted, 0.7)
            PathSvg { path: "M0 0L5 4L0 8Z" }
        }
    }
}
