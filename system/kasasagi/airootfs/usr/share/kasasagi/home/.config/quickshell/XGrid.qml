import QtQuick

// Covert's faint × grid for empty areas, centred so the margins match. Repaints only on resize.
Canvas {
    id: grid
    property int step: 26
    property real size: 2.5
    property color ink: Qt.alpha(Theme.fg, 0.1)
    visible: Theme.icons
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    onInkChanged: requestPaint()
    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        const nx = Math.floor((width - 2 * size) / step) + 1, ny = Math.floor((height - 2 * size) / step) + 1;
        if (nx < 1 || ny < 1)
            return;
        const x0 = (width - (nx - 1) * step) / 2, y0 = (height - (ny - 1) * step) / 2;
        ctx.strokeStyle = String(ink);
        ctx.lineWidth = 1;
        ctx.beginPath();
        for (let j = 0; j < ny; j++)
            for (let i = 0; i < nx; i++) {
                const x = Math.round(x0 + i * step) + 0.5, y = Math.round(y0 + j * step) + 0.5;
                ctx.moveTo(x - size, y - size);
                ctx.lineTo(x + size, y + size);
                ctx.moveTo(x + size, y - size);
                ctx.lineTo(x - size, y + size);
            }
        ctx.stroke();
    }
}
