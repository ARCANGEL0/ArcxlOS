import QtQuick
import QtQuick.Shapes

// Covert's window switcher view (a Deus Ex hacking screen). Draws only: state and keys are Switcher.qml's,
// passed in as `sw`. A row of nodes per monitor, the scratchpad as the virus; blue workspaces, red urgent,
// green scratchpad. All Shapes, no Canvas (Canvas held the open up ~400 ms).
Item {
    id: net
    required property var sw

    readonly property var groups: sw.groups
    readonly property var rows: sw.netRows
    readonly property int longest: rows.reduce((m, r) => Math.max(m, r.idx.length), 1)
    readonly property real stepX: Math.min(270, (width - 420) / Math.max(1, longest - 1))
    readonly property real stepY: 250
    readonly property real originY: height / 2 - (rows.length - 1) * stepY / 2 - 30
    // the virus: four SVG paths, seeded, so it's always the same
    readonly property var virus: {
        let seed = 9187;
        const rnd = () => {
            seed = (seed * 16807) % 2147483647;
            return seed / 2147483647;
        };
        const c = 24, r = 15, cell = 3.2;
        const out = ["", "", "", ""];
        const sq = (x, y, w) => "M" + x.toFixed(1) + " " + y.toFixed(1) + "h" + w + "v" + w + "h-" + w + "Z";
        for (let gy = c - r - 3; gy <= c + r + 3; gy += cell)
            for (let gx = c - r - 3; gx <= c + r + 3; gx += cell) {
                const dx = gx - c, dy = gy - c, d = Math.sqrt(dx * dx + dy * dy);
                if (d > r + (rnd() - 0.5) * 6)
                    continue;
                if (rnd() < 0.12)
                    continue;   // gaps between the cubes
                const lit = (-dx - dy) / (2 * r) + (rnd() - 0.5) * 0.5;
                out[lit > 0.2 ? 0 : lit > -0.25 ? 1 : 2] += sq(gx, gy, 2.4);
            }
        for (let i = 0; i < 14; i++) {
            const a = rnd() * Math.PI * 2, d = r + 3 + rnd() * 7;
            out[3] += sq(c + Math.cos(a) * d, c + Math.sin(a) * d, rnd() < 0.5 ? 1.2 : 1.8);
        }
        return out;
    }
    // index -> { x, y } of each node's centre
    readonly property var places: {
        const out = {};
        rows.forEach((r, ri) => {
            const x0 = width / 2 - (r.idx.length - 1) * stepX / 2;
            r.idx.forEach((gi, c) => out[gi] = { x: x0 + c * stepX, y: originY + ri * stepY });
        });
        return out;
    }
    readonly property bool alert: groups.some(g => urgent(g))

    readonly property color blue: "#4aa3ff"
    readonly property color red: "#ff4040"
    readonly property color green: "#4fd1a5"

    function urgent(g) {
        return !g?.scratch && Compositor.urgentNames.includes(g?.name);
    }
    function current(g) {
        return g?.wins.some(w => w.focused) ?? false;
    }
    function shown(g) {
        return Compositor.workspaces[g?.name]?.visible ?? false;
    }
    function tone(g) {
        return urgent(g) ? red : g?.scratch ? green : blue;
    }
    readonly property string floorPath: {
        const w = width, h = height, step = 64, span = Math.hypot(w, h * 2), k = Math.SQRT1_2;
        const at = (u, v) => ((u - v) * k + w / 2).toFixed(1) + " " + ((u + v) * k * 0.55 + h / 2).toFixed(1);
        let d = "";
        for (let s = -span; s <= span; s += step)
            d += "M" + at(s, -span) + "L" + at(s, span) + "M" + at(-span, s) + "L" + at(span, s);
        return d;
    }
    readonly property var linkList: rows.reduce((out, r) => out.concat(r.idx.slice(1).map((b, c) => [r.idx[c], b])), [])
    function pt(i) {
        return places[i] ?? { x: -999, y: -999 };
    }

    // ---------------------------------------------------------------- floor
    Shape {
        anchors.fill: parent
        clip: true
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: "transparent"
            fillGradient: RadialGradient {
                centerX: net.width / 2; centerY: net.height / 2; centerRadius: net.height * 0.8
                focalX: centerX; focalY: centerY
                GradientStop { position: 0; color: net.alert ? Qt.rgba(0.59, 0.08, 0.09, 0.32) : "transparent" }
                GradientStop { position: 1; color: "transparent" }
            }
            PathRectangle { width: net.width; height: net.height }
        }
        ShapePath {
            strokeColor: Qt.rgba(1, 1, 1, 0.045)
            strokeWidth: 1.5
            fillColor: "transparent"
            PathSvg { path: net.floorPath }
        }
        ShapePath {
            strokeColor: "transparent"
            fillGradient: RadialGradient {
                centerX: net.width / 2; centerY: net.height / 2; centerRadius: Math.hypot(net.width, net.height) * 0.6
                focalX: centerX; focalY: centerY
                GradientStop { position: 0.5; color: "transparent" }
                GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.75) }
            }
            PathRectangle { width: net.width; height: net.height }
        }
    }

    // ---------------------------------------------------------------- links
    Repeater {
        model: net.linkList
        Shape {
            id: lk
            required property var modelData
            readonly property var ga: net.groups[modelData[0]]
            readonly property var gb: net.groups[modelData[1]]
            readonly property var p: net.pt(modelData[0])
            readonly property var q: net.pt(modelData[1])
            readonly property real len: Math.hypot(q.x - p.x, q.y - p.y)
            readonly property color tint: net.urgent(ga) || net.urgent(gb) ? net.red : gb?.scratch ? net.green : net.blue
            readonly property bool hot: net.current(ga) || net.current(gb) || net.urgent(ga) || net.urgent(gb)
            x: p.x
            y: p.y
            width: len
            height: 1
            transformOrigin: Item.TopLeft
            rotation: Math.atan2(q.y - p.y, q.x - p.x) * 180 / Math.PI
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: Qt.alpha(lk.tint, lk.hot ? 0.7 : 0.35)
                strokeWidth: 1.5
                fillColor: "transparent"
                capStyle: ShapePath.FlatCap
                PathSvg {
                    path: {
                        let d = "";
                        for (let s = 30; s < lk.len - 30; s += 7)
                            d += "M" + s + " 0L" + Math.min(s + 3, lk.len - 30) + " 0";
                        return d;
                    }
                }
            }
            ShapePath {
                strokeColor: Qt.alpha(lk.tint, lk.hot ? 1 : 0.6)
                strokeWidth: 2.2
                fillColor: "transparent"
                joinStyle: ShapePath.MiterJoin
                PathSvg {
                    readonly property real m: lk.len / 2
                    path: "M" + (m - 8) + " -6L" + (m - 2) + " 0L" + (m - 8) + " 6M" + m + " -6L" + (m + 6) + " 0L" + m + " 6"
                }
            }
        }
    }

    // ---------------------------------------------------------------- row tabs
    Repeater {
        model: net.rows
        Rectangle {
            required property var modelData
            readonly property var p: net.pt(modelData.idx[0])
            x: p.x - 90 - width / 2
            y: p.y - 10
            width: rowTab.implicitWidth + 14
            height: 20
            color: "#000000"
            Text {
                id: rowTab
                anchors.centerIn: parent
                text: modelData.key === "SCRATCH" ? "SPECIAL" : modelData.key.toUpperCase()
                color: Theme.soft
                font.family: Theme.font
                font.pixelSize: 10
                font.weight: Font.DemiBold
                font.letterSpacing: 1.5
            }
        }
    }

    // ---------------------------------------------------------------- nodes
    Repeater {
        model: net.groups.length
        Item {
            id: node
            required property int index
            readonly property var g: net.groups[index]
            readonly property bool chosen: index === net.sw.wsIdx
            readonly property bool here: net.current(g)
            readonly property real heat: here || chosen ? 1 : net.shown(g) || net.urgent(g) ? 0.75 : 0.5
            readonly property color tone: net.tone(g)
            readonly property var p: net.pt(index)
            x: p.x - 60
            y: p.y - 30
            width: 120
            height: 150

            Shape {
                id: virusShape
                visible: !!node.g?.scratch
                x: 36
                y: 6
                width: 48
                height: 48
                preferredRendererType: Shape.CurveRenderer
                readonly property real a: 0.35 + node.heat * 0.65
                ShapePath {
                    strokeColor: "transparent"
                    fillGradient: RadialGradient {
                        centerX: 24; centerY: 24; centerRadius: 26
                        focalX: 24; focalY: 24
                        GradientStop { position: 0; color: Qt.alpha(node.tone, 0.2 + node.heat * 0.35) }
                        GradientStop { position: 1; color: "transparent" }
                    }
                    PathSvg { path: "M-2 24A26 26 0 1 0 50 24A26 26 0 1 0 -2 24" }
                }
                ShapePath {
                    strokeColor: "transparent"
                    fillColor: Qt.alpha(Qt.lighter(node.tone, node.heat > 0.9 ? 1.7 : 1.35), virusShape.a)
                    PathSvg { path: net.virus[0] }
                }
                ShapePath {
                    strokeColor: "transparent"
                    fillColor: Qt.alpha(node.tone, virusShape.a)
                    PathSvg { path: net.virus[1] }
                }
                ShapePath {
                    strokeColor: "transparent"
                    fillColor: Qt.alpha(Qt.darker(node.tone, 1.7), virusShape.a)
                    PathSvg { path: net.virus[2] }
                }
                ShapePath {
                    strokeColor: "transparent"
                    fillColor: Qt.alpha(node.tone, virusShape.a * 0.6)
                    PathSvg { path: net.virus[3] }
                }
            }

            Shape {
                id: cubeShape
                visible: !node.g?.scratch
                x: 36
                y: 6
                width: 48
                height: 48
                preferredRendererType: Shape.CurveRenderer
                readonly property real a: 0.35 + node.heat * 0.65
                ShapePath {
                    strokeColor: "transparent"
                    fillGradient: RadialGradient {
                        centerX: 24; centerY: 22; centerRadius: 24
                        focalX: 24; focalY: 22
                        GradientStop { position: 0; color: Qt.alpha(node.tone, 0.2 + node.heat * 0.35) }
                        GradientStop { position: 1; color: "transparent" }
                    }
                    PathSvg { path: "M0 22A24 24 0 1 0 48 22A24 24 0 1 0 0 22" }
                }
                ShapePath {
                    strokeColor: "transparent"
                    fillColor: Qt.alpha(Qt.lighter(node.tone, node.heat > 0.9 ? 1.6 : 1.3), cubeShape.a)
                    PathPolyline { path: [Qt.point(24, 11), Qt.point(37, 17.5), Qt.point(24, 24), Qt.point(11, 17.5), Qt.point(24, 11)] }
                }
                ShapePath {
                    strokeColor: "transparent"
                    fillColor: Qt.alpha(Qt.darker(node.tone, 1.15), cubeShape.a)
                    PathPolyline { path: [Qt.point(11, 17.5), Qt.point(24, 24), Qt.point(24, 37), Qt.point(11, 30.5), Qt.point(11, 17.5)] }
                }
                ShapePath {
                    strokeColor: "transparent"
                    fillColor: Qt.alpha(Qt.darker(node.tone, 1.65), cubeShape.a)
                    PathPolyline { path: [Qt.point(37, 17.5), Qt.point(24, 24), Qt.point(24, 37), Qt.point(37, 30.5), Qt.point(37, 17.5)] }
                }
            }

            Rectangle {
                id: wire
                x: 10
                y: 62
                width: 100
                height: 56
                color: Qt.alpha(Theme.chipDeep, 0.85)
                border.width: 1
                border.color: node.chosen ? Theme.fg : Qt.alpha(node.tone, 0.35 + node.heat * 0.3)
                readonly property var r: node.g?.rect ?? { x: 0, y: 0, width: 1, height: 1 }
                Text {
                    z: 1
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.margins: 3
                    text: node.g?.wins.length ?? 0
                    color: node.chosen ? Theme.fg : Theme.soft
                    font.family: Theme.font
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                    style: Text.Outline
                    styleColor: Theme.chipDeep
                }
                Repeater {
                    model: node.g?.wins ?? []
                    Rectangle {
                        required property var modelData
                        required property int index
                        readonly property bool picked: node.chosen && net.sw.level === 1 && index === net.sw.winIdx
                        readonly property real sx: (wire.width - 6) / Math.max(1, wire.r.width)
                        readonly property real sy: (wire.height - 6) / Math.max(1, wire.r.height)
                        x: node.g?.scratch ? 3 : 3 + Math.max(0, (modelData.rect.x - wire.r.x) * sx)
                        y: node.g?.scratch ? 3 + index * 9 : 3 + Math.max(0, (modelData.rect.y - wire.r.y) * sy)
                        width: node.g?.scratch ? wire.width - 6 : Math.max(2, Math.min(wire.width - 3 - x, modelData.rect.width * sx))
                        height: node.g?.scratch ? 6 : Math.max(2, Math.min(wire.height - 3 - y, modelData.rect.height * sy))
                        visible: !node.g?.scratch || index < 5
                        color: picked ? Theme.fg : modelData.focused ? Qt.alpha(node.tone, 0.45) : "transparent"
                        border.width: 1
                        border.color: picked ? Theme.fg : Qt.alpha(node.tone, 0.4 + node.heat * 0.4)
                    }
                }
            }

            Rectangle {
                anchors.horizontalCenter: wire.horizontalCenter
                y: wire.y + wire.height + 6
                width: Math.min(150, tab.implicitWidth + 14)
                height: 20
                color: node.chosen ? Theme.fg : "#000000"
                Text {
                    id: tab
                    anchors.centerIn: parent
                    width: Math.min(implicitWidth, 136)
                    elide: Text.ElideRight
                    text: (node.g?.scratch ? "SCRATCH" : String(node.g?.name ?? "").padStart(2, "0"))
                        + "  " + (node.g?.wins.length ? net.sw.appName(node.g.wins[0].app).toUpperCase() : "")
                    color: node.chosen ? Theme.selectFg : Theme.soft
                    font.family: Theme.font
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                    font.letterSpacing: 1
                }
            }

            HoverHandler {
                cursorShape: Qt.PointingHandCursor
                onHoveredChanged: if (hovered && net.sw.level === 0) {
                    net.sw.wsIdx = node.index;
                    net.sw.winIdx = Math.max(0, net.sw.wins.findIndex(w => w.focused));
                }
            }
            TapHandler {
                onTapped: {
                    net.sw.wsIdx = node.index;
                    net.sw.winIdx = Math.max(0, net.sw.wins.findIndex(w => w.focused));
                    net.sw.level = 1;
                }
            }
        }
    }

    // ---------------------------------------------------------------- reticle and info chip
    Item {
        id: reticle
        visible: net.groups.length > 0
        z: 2
        readonly property var p: net.pt(Math.max(0, Math.min(net.sw.wsIdx, net.groups.length - 1)))
        readonly property var g: net.groups[net.sw.wsIdx]
        x: p.x - 34
        y: p.y - 34
        width: 68
        height: 68
        Behavior on x {
            NumberAnimation { duration: 160; easing.type: Easing.OutQuint }
        }
        Behavior on y {
            NumberAnimation { duration: 160; easing.type: Easing.OutQuint }
        }
        Repeater {
            model: 4
            Item {
                required property int index
                readonly property bool r: index % 2 === 1
                readonly property bool b: index >= 2
                x: r ? reticle.width - 10 : 0
                y: b ? reticle.height - 10 : 0
                width: 10
                height: 10
                Rectangle { x: parent.r ? 8.5 : 0; width: 1.5; height: 10; color: Theme.fg }
                Rectangle { y: parent.b ? 8.5 : 0; width: 10; height: 1.5; color: Theme.fg }
            }
        }

        // above-right of the node (above-left near the right edge)
        Column {
            id: chip
            readonly property bool flip: reticle.p.x + 380 > net.width
            x: flip ? -width - 6 : reticle.width + 6
            y: -height - 6
            spacing: 2
            readonly property var badge: net.urgent(reticle.g) ? ["ALERT", net.red]
                : reticle.g?.scratch ? ["SPECIAL", net.green]
                : net.current(reticle.g) ? ["CURRENT", net.blue]
                : net.shown(reticle.g) ? ["ON " + (reticle.g?.output ?? "").toUpperCase(), net.blue]
                : ["IDLE", Theme.muted]
            Rectangle {
                width: 320
                height: 30
                color: Qt.alpha(Theme.chipDeep, 0.92)
                Text {
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: reticle.g?.scratch ? "SCRATCHPAD" : "WORKSPACE " + String(reticle.g?.name ?? "").padStart(2, "0")
                    color: Theme.fg
                    font.family: Theme.font
                    font.pixelSize: 15
                    font.weight: Font.Light
                    font.letterSpacing: 1
                }
                Text {
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: chip.badge[0]
                    color: chip.badge[1]
                    font.family: Theme.font
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                    font.letterSpacing: 1.5
                }
            }
            Repeater {
                model: [["WINDOWS", String(net.sw.wins.length), Theme.fg],
                        ["FOCUS", (() => {
                            const w = net.sw.wins.find(w => w.focused) ?? net.sw.wins[0];
                            return w ? net.sw.appName(w.app).toUpperCase() : "NONE";
                        })(), Theme.accent]]
                Rectangle {
                    required property var modelData
                    width: 320
                    height: 22
                    color: Qt.alpha(Theme.chipDeep, 0.92)
                    Text {
                        x: 12
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData[0]
                        color: Theme.soft
                        font.family: Theme.font
                        font.pixelSize: 11
                        font.letterSpacing: 1
                    }
                    Text {
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData[1]
                        color: modelData[2]
                        font.family: Theme.font
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        font.letterSpacing: 1
                    }
                }
            }
            Repeater {
                model: net.sw.wins.slice(0, 6)
                Rectangle {
                    required property var modelData
                    required property int index
                    readonly property bool picked: net.sw.level === 1 && index === net.sw.winIdx
                    width: 320
                    height: 24
                    color: picked ? winTab.highlight : Qt.alpha(Theme.chipDeep, 0.8)
                    border.width: picked ? 1 : 0
                    border.color: winTab.highlightEdge
                    MenuTab {
                        id: winTab
                        x: -17
                        height: parent.height
                        on: parent.picked
                    }
                    Text {
                        x: 12
                        width: parent.width - 24
                        anchors.verticalCenter: parent.verticalCenter
                        elide: Text.ElideRight
                        textFormat: Text.StyledText
                        text: "<font color='" + (parent.picked ? Theme.soft : Theme.muted) + "'>" + net.sw.appName(modelData.app).toUpperCase()
                            + "</font>&nbsp;&nbsp;" + modelData.title.replace(/&/g, "&amp;").replace(/</g, "&lt;")
                        color: Theme.fg
                        font.family: Theme.font
                        font.pixelSize: 11
                    }
                    HoverHandler {
                        cursorShape: Qt.PointingHandCursor
                        onHoveredChanged: if (hovered && net.sw.level === 1) net.sw.winIdx = index
                    }
                    TapHandler {
                        onTapped: {
                            net.sw.level = 1;
                            net.sw.winIdx = index;
                            net.sw.enter();
                        }
                    }
                }
            }
            Rectangle {
                visible: net.sw.wins.length > 6
                width: 320
                height: 20
                color: Qt.alpha(Theme.chipDeep, 0.8)
                Text {
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: "+ " + (net.sw.wins.length - 6) + " MORE"
                    color: Theme.muted
                    font.family: Theme.font
                    font.pixelSize: 10
                    font.letterSpacing: 1
                }
            }
        }
    }

    // ---------------------------------------------------------------- filter and keys
    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 40
        spacing: 10

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: net.sw.filtering || net.sw.filter !== "" || net.sw.pending !== ""
            width: statusText.implicitWidth + 24
            height: 28
            color: Qt.alpha(Theme.chipDeep, 0.92)
            Text {
                id: statusText
                anchors.centerIn: parent
                text: net.sw.filtering || net.sw.filter !== "" ? "> FILTER  " + net.sw.filter + (net.sw.filtering ? "█" : "")
                    : "> AWAITING KEY AFTER " + net.sw.pending.toUpperCase()
                color: Theme.fg
                font.family: Theme.font
                font.pixelSize: 13
                font.letterSpacing: 1
            }
        }

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 6
            Repeater {
                model: net.sw.level === 0
                    ? [["H J K L", "Move"], ["ENTER", "Jump"], ["TAB", "Windows"], ["/", "Filter"], ["ESC", "Disconnect"]]
                    : [["H J K L", "Move"], ["ENTER", "Focus"], ["X", "Close"], ["M", "Send / mark"], ["TAB", "Back"]]
                Rectangle {
                    required property var modelData
                    width: keyText.implicitWidth + 20
                    height: 30
                    color: Qt.alpha(Theme.chipDeep, 0.85)
                    border.width: 1
                    border.color: Qt.rgba(0.95, 0.95, 0.94, 0.35)
                    Text {
                        id: keyText
                        anchors.centerIn: parent
                        textFormat: Text.StyledText
                        text: "<font color='" + Theme.accent + "'>[" + modelData[0] + "]</font> " + modelData[1]
                        color: Theme.fg
                        font.family: Theme.font
                        font.pixelSize: 13
                    }
                }
            }
        }
    }
}
