import QtQuick

// KASASAGI OS's mark: seven downward triangles on a triangle grid, fitted and centred, in `color`. `gap`
// shrinks each triangle for small sizes. Same shape in desktop.nix (plymouth) and fastfetch.
Canvas {
    id: mark
    property color color: Theme.accent
    property real gap: 0
    // [left, top row, size] in grid units
    readonly property var cells: [[1.5, 0, 1], [0, 1, 2], [2, 1, 2], [1.5, 2, 1], [0, 3, 1], [1, 3, 2], [3, 3, 1]]
    onColorChanged: requestPaint()
    onGapChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    onPaint: {
        const g = getContext("2d");
        g.reset();
        const h = Math.sqrt(3) / 2, k = Math.min(width / 4, height / (5 * h));
        const ox = (width - 4 * k) / 2, oy = (height - 5 * h * k) / 2;
        g.fillStyle = String(color);
        for (const [x, y, s] of cells) {
            let p = [[x, y * h], [x + s, y * h], [x + s / 2, (y + s) * h]].map(([a, b]) => [ox + a * k, oy + b * k]);
            if (gap > 0) {
                const cx = (p[0][0] + p[1][0] + p[2][0]) / 3, cy = (p[0][1] + p[1][1] + p[2][1]) / 3;
                const f = Math.max(0, 1 - gap / (s * k * 0.3));
                p = p.map(([a, b]) => [cx + (a - cx) * f, cy + (b - cy) * f]);
            }
            g.beginPath();
            g.moveTo(p[0][0], p[0][1]);
            g.lineTo(p[1][0], p[1][1]);
            g.lineTo(p[2][0], p[2][1]);
            g.closePath();
            g.fill();
        }
    }
}
