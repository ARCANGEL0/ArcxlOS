import QtQuick

// Panel surface. Replika / bartmoss: grain and scanlines like the backdrop. Covert: Theme.panelBg, see-through
// for Hyprland's blur, plus `shards` on menu-like windows. Repaints on resize and mode change.
Canvas {
    id: carbon
    property bool shards: false
    onShardsChanged: requestPaint()
    Connections {
        target: Theme
        function onModeChanged() { carbon.requestPaint(); }
    }
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    function facets(ctx, w, h) {
        // seeded (mulberry32), so a window always gets the same shards
        let seed = Math.round(w * 7919 + h);
        const rnd = () => {
            seed = (seed + 0x6D2B79F5) | 0;
            let t = Math.imul(seed ^ seed >>> 15, 1 | seed);
            t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t;
            return ((t ^ t >>> 14) >>> 0) / 4294967296;
        };
        const cell = 130;
        const cols = Math.ceil(w / cell) + 1, rows = Math.ceil(h / cell) + 1;
        const pts = [];
        for (let r = 0; r <= rows; r++)
            for (let c = 0; c <= cols; c++) {
                const edge = r === 0 || c === 0 || r === rows || c === cols;
                pts.push([c * cell + (edge ? 0 : (rnd() - 0.5) * cell * 0.8), r * cell + (edge ? 0 : (rnd() - 0.5) * cell * 0.8)]);
            }
        const at = (r, c) => pts[r * (cols + 1) + c];
        const tri = (a, b, d) => {
            const light = rnd() < 0.5;
            ctx.fillStyle = light ? "rgba(255,255,255," + (rnd() * 0.035).toFixed(3) + ")" : "rgba(0,0,0," + (rnd() * 0.18).toFixed(3) + ")";
            ctx.beginPath();
            ctx.moveTo(a[0], a[1]);
            ctx.lineTo(b[0], b[1]);
            ctx.lineTo(d[0], d[1]);
            ctx.closePath();
            ctx.fill();
        };
        for (let r = 0; r < rows; r++)
            for (let c = 0; c < cols; c++) {
                const p = at(r, c), q = at(r, c + 1), s = at(r + 1, c), t = at(r + 1, c + 1);
                if (rnd() < 0.5) {
                    tri(p, q, t);
                    tri(p, t, s);
                } else {
                    tri(p, q, s);
                    tri(q, t, s);
                }
            }
    }
    onPaint: {
        const ctx = getContext("2d");
        const w = width, h = height;
        ctx.reset();
        if (!Theme.textured) {
            const c = Theme.panelBg;
            ctx.fillStyle = "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + "," + c.a + ")";
            ctx.fillRect(0, 0, w, h);
            if (Theme.icons && carbon.shards)
                facets(ctx, w, h);
            return;
        }
        ctx.fillStyle = Theme.ice ? "#070b1a" : "#161616";
        ctx.fillRect(0, 0, w, h);
        for (let i = 0; i < w * h / 40; i++) {
            const l = Math.random() < 0.5;
            ctx.fillStyle = l ? "rgba(255,255,255," + (Math.random() * 0.05) + ")" : "rgba(0,0,0," + (Math.random() * 0.25) + ")";
            ctx.fillRect(Math.random() * w, Math.random() * h, 1 + (Math.random() < 0.2 ? 1 : 0), 1);
        }
        ctx.fillStyle = "rgba(0,0,0,0.3)";
        for (let y = 0; y < h; y += 3)
            ctx.fillRect(0, y, w, 1);
    }
}
