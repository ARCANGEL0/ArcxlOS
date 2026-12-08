import QtQuick
import QtQuick.Shapes

// Rectangle with cut bottom-right (and optionally bottom-left) corner: `fill` plus an optional outline.
Shape {
    id: frame
    property int cut: 12
    property bool cutRight: true
    property bool cutLeft: false
    property bool cutTopLeft: false   // also cut the top-left corner
    property bool cutTop: false   // put the cut corners at the top instead of the bottom
    property color fill: Theme.bg
    property color stroke: Theme.frame
    property real strokeWidth: 2
    readonly property real h: strokeWidth / 2
    preferredRendererType: Shape.CurveRenderer
    transform: Scale {
        yScale: frame.cutTop ? -1 : 1
        origin.y: frame.height / 2
    }

    ShapePath {
        fillColor: frame.fill
        strokeColor: frame.strokeWidth > 0 ? frame.stroke : "transparent"
        strokeWidth: Math.max(0, frame.strokeWidth)
        joinStyle: ShapePath.MiterJoin
        startX: frame.cutTopLeft ? frame.cut : frame.h
        startY: frame.h
        PathLine { x: frame.width - frame.h; y: frame.h }
        PathLine { x: frame.width - frame.h; y: frame.height - (frame.cutRight ? frame.cut : frame.h) }
        PathLine { x: frame.width - (frame.cutRight ? frame.cut : frame.h); y: frame.height - frame.h }
        PathLine { x: frame.cutLeft ? frame.cut : frame.h; y: frame.height - frame.h }
        PathLine { x: frame.h; y: frame.height - (frame.cutLeft ? frame.cut : frame.h) }
        PathLine { x: frame.h; y: frame.cutTopLeft ? frame.cut : frame.h }
        PathLine { x: frame.cutTopLeft ? frame.cut : frame.h; y: frame.h }
    }
}
