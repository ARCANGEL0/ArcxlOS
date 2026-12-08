import QtQuick

// A hard drop shadow printed as a checkerboard in the mode's accent, offset down-right of its parent; Replika and
// bartmoss, not covert. Only the strips that show past the window are drawn, so it works under see-through frames.
//   HatchShadow {}   (a child of the window's container; it follows its fade and scale)
Canvas {
    id: hs
    property int offset: 14
    property int dot: 2
    property color color: Theme.accent
    // the gaps between the checks, solid so nothing behind shows through
    property color ground: Theme.bg
    visible: !Theme.covert
    x: offset
    y: offset
    width: parent ? parent.width : 0
    height: parent ? parent.height : 0
    z: -1
    renderStrategy: Canvas.Cooperative
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    onColorChanged: requestPaint()
    onGroundChanged: requestPaint()
    onVisibleChanged: if (visible) requestPaint()
    onPaint: {
        const g = getContext("2d");
        g.reset();
        g.fillStyle = hs.ground;
        g.fillRect(width - offset, 0, offset, height);
        g.fillRect(0, height - offset, width - offset, offset);
        g.fillStyle = hs.color;
        const cols = Math.ceil(width / dot), rows = Math.ceil(height / dot);
        // cells under the window itself stay empty
        const inX = Math.floor((width - offset) / dot), inY = Math.floor((height - offset) / dot);
        for (let r = 0; r < rows; r++)
            for (let c = (r < inY ? inX : 0); c < cols; c++)
                if ((r + c) % 2 === 0)
                    g.fillRect(c * dot, r * dot, dot, dot);
    }
}
