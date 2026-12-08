import QtQuick

// A shadow printed in dots: an ordered (Bayer 4×4) dither thinning from `from` (coverage at the top) to nothing at
// the bottom, in square `dot`-sized pixels. Hard-edged on purpose, so it sits with bartmoss's blocky panels.
//   DitherShadow { width: panel.width; height: 28; color: Theme.bg }
Canvas {
    id: ds
    property color color: "#000000"
    property int dot: 2
    property real from: 0.85
    renderStrategy: Canvas.Cooperative
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    onColorChanged: requestPaint()
    onPaint: {
        const g = getContext("2d");
        g.reset();
        g.fillStyle = ds.color;
        const bayer = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5];
        const cols = Math.ceil(width / dot), rows = Math.ceil(height / dot);
        for (let r = 0; r < rows; r++) {
            const cover = from * (1 - (r + 0.5) / rows);
            for (let c = 0; c < cols; c++)
                if ((bayer[(r % 4) * 4 + c % 4] + 0.5) / 16 < cover)
                    g.fillRect(c * dot, r * dot, dot, dot);
        }
    }
}
