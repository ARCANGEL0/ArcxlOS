import QtQuick

// The organizer's arrangement board in all three designs: the grid at the layout's scale with the monitors as
// tiles. `org` is Displays.qml. Style flags: `plus` (Signalis crosshairs), `holo` (bartmoss), `phosphor`
// (Replika); covert is the default.
Item {
    id: board
    required property var org
    property bool plus: false
    property bool holo: false
    readonly property color holoInk: Theme.cyan
    property bool phosphor: false
    // line ink, and the colour cut out of the solid one
    property color ph: "#e8e4da"
    property color phCut: "#050505"

    readonly property var world: org.field
    readonly property real k: Math.min(width / world.w, height / world.h)
    readonly property real ox: (width - world.w * k) / 2
    readonly property real oy: (height - world.h * k) / 2

    Canvas {
        id: slots
        anchors.fill: parent
        readonly property var w: board.world
        readonly property color ink: Theme.icons ? Qt.alpha(Theme.fg, 0.16) : board.holo ? Theme.dim : Theme.border
        onWChanged: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onInkChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            const k = board.k, c = org.cell * k, nx = Math.round(w.w / org.cell), ny = Math.round(w.h / org.cell);
            ctx.strokeStyle = String(ink);
            ctx.lineWidth = 1;
            if (board.phosphor) {
                ctx.strokeStyle = String(Qt.alpha(board.ph, 0.22));
                ctx.beginPath();
                for (let i = 0; i <= nx; i++)
                    for (let j = 0; j <= ny; j++) {
                        const px = Math.round(board.ox + i * c) + 0.5, py = Math.round(board.oy + j * c) + 0.5;
                        ctx.moveTo(px - 3, py); ctx.lineTo(px + 3, py);
                        ctx.moveTo(px, py - 3); ctx.lineTo(px, py + 3);
                    }
                ctx.stroke();
                return;
            }
            // the full grid is covert's; Signalis's board has only crosshairs
            if (!board.plus) {
            if (Theme.icons || board.holo) {
                ctx.fillStyle = board.holo ? "rgba(0,0,0,0.5)" : "rgba(255,255,255,0.035)";
                for (let i = 0; i < nx; i++)
                    for (let j = 0; j < ny; j++)
                        ctx.fillRect(Math.round(board.ox + i * c) + 2, Math.round(board.oy + j * c) + 2, Math.round(c) - 3, Math.round(c) - 3);
            }
            ctx.strokeRect(board.ox + 0.5, board.oy + 0.5, nx * c, ny * c);
            ctx.beginPath();
            for (let i = 1; i < nx; i++) {
                const x = Math.round(board.ox + i * c) + 0.5;
                ctx.moveTo(x, board.oy); ctx.lineTo(x, board.oy + ny * c);
            }
            for (let j = 1; j < ny; j++) {
                const y = Math.round(board.oy + j * c) + 0.5;
                ctx.moveTo(board.ox, y); ctx.lineTo(board.ox + nx * c, y);
            }
            ctx.stroke();
            }
            if (board.plus) {
                ctx.strokeStyle = String(Theme.fg);
                ctx.lineWidth = 2;
                const t = Math.min(7, c / 6), step = 2 * c;
                // on the grid's crossings, none cut off at the edges
                const x0 = board.ox - Math.floor(board.ox / step) * step, y0 = board.oy - Math.floor(board.oy / step) * step;
                ctx.beginPath();
                for (let x = x0; x <= width - t; x += step)
                    for (let y = y0; y <= height - t; y += step) {
                        if (x < t || y < t)
                            continue;
                        const px = Math.round(x), py = Math.round(y);
                        ctx.moveTo(px - t, py); ctx.lineTo(px + t, py);
                        ctx.moveTo(px, py - t); ctx.lineTo(px, py + t);
                    }
                ctx.stroke();
            }
        }
    }

    // alignment guides while carrying
    Repeater {
        model: org.guides
        Rectangle {
            required property var modelData
            readonly property bool vert: modelData.axis === "x"
            z: 3
            x: vert ? Math.round(board.ox + (modelData.v - board.world.x) * board.k) : board.ox
            y: vert ? board.oy : Math.round(board.oy + (modelData.v - board.world.y) * board.k)
            width: vert ? 1 : board.world.w * board.k
            height: vert ? board.world.h * board.k : 1
            color: board.phosphor ? board.ph : Theme.icons || board.holo ? Theme.accent : Theme.warn
            opacity: 0.85
        }
    }

    // the carried monitor's ghost
    Rectangle {
        readonly property var r: org.lifted ? org.rect(org.lifted) : null
        visible: org.carrying && r !== null
        x: r ? board.ox + (r.x - board.world.x) * board.k : 0
        y: r ? board.oy + (r.y - board.world.y) * board.k : 0
        width: r ? r.w * board.k : 0
        height: r ? r.h * board.k : 0
        color: "transparent"
        border.width: 1
        border.color: Theme.icons ? Qt.alpha(Theme.fg, 0.3) : board.phosphor ? Qt.alpha(board.ph, 0.35) : Theme.dim
    }

    Repeater {
        model: org.mons
        Item {
            id: tile
            required property var modelData
            required property int index
            readonly property var r: org.rect(modelData)
            readonly property bool chosen: index === org.sel
            readonly property bool held: chosen && org.carrying
            visible: !modelData.off
            x: board.ox + (r.x - board.world.x) * board.k - (held ? 6 : 0)
            y: board.oy + (r.y - board.world.y) * board.k - (held ? 6 : 0)
            width: r.w * board.k
            height: r.h * board.k
            z: held ? 2 : chosen ? 1 : 0
            Behavior on x {
                NumberAnimation { duration: 90; easing.type: Easing.OutCubic }
            }
            Behavior on y {
                NumberAnimation { duration: 90; easing.type: Easing.OutCubic }
            }

            Rectangle {
                visible: tile.held
                x: 6
                y: 6
                width: parent.width
                height: parent.height
                color: Qt.rgba(0, 0, 0, 0.45)
            }
            Rectangle {
                visible: !board.phosphor
                anchors.fill: parent
                color: Theme.icons ? (tile.chosen ? Qt.rgba(0.75, 0.77, 0.78, tile.held ? 0.42 : 0.3) : Qt.rgba(1, 1, 1, 0.04))
                    : board.holo ? (tile.chosen ? Theme.titleBar : Theme.surface)
                    : tile.held ? Theme.surface : Theme.bg
                border.width: Theme.icons ? 1 : tile.chosen ? 2 : 1
                border.color: Theme.icons ? Qt.alpha(Theme.fg, tile.chosen ? 0.5 : 0.18)
                    : board.holo ? (tile.chosen ? Theme.accent : Theme.select)
                    : tile.chosen ? Theme.select : Theme.border
            }
            // a bar along its top edge, wherever rotation puts it
            Rectangle {
                visible: !Theme.icons && !board.phosphor
                readonly property int t: tile.modelData.transform
                color: board.holo ? (tile.chosen ? Theme.accent : Qt.alpha(board.holoInk, 0.6)) : tile.chosen ? (Theme.icons ? Theme.accent : Theme.select) : Theme.muted
                x: t === 3 ? parent.width - 5 : 0
                y: t === 2 ? parent.height - 5 : 0
                width: t % 2 ? 5 : parent.width
                height: t % 2 ? parent.height : 5
            }
            Column {
                visible: !Theme.icons && !board.phosphor
                anchors.centerIn: parent
                spacing: 2
                BarText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: tile.modelData.name
                    font.family: Theme.pixelFont
                    font.pixelSize: Math.max(18, Math.min(36, tile.width / 6))
                    color: board.holo ? (tile.chosen ? Theme.accent : board.holoInk) : tile.chosen ? (Theme.icons ? Theme.accent : Theme.fg) : Theme.fg
                }
                BarText {
                    id: modeLine
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: implicitWidth < tile.width - 12
                    text: tile.modelData.mode.split("@")[0].replace("x", "×") + " · " + Math.round(Number(tile.modelData.mode.split("@")[1])) + " HZ"
                    color: Theme.icons ? Theme.muted : board.holo ? Qt.alpha(board.holoInk, 0.75) : Qt.alpha(Theme.fg, 0.75)
                    font.family: Theme.pixelFont
                    font.pixelSize: Math.max(17, Math.min(24, tile.width / 12))
                }
            }
            // covert: the screen in line work, name and Hz in the corners, a gold workspace badge
            Canvas {
                visible: Theme.icons
                anchors.fill: parent
                anchors.margins: Math.max(10, Math.min(tile.width, tile.height) * 0.16)
                anchors.bottomMargin: Math.max(26, tile.height * 0.22)
                readonly property real aspect: tile.r.w / tile.r.h
                readonly property int turn: tile.modelData.transform
                readonly property color ink: tile.chosen ? Theme.fg : Qt.alpha(Theme.fg, 0.7)
                onAspectChanged: requestPaint()
                onTurnChanged: requestPaint()
                onInkChanged: requestPaint()
                onWidthChanged: requestPaint()
                onHeightChanged: requestPaint()
                onPaint: {
                    const ctx = getContext("2d");
                    ctx.reset();
                    let h = height - 8, w = h * aspect;
                    if (w > width) { w = width; h = w / aspect; }
                    const x = (width - w) / 2, y = (height - 8 - h) / 2;
                    ctx.strokeStyle = String(ink);
                    ctx.lineWidth = 1.5;
                    ctx.strokeRect(x, y, w, h);
                    ctx.strokeRect(x + 4, y + 4, w - 8, h - 8);
                    ctx.fillStyle = String(ink);
                    if (turn % 2) ctx.fillRect(turn === 1 ? x : x + w - 3, y, 3, h);
                    else ctx.fillRect(x, turn === 2 ? y + h - 3 : y, w, 3);
                    ctx.fillRect(width / 2 - 1, y + h, 2, 6);
                    ctx.fillRect(width / 2 - 10, y + h + 6, 20, 1.5);
                }
            }
            Text {
                visible: Theme.icons
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                anchors.margins: 8
                text: tile.modelData.name
                color: Theme.fg
                font.family: Theme.font
                font.pixelSize: 15
                font.weight: Font.DemiBold
            }
            Text {
                visible: Theme.icons
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: 8
                text: Math.round(Number(tile.modelData.mode.split("@")[1]))
                color: Theme.fg
                font.family: Theme.font
                font.pixelSize: 15
            }
            Rectangle {
                readonly property var ws: Object.values(Compositor.workspaces).find(w => w.output === tile.modelData.name && w.visible)
                visible: Theme.icons && !!ws
                x: 6
                y: 6
                width: 20
                height: 20
                color: Theme.accent
                Text {
                    anchors.centerIn: parent
                    text: parent.ws ? parent.ws.num : ""
                    color: Theme.bg
                    font.family: Theme.font
                    font.pixelSize: 13
                    font.weight: Font.Bold
                }
            }
            Rectangle {
                visible: Theme.icons && tile.chosen
                anchors.bottom: parent.top
                anchors.bottomMargin: 6
                anchors.horizontalCenter: parent.horizontalCenter
                width: tag.implicitWidth + 16
                height: 24
                color: Qt.rgba(0.92, 0.93, 0.93, 0.95)
                z: 3
                Text {
                    id: tag
                    anchors.centerIn: parent
                    text: tile.modelData.name + " · " + org.brand(tile.modelData) + (tile.modelData.model ? " " + tile.modelData.model : "")
                    color: Theme.bg
                    font.family: Theme.font
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                }
            }
            // Replika: blueprint outlines, the chosen one solid with its lines cut out
            Canvas {
                visible: board.phosphor
                anchors.fill: parent
                readonly property bool solid: tile.chosen
                readonly property int turn: tile.modelData.transform
                onSolidChanged: requestPaint()
                onTurnChanged: requestPaint()
                onWidthChanged: requestPaint()
                onHeightChanged: requestPaint()
                onPaint: {
                    const g = getContext("2d");
                    g.reset();
                    const w = width, h = height, ink = String(board.ph), cut = String(board.phCut);
                    if (solid) {
                        g.fillStyle = ink;
                        g.fillRect(0, 0, w, h);
                    }
                    g.strokeStyle = solid ? cut : ink;
                    g.lineWidth = 2;
                    g.strokeRect(1, 1, w - 2, h - 2);
                    g.lineWidth = 1;
                    g.strokeRect(6.5, 6.5, w - 13, h - 13);
                    g.save();
                    g.beginPath();
                    const b = 9;
                    const band = turn === 0 ? [7, 7, w - 14, b] : turn === 2 ? [7, h - 7 - b, w - 14, b] : turn === 1 ? [7, 7, b, h - 14] : [w - 7 - b, 7, b, h - 14];
                    g.rect(band[0], band[1], band[2], band[3]);
                    g.clip();
                    g.beginPath();
                    for (let d = -h; d < w + h; d += 5) {
                        g.moveTo(d, 0);
                        g.lineTo(d + h, h);
                    }
                    g.stroke();
                    g.restore();
                }
            }
            Text {
                visible: board.phosphor
                anchors.centerIn: parent
                text: tile.modelData.name
                color: tile.chosen ? board.phCut : board.ph
                font.family: Theme.pixelFont
                font.pixelSize: Math.max(16, Math.min(30, tile.width / 6))
            }
            Item {
                visible: board.phosphor && tile.chosen
                x: Math.round(tile.width * 0.2)
                y: -30
                Rectangle {
                    x: 0
                    y: 18
                    width: 1
                    height: 12
                    color: board.ph
                }
                Rectangle {
                    x: 0
                    y: 18
                    width: leaderText.implicitWidth + 6
                    height: 1
                    color: board.ph
                }
                Text {
                    id: leaderText
                    x: 6
                    y: 0
                    text: tile.modelData.mode.split("@")[0].replace("x", " × ") + " · " + Math.round(Number(tile.modelData.mode.split("@")[1])) + " HZ"
                    color: board.ph
                    font.family: Theme.font
                    font.pixelSize: 15
                }
            }
            Brackets {
                anchors.fill: parent
                always: true
                visible: !Theme.icons && !board.holo && !board.phosphor
                on: tile.chosen
                out: 5
                arm: 10
                weight: 2
                ink: Theme.icons ? Theme.fg : Theme.select
            }
        }
    }
}
