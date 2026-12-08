import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// The desktop background, one per screen. Replika: the day's glaciated range as a point cloud (Survey.qml,
// pointcloud/) under its live weather, six crosses and the title block. bartmoss: an isometric city district
// (netmap/, tools/isomap.py) with traffic driven by network throughput. Covert: CovertBackdrop.qml. Each layer has an
// alternate (`backdrop alt`): its logo on the plain ground, Replika's Penrose, bartmoss's Ono-Sendai (logos/).
// A workspace with windows fades the sheet to bare charcoal; radio stations can add weather behind windows.
Scope {
    id: root
    required property var modelData

    // one district a day from netmap/index.json, on Survey's day
    property var isomap: null
    onIsomapChanged: city.requestPaint()
    property var netmaps: []
    readonly property string netmapId: netmaps.length ? netmaps[((Survey.day + Survey.shift) % netmaps.length + netmaps.length) % netmaps.length] : ""
    FileView {
        path: Quickshell.env("HOME") + "/.config/quickshell/netmap/index.json"
        onLoaded: {
            try {
                root.netmaps = JSON.parse(text());
            } catch (e) {
                root.netmaps = [];
            }
        }
    }
    // Super+Ctrl+H (`qs ipc call backdrop toggle`) hides the title block; saved in
    // ~/.local/state/quickshell/backdrop-bare, which every screen follows
    property bool bare: false
    FileView {
        path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/quickshell/backdrop-bare"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.bare = text().trim() === "1"
        onLoadFailed: root.bare = false
    }
    // Super+Ctrl+S (`qs ipc call backdrop alt`) puts the layer's logo on the plain ground: Replika's Penrose,
    // bartmoss's Ono-Sendai (tools/logos.py). Saved in ~/.local/state/quickshell/backdrop-alt, which every screen follows
    property bool alt: false
    FileView {
        path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/quickshell/backdrop-alt"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.alt = text().trim() === "1"
        onLoadFailed: root.alt = false
    }
    // the logo shown, "" when this layer shows its map or range (covert has no alternate)
    readonly property string emblem: !alt || Theme.mode === "covert" ? "" : Theme.ice ? "ono-sendai" : "penrose"

    // pointcloud/<id>.json: the whiteout thickens toward this horizon
    property var cloudInfo: null
    FileView {
        path: Survey.currentId ? Quickshell.env("HOME") + "/.config/quickshell/pointcloud/" + Survey.currentId + ".json" : ""
        printErrors: false
        onLoaded: {
            try {
                root.cloudInfo = JSON.parse(text());
            } catch (e) {
                root.cloudInfo = null;
            }
        }
        onLoadFailed: root.cloudInfo = null
    }
    FileView {
        path: root.netmapId ? Quickshell.env("HOME") + "/.config/quickshell/netmap/" + root.netmapId + "-iso.json" : ""
        onLoaded: {
            try {
                root.isomap = JSON.parse(text());
            } catch (e) {
                root.isomap = null;
            }
        }
    }

    PanelWindow {
        id: win
        screen: root.modelData
        readonly property var ws: Object.values(Compositor.workspaces).find(w => w.output === root.modelData.name && w.visible)
        readonly property bool occupied: !!ws && ws.windows > 0
        // LSTR on air (Replika): the sheet stays up behind windows so its snow shows
        readonly property bool lstr: Radio.on && Radio.stationId === "lstr" && Theme.mode === "replika"
        // decode width: this screen in its own pixels, capped at the render's 2560. The window's fractional scale,
        // not the screen's (Qt rounds that up)
        readonly property int decodeW: Math.min(2560, Math.ceil(Math.max(width, height * 16 / 9) * devicePixelRatio))
        // 1 sheet, 0 bare
        property real sheet: occupied && !lstr ? 0 : 1
        Behavior on sheet {
            NumberAnimation { duration: 260; easing.type: Easing.OutCubic }
        }
        // overlays fold away like a tube switching off (0 shown .. 1 off); a logo is the whole cover, so the data sheet goes
        property real fold: root.bare || root.emblem ? 1 : 0
        Behavior on fold {
            NumberAnimation { duration: 520; easing.type: Easing.InOutQuad }
        }
        readonly property real foldY: fold < 0.5 ? Math.max(0.015, 1 - fold * 2) : 0.015
        readonly property real foldX: fold < 0.5 ? 1 : Math.max(0, 1 - (fold - 0.5) * 2)
        readonly property real foldGlow: fold <= 0 || fold >= 1 ? 0 : Math.min(1, fold * 3) * Math.min(1, (1 - fold) * 3)
        anchors { left: true; right: true; top: true; bottom: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Background
        WlrLayershell.namespace: "qs-backdrop"
        mask: Region {}
        color: Theme.mode === "covert" ? "#05070a" : Theme.ice ? "#0a0f22" : "#151515"

        CovertBackdrop {
            anchors.fill: parent
            visible: Theme.mode === "covert"
            dim: win.occupied
        }

        // canvases don't paint while hidden: repaint on mode change
        Connections {
            target: Theme
            function onModeChanged() {
                surface.requestPaint();
                scan.requestPaint();
            }
        }

        // charcoal with grain, always under everything
        Canvas {
            id: surface
            visible: Theme.mode !== "covert"   // covert has its own desktop (CovertBackdrop.qml)
            anchors.fill: parent
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            Connections {
                target: Theme
                function onIceChanged() { surface.requestPaint(); }
            }
            onPaint: {
                const ctx = getContext("2d");
                const w = width, h = height;
                ctx.reset();
                ctx.fillStyle = Theme.ice ? "rgb(10,15,34)" : "rgb(21,21,21)";
                ctx.fillRect(0, 0, w, h);
                for (let i = 0; i < w * h / 40; i++) {
                    const l = Math.random() < 0.5;
                    ctx.fillStyle = l ? "rgba(255,255,255," + (Math.random() * 0.04) + ")" : "rgba(0,0,0," + (Math.random() * 0.15) + ")";
                    ctx.fillRect(Math.random() * w, Math.random() * h, 1 + (Math.random() < 0.2 ? 1 : 0), 1);
                }
            }
        }

        // bartmoss: mist and traffic under the drawing, so buildings hide them
        ShaderEffect {
            id: streetMist
            anchors.fill: parent
            visible: Theme.ice && root.isomap !== null && opacity > 0
            opacity: win.sheet * (root.emblem ? 0 : 1)
            property real time: 0
            readonly property vector2d size: Qt.vector2d(width, height)
            readonly property color color: Qt.rgba(0.44, 0.5, 0.68, 0.32)
            property color color2: "transparent"
            property real slant: 0
            property real scale: 0.6
            fragmentShader: Qt.resolvedUrl("shaders/fog.frag.qsb")
            FrameAnimation {
                running: streetMist.visible
                onTriggered: streetMist.time += frameTime * 0.5
            }
        }
        // the traffic's road map, painted once with the city: red = distance along the road (mod 256 px),
        // green = which road. Read by shaders/traffic.frag, never shown
        Canvas {
            id: roadMap
            anchors.fill: parent
            // [{ pts: [x, y, ...], cum: running length }]
            property var roads: []
            onRoadsChanged: requestPaint()
            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                ctx.lineWidth = 2.4;
                ctx.lineCap = "butt";
                roads.forEach((r, idx) => {
                    const g = (idx % 250) + 1;
                    for (let i = 1; i < r.cum.length; i++) {
                        const x0 = r.pts[(i - 1) * 2], y0 = r.pts[(i - 1) * 2 + 1], x1 = r.pts[i * 2], y1 = r.pts[i * 2 + 1];
                        const s0 = r.cum[i - 1], s1 = r.cum[i], L = s1 - s0;
                        if (L <= 0)
                            continue;
                        // split so no piece crosses a 256 px mark
                        let a = s0;
                        while (a < s1 - 0.01) {
                            const b = Math.min(s1, (Math.floor(a / 256) + 1) * 256);
                            const ta = (a - s0) / L, tb = (b - s0) / L;
                            const ax = x0 + (x1 - x0) * ta, ay = y0 + (y1 - y0) * ta, bx = x0 + (x1 - x0) * tb, by = y0 + (y1 - y0) * tb;
                            const ra = Math.floor(a % 256), rb = Math.min(255, Math.floor(b - Math.floor(a / 256) * 256));
                            const grad = ctx.createLinearGradient(ax, ay, bx, by);
                            grad.addColorStop(0, "rgb(" + ra + "," + g + ",0)");
                            grad.addColorStop(1, "rgb(" + rb + "," + g + ",0)");
                            ctx.strokeStyle = grad;
                            ctx.beginPath();
                            ctx.moveTo(ax, ay);
                            ctx.lineTo(bx, by);
                            ctx.stroke();
                            a = b;
                        }
                    }
                });
            }
        }
        ShaderEffectSource {
            id: roadTex
            sourceItem: roadMap
            hideSource: true
            visible: false
        }
        ShaderEffect {
            id: traffic
            anchors.fill: parent
            visible: Theme.ice && roadMap.roads.length > 0 && opacity > 0
            opacity: win.sheet * (root.emblem ? 0 : 1)
            property variant roads: roadTex
            property real time: 0
            property real speed: 0.5
            // lanes lit on a log scale of throughput: headlights from Sys.down, taillights from Sys.up
            property real down: 0.12 + 0.88 * Math.max(0, Math.min(1, Math.log10(Math.max(1, Sys.down) / 1e4) / 3))
            property real up: 0.12 + 0.88 * Math.max(0, Math.min(1, Math.log10(Math.max(1, Sys.up) / 5e3) / 2.3))
            Behavior on down {
                NumberAnimation { duration: 1500; easing.type: Easing.InOutQuad }
            }
            Behavior on up {
                NumberAnimation { duration: 1500; easing.type: Easing.InOutQuad }
            }
            readonly property color color: Qt.rgba(0.88, 0.93, 1.0, 0.9)
            readonly property color color2: Qt.rgba(1.0, 0.23, 0.29, 0.85)
            fragmentShader: Qt.resolvedUrl("shaders/traffic.frag.qsb")
            FrameAnimation {
                running: traffic.visible
                onTriggered: traffic.time += frameTime
            }
        }

        // Replika: the site's render (pointcloud/<id>.jpg), drawn through cloudFx
        Image {
            id: cloud
            anchors.fill: parent
            visible: ready && !Theme.ice && Theme.mode !== "covert"
            readonly property bool ready: status === Image.Ready
            source: Survey.currentId ? Qt.resolvedUrl("pointcloud/" + Survey.currentId + ".jpg") : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
            sourceSize.width: win.decodeW
            // a point of the picture (fractions) on screen, through the crop
            readonly property real k: implicitWidth > 0 && implicitHeight > 0 ? Math.max(width / implicitWidth, height / implicitHeight) : 1
            function at(fx: real, fy: real): point {
                return Qt.point(width / 2 + (fx - 0.5) * implicitWidth * k, height / 2 + (fy - 0.5) * implicitHeight * k);
            }
        }

        // the weather on the cloud (shaders/pointcloud.frag): fresh-snow brightness, overcast, whiteout, spindrift,
        // snowfall and rain through the render's camera
        ShaderEffect {
            id: cloudFx
            anchors.fill: parent
            opacity: win.sheet * (root.emblem ? 0 : 1)
            Behavior on opacity {
                NumberAnimation { duration: 400 }
            }
            visible: cloud.visible && opacity > 0
            readonly property bool live: visible && opacity > 0.5
            property variant source: ShaderEffectSource {
                sourceItem: cloud
                hideSource: true
            }
            readonly property vector2d size: Qt.vector2d(width, height)
            // seconds, wrapped hourly so the shader's floats stay precise
            property real t: 0
            // the render's snow (red) and far crests (green): tools/pointcloud.py's masks
            property variant masks: Image {
                id: maskImg
                visible: false
                source: Survey.currentId ? Qt.resolvedUrl("pointcloud/" + Survey.currentId + "-masks.png") : ""
                asynchronous: true
                cache: false
                sourceSize.width: win.decodeW
            }
            readonly property real maskOn: maskImg.status === Image.Ready ? 1 : 0
            // the nearest terrain's real height (tools/pointcloud.py), and the live snowline on the same 0..1 scale
            property variant elev: Image {
                id: elevImg
                visible: false
                source: Survey.currentId ? Qt.resolvedUrl("pointcloud/" + Survey.currentId + "-elev.png") : ""
                asynchronous: true
                cache: false
                sourceSize.width: win.decodeW
            }
            readonly property real elevOn: elevImg.status === Image.Ready && Survey.sheet ? 1 : 0
            readonly property real range: Survey.sheet ? Math.max(1, Survey.sheet.max - Survey.sheet.min) : 1
            // no snow on the sheet: above everything
            property real snowLine: Survey.snowLine === null || !Survey.sheet ? 2 : (Survey.snowLine - Survey.sheet.min) / range
            readonly property real snowBand: 200 / range
            Behavior on snowLine {
                NumberAnimation { duration: 60000; easing.type: Easing.InOutSine }
            }
            // eases over half a minute on change
            property real fresh: Survey.fresh
            property real wind: Survey.wind
            property real haze: Survey.haze
            property real snowAmt: Survey.snow
            property real rainAmt: Survey.rain
            property real cloud: Survey.cloud
            Behavior on rainAmt {
                NumberAnimation { duration: 30000; easing.type: Easing.InOutSine }
            }
            Behavior on cloud {
                NumberAnimation { duration: 30000; easing.type: Easing.InOutSine }
            }
            Behavior on snowAmt {
                NumberAnimation { duration: 30000; easing.type: Easing.InOutSine }
            }
            Behavior on fresh {
                NumberAnimation { duration: 30000; easing.type: Easing.InOutSine }
            }
            Behavior on wind {
                NumberAnimation { duration: 30000; easing.type: Easing.InOutSine }
            }
            Behavior on haze {
                NumberAnimation { duration: 30000; easing.type: Easing.InOutSine }
            }
            // 0 top .. 1 bottom
            readonly property real horizon: height > 0 ? cloud.at(0.5, root.cloudInfo?.horizon ?? 0.22).y / height : 0.22
            fragmentShader: Qt.resolvedUrl("shaders/pointcloud.frag.qsb")

            // 25 fps for snow or rain falling, 12 for spindrift, only while one is there
            readonly property bool falling: snowAmt > 0.01 || rainAmt > 0.01
            Timer {
                running: cloudFx.live && (cloudFx.falling || cloudFx.maskOn > 0 && Math.abs(cloudFx.wind) > 20)
                repeat: true
                interval: cloudFx.falling ? 40 : 83
                onTriggered: cloudFx.t = (Date.now() / 1000) % 3600
            }
        }

        // the six crosses: a 3 x 2 lattice between the bar and the title block
        Repeater {
            model: Theme.mode === "replika" ? 6 : 0
            delegate: Item {
                id: mark
                required property int index
                readonly property real arm: Math.max(8, Math.round(win.height * 0.009))
                readonly property real fieldTop: Theme.barHeight
                readonly property real fieldEnd: block.y
                x: Math.round(win.width / 2 + (index % 3 - 1) * win.width * 0.3) - arm
                y: Math.round((fieldTop + fieldEnd) / 2 + (Math.floor(index / 3) - 0.5) * (fieldEnd - fieldTop) * 0.6) - arm
                width: arm * 2 + 2
                height: arm * 2 + 2
                opacity: root.emblem ? 0 : 0.85
                Behavior on opacity {
                    NumberAnimation { duration: 400 }
                }
                Rectangle {
                    x: 0
                    y: mark.arm
                    width: parent.width
                    height: 2
                    color: "#bbb4a5"
                }
                Rectangle {
                    x: mark.arm
                    y: 0
                    width: 2
                    height: parent.height
                    color: "#bbb4a5"
                }
            }
        }

        // bartmoss's city, painted off the main thread when the map loads (start, midnight) whatever the mode, so
        // switching in only shows it. Also builds the traffic's roads
        Canvas {
            id: city
            anchors.fill: parent
            // kept on the scene so it's painted before it's needed
            opacity: Theme.ice ? win.sheet * (root.emblem ? 0 : 1) : 0
            Behavior on opacity {
                NumberAnimation { duration: 400 }
            }
            renderStrategy: Canvas.Threaded
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            onPaint: {
                const ctx = getContext("2d");
                const w = width, h = height;
                ctx.reset();
                roadMap.roads = [];
                const ln = "111,127,174";
                const iso = root.isomap;
                if (iso) {
                    // isometric: east down-right, south down-left; streets, then buildings back to front
                    const C = Math.cos(Math.PI / 6), S = 0.5;
                    let x0 = 1e9, x1 = -1e9, y0 = 1e9, y1 = -1e9;
                    for (const b of iso.buildings)
                        for (let i = 2; i < b.length; i += 2) {
                            const sx = (b[i] - b[i + 1]) * C, sy = (b[i] + b[i + 1]) * S;
                            x0 = Math.min(x0, sx); x1 = Math.max(x1, sx); y0 = Math.min(y0, sy); y1 = Math.max(y1, sy);
                        }
                    const k = Math.max(w / (x1 - x0), h / (y1 - y0)) * 1.8;
                    const ox = (w - (x1 + x0) * k) / 2, oy = (h - (y1 + y0) * k) / 2 + h * 0.06;
                    const P = (x, y, z) => [ox + (x - y) * C * k, oy + ((x + y) * S - z) * k];
                    const ink = a => "rgba(" + ln + "," + a + ")";
                    const navy = "rgb(10,15,34)";
                    ctx.fillStyle = "rgba(" + ln + ",0.05)";
                    ctx.fillRect(0, 0, w, h);
                    ctx.strokeStyle = ink(0.16);
                    ctx.lineWidth = 0.8;
                    ctx.beginPath();
                    for (const l of iso.streets) {
                        const [ax, ay] = P(l[0], l[1], 0);
                        ctx.moveTo(ax, ay);
                        for (let i = 2; i < l.length; i += 2) {
                            const [bx, by] = P(l[i], l[i + 1], 0);
                            ctx.lineTo(bx, by);
                        }
                    }
                    ctx.stroke();
                    // the file is already back to front (tools/isomap.py)
                    const order = iso.buildings.map(b => [0, b]);
                    ctx.lineJoin = "round";
                    // seeded per building: the same detail every time
                    const dice = (a, c) => {
                        let t = Math.imul(a ^ 0x9e3779b9, 0x85ebca6b) ^ Math.imul(c + 1, 0xc2b2ae35);
                        t ^= t >>> 15;
                        t = Math.imul(t, 0x2c1b3c6d);
                        t ^= t >>> 12;
                        return (t >>> 0) / 4294967296;
                    };
                    const box = (cx, cy, sx, sy, za, zb) => {
                        const c = [[cx + sx, cy - sy], [cx + sx, cy + sy], [cx - sx, cy + sy]];
                        ctx.fillStyle = navy;
                        ctx.strokeStyle = ink(0.42);
                        ctx.lineWidth = 0.7;
                        for (const [[ax, ay], [bx, by]] of [[c[0], c[1]], [c[1], c[2]]]) {
                            const q = [P(ax, ay, za), P(bx, by, za), P(bx, by, zb), P(ax, ay, zb)];
                            ctx.beginPath();
                            ctx.moveTo(q[0][0], q[0][1]);
                            for (let i = 1; i < 4; i++)
                                ctx.lineTo(q[i][0], q[i][1]);
                            ctx.closePath();
                            ctx.fill();
                            ctx.stroke();
                        }
                        const t = [P(cx - sx, cy - sy, zb), P(cx + sx, cy - sy, zb), P(cx + sx, cy + sy, zb), P(cx - sx, cy + sy, zb)];
                        ctx.beginPath();
                        ctx.moveTo(t[0][0], t[0][1]);
                        for (let i = 1; i < 4; i++)
                            ctx.lineTo(t[i][0], t[i][1]);
                        ctx.closePath();
                        ctx.fill();
                        ctx.strokeStyle = ink(0.6);
                        ctx.stroke();
                    };
                    const haze = 28;
                    let helipads = 0;
                    for (let bi = 0; bi < order.length; bi++) {
                        const b = order[bi][1];
                        // [height, base, x0, y0, ...]
                        const z = b[0], z0 = b[1], n = (b.length - 2) / 2;
                        const pt = i => [b[2 + (i % n) * 2], b[3 + (i % n) * 2]];
                        let ar = 0;
                        for (let i = 0; i < n; i++) {
                            const [ax, ay] = pt(i), [bx, by] = pt(i + 1);
                            ar += ax * by - bx * ay;
                        }
                        const sgn = ar > 0 ? 1 : -1;
                        // near walls only, back to front, so a concave building's far wall can't cover its near one
                        const walls = [];
                        for (let i = 0; i < n; i++) {
                            const [ax, ay] = pt(i), [bx, by] = pt(i + 1);
                            if ((by - ay) * sgn - (bx - ax) * sgn > 0)
                                walls.push([(ax + bx + ay + by) / 2, ax, ay, bx, by]);
                        }
                        walls.sort((p, q) => p[0] - q[0]);
                        for (let wi = 0; wi < walls.length; wi++) {
                            const [, ax, ay, bx, by] = walls[wi];
                            const a0 = P(ax, ay, z0), b0 = P(bx, by, z0), a1 = P(ax, ay, z), b1 = P(bx, by, z);
                            ctx.beginPath();
                            ctx.moveTo(a0[0], a0[1]); ctx.lineTo(b0[0], b0[1]); ctx.lineTo(b1[0], b1[1]); ctx.lineTo(a1[0], a1[1]);
                            ctx.closePath();
                            ctx.fillStyle = navy;
                            ctx.fill();
                            ctx.strokeStyle = ink(0.3);
                            ctx.lineWidth = 0.8;
                            ctx.stroke();
                            ctx.strokeStyle = ink(0.09);
                            ctx.beginPath();
                            for (let f = z0 + 6.2; f < z - 1; f += 6.2) {
                                const fa = P(ax, ay, f), fb = P(bx, by, f);
                                ctx.moveTo(fa[0], fa[1]);
                                ctx.lineTo(fb[0], fb[1]);
                            }
                            ctx.stroke();
                            // street-level mist thinning by ~28 m
                            const mx2 = (ax + bx) / 2, my2 = (ay + by) / 2;
                            if (z0 < haze) {
                                const g0 = P(mx2, my2, z0), g1 = P(mx2, my2, haze);
                                const g = ctx.createLinearGradient(g0[0], g0[1], g1[0], g1[1]);
                                g.addColorStop(0, "rgba(" + ln + "," + (0.3 * (1 - z0 / haze)) + ")");
                                g.addColorStop(1, "rgba(" + ln + ",0)");
                                ctx.beginPath();
                                ctx.moveTo(a0[0], a0[1]); ctx.lineTo(b0[0], b0[1]); ctx.lineTo(b1[0], b1[1]); ctx.lineTo(a1[0], a1[1]);
                                ctx.closePath();
                                ctx.fillStyle = g;
                                ctx.fill();
                            }
                        }
                        ctx.beginPath();
                        for (let i = 0; i < n; i++) {
                            const [x, y] = pt(i), r = P(x, y, z);
                            i ? ctx.lineTo(r[0], r[1]) : ctx.moveTo(r[0], r[1]);
                        }
                        ctx.closePath();
                        ctx.fillStyle = navy;
                        ctx.fill();
                        ctx.strokeStyle = ink(0.55);
                        ctx.lineWidth = 1;
                        ctx.stroke();
                        if (z < haze) {
                            ctx.fillStyle = "rgba(" + ln + "," + (0.3 * (1 - z / haze) * 0.8) + ")";
                            ctx.fill();
                        }
                        const area = Math.abs(ar) / 2;
                        let mx = 0, my = 0;
                        for (let i = 0; i < n; i++) {
                            const [x, y] = pt(i);
                            mx += x / n;
                            my += y / n;
                        }
                        if (z >= 20 && area > 120) {
                            const r = Math.sqrt(area) * 0.22;
                            if (z >= 90 && area > 900 && helipads < 3 && dice(bi, 300) < 0.5) {
                                helipads++;
                                ctx.strokeStyle = ink(0.6);
                                ctx.lineWidth = 0.8;
                                ctx.beginPath();
                                for (let a = 0; a <= 24; a++) {
                                    const e = P(mx + 7 * Math.cos(a / 24 * Math.PI * 2), my + 7 * Math.sin(a / 24 * Math.PI * 2), z);
                                    a ? ctx.lineTo(e[0], e[1]) : ctx.moveTo(e[0], e[1]);
                                }
                                for (const [x0, y0, x1, y1] of [[-2.5, -3, -2.5, 3], [2.5, -3, 2.5, 3], [-2.5, 0, 2.5, 0]]) {
                                    const e0 = P(mx + x0, my + y0, z), e1 = P(mx + x1, my + y1, z);
                                    ctx.moveTo(e0[0], e0[1]);
                                    ctx.lineTo(e1[0], e1[1]);
                                }
                                ctx.stroke();
                            } else {
                                const units = 1 + Math.floor(dice(bi, 200) * 3);
                                for (let u = 0; u < units; u++)
                                    box(mx + (dice(bi, 210 + u) - 0.5) * r * 2, my + (dice(bi, 220 + u) - 0.5) * r * 2, 1.3, 1.3, z, z + 1.6);
                                if (dice(bi, 230) < 0.6)
                                    box(mx + (dice(bi, 231) - 0.5) * r, my + (dice(bi, 232) - 0.5) * r, 1.6, 1.6, z, z + 3.2);
                                if (dice(bi, 240) < 0.35) {
                                    const hgt = 6 + 12 * dice(bi, 241), ax = mx + (dice(bi, 242) - 0.5) * r, ay = my + (dice(bi, 243) - 0.5) * r;
                                    const f0 = P(ax, ay, z), f1 = P(ax, ay, z + hgt);
                                    ctx.strokeStyle = ink(0.5);
                                    ctx.lineWidth = 0.8;
                                    ctx.beginPath();
                                    ctx.moveTo(f0[0], f0[1]);
                                    ctx.lineTo(f1[0], f1[1]);
                                    for (const fz of [0.55, 0.8]) {
                                        const c0 = P(ax - 1.4, ay + 1.4, z + hgt * fz), c1 = P(ax + 1.4, ay - 1.4, z + hgt * fz);
                                        ctx.moveTo(c0[0], c0[1]);
                                        ctx.lineTo(c1[0], c1[1]);
                                    }
                                    ctx.stroke();
                                }
                            }
                        }
                    }
                    const roads = [];
                    for (const l of iso.streets) {
                        const pts = [], cum = [0];
                        for (let i = 0; i < l.length; i += 2) {
                            const [x, y] = P(l[i], l[i + 1], 0);
                            if (pts.length)
                                cum.push(cum[cum.length - 1] + Math.hypot(x - pts[pts.length - 2], y - pts[pts.length - 1]));
                            pts.push(x, y);
                        }
                        const len = cum[cum.length - 1];
                        if (len > 20)
                            roads.push({ pts, cum, len });
                    }
                    roadMap.roads = roads;
                }
            }
        }

        // the alternate: a logo on the plain ground, drawn by a tube (shaders/crt.frag) that warms up when it appears
        // and collapses to a line when it goes
        Item {
            id: emblem
            // the logo is about 40% of the screen's height, as on the 4:3 monitor of the film still it comes from; the
            // pixel logo (Penrose) in whole blocks, so none is wider than its neighbours
            readonly property real fitH: Math.min(win.height * 0.42, win.width * 0.3 / Math.max(0.2, aspect))
            readonly property int blocks: name === "penrose" ? emblemImg.implicitHeight : 0
            readonly property real logoH: blocks ? blocks * Math.max(1, Math.round(fitH / blocks)) : fitH
            readonly property real aspect: emblemImg.implicitHeight > 0 ? emblemImg.implicitWidth / emblemImg.implicitHeight : 1
            readonly property real pad: 1.3
            // keeps the last logo while it collapses
            property string name: "penrose"
            // 0 off, 0.004 a line, 1 on
            property real pwr: 0
            visible: pwr > 0 && win.sheet > 0
            opacity: win.sheet
            width: Math.round(logoH * aspect * pad)
            height: Math.round(logoH * pad)
            x: Math.round((win.width - width) / 2)
            // on a multiple of three, so its scanlines sit with the backdrop's own
            y: Math.round((win.height - height) / 2 / 3) * 3
            transform: Scale {
                origin.x: emblem.width / 2
                origin.y: emblem.height / 2
                yScale: Math.max(0.004, emblem.pwr)
            }
            Connections {
                target: root
                function onEmblemChanged() {
                    if (root.emblem) {
                        emblem.name = root.emblem;
                        emblemOff.stop();
                        emblemOn.restart();
                    } else {
                        emblemOn.stop();
                        emblemOff.restart();
                    }
                }
            }
            SequentialAnimation {
                id: emblemOn
                // the map and the range fade first
                PauseAnimation { duration: 260 }
                NumberAnimation { target: emblem; property: "pwr"; to: 0.004; duration: 1 }
                PauseAnimation { duration: 90 }
                NumberAnimation { target: emblem; property: "pwr"; to: 1; duration: 340; easing.type: Easing.OutCubic }
            }
            SequentialAnimation {
                id: emblemOff
                NumberAnimation { target: emblem; property: "pwr"; to: 0.004; duration: 240; easing.type: Easing.InCubic }
                PauseAnimation { duration: 80 }
                NumberAnimation { target: emblem; property: "pwr"; to: 0; duration: 1 }
            }
            Image {
                id: emblemImg
                visible: false
                x: (emblem.width - width) / 2
                y: (emblem.height - height) / 2
                width: emblem.logoH * emblem.aspect
                height: emblem.logoH
                source: Qt.resolvedUrl("logos/" + emblem.name + ".png")
                fillMode: Image.PreserveAspectFit
                // the pixel logo as it is, scaled by whole blocks without smoothing
                smooth: emblem.name !== "penrose"
                mipmap: emblem.name !== "penrose"
                asynchronous: true
                sourceSize.height: emblem.name === "penrose" ? 0 : Math.min(2048, Math.ceil(win.height * 0.42 * win.devicePixelRatio))
            }
            ShaderEffect {
                id: crtFx
                anchors.fill: parent
                readonly property vector2d size: Qt.vector2d(width, height)
                readonly property real pad: emblem.pad
                property real t: 0
                readonly property real pwr: emblem.pwr
                readonly property real row0: emblem.y % 3
                property variant source: ShaderEffectSource {
                    sourceItem: emblemImg
                    hideSource: true
                    sourceRect: Qt.rect(0, 0, emblemImg.width, emblemImg.height)
                }
                fragmentShader: Qt.resolvedUrl("shaders/crt.frag.qsb")
                Timer {
                    running: emblem.visible
                    repeat: true
                    interval: 100
                    onTriggered: crtFx.t = (Date.now() / 1000) % 3600
                }
            }
        }

        Canvas {
            id: scan
            visible: Theme.mode !== "covert"   // covert has its own desktop (CovertBackdrop.qml)
            anchors.fill: parent
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                ctx.fillStyle = "rgba(0,0,0,0.3)";
                for (let y = 0; y < height; y += 3)
                    ctx.fillRect(0, y, width, 1);
            }
        }

        // station weather (signal-stations.json "weather": rain, fog, ...) behind windows, only while the workspace
        // has some, so it shows in the bar and gaps
        Item {
            id: weather
            visible: Theme.mode !== "covert"   // covert has its own desktop (CovertBackdrop.qml)
            anchors.fill: parent
            // extras kept here: a sync replaces a station's entry
            readonly property var extras: ({
                "vault-archives": ["dust"],
                "the-crypt": ["stone"]
            })
            readonly property var kinds: {
                const w = (Radio.stations.find(s => s.id === Radio.stationId) ?? {}).weather;
                return (Array.isArray(w) ? w : w ? [w] : []).concat(extras[Radio.stationId] ?? []);
            }
            // 0 light .. 1 downpour (kept here for the same reason)
            readonly property var downpour: ({ nightbus: 0.5 })
            readonly property real heavy: downpour[Radio.stationId] ?? 0

            component Weather: ShaderEffect {
                id: fx
                required property string name
                anchors.fill: parent
                property real level: weather.kinds.includes(name) ? 1 : 0
                Behavior on level {
                    NumberAnimation { duration: 1200; easing.type: Easing.InOutQuad }
                }
                opacity: level * (1 - win.sheet)
                visible: opacity > 0
                property real time: 0
                readonly property vector2d size: Qt.vector2d(width, height)
                property color color2: "transparent"
                property real slant: 0
                property real scale: 0.3
                property real heavy: 0
                // px of bar strip: half strength there (stone)
                property real band: 0
                // 0: a still picture, drawn once
                property real speed: 1
                FrameAnimation {
                    running: fx.visible && fx.speed > 0
                    onTriggered: fx.time += frameTime * fx.speed
                }
            }
            Weather {
                name: "rain"
                readonly property color color: Theme.ice ? Qt.rgba(0.62, 0.72, 0.95, 0.5) : Qt.rgba(0.78, 0.8, 0.82, 0.42)
                slant: 0.18
                heavy: weather.heavy
                fragmentShader: Qt.resolvedUrl("shaders/rain.frag.qsb")
            }
            Weather {
                name: "dust"
                readonly property color color: Theme.ice ? Qt.rgba(0.6, 0.58, 0.5, 0.35) : Qt.rgba(0.78, 0.58, 0.32, 0.35)
                scale: 0.6
                speed: 0.6
                fragmentShader: Qt.resolvedUrl("shaders/fog.frag.qsb")
            }
            Weather {
                name: "stone"
                band: Theme.barHeight
                readonly property color color: Theme.ice ? Qt.rgba(0.62, 0.72, 0.95, 0.5) : Qt.rgba(0.82, 0.8, 0.76, 0.5)
                speed: 0
                fragmentShader: Qt.resolvedUrl("shaders/stone.frag.qsb")
            }
            Weather {
                name: "fog"
                readonly property color color: Theme.ice ? Qt.rgba(0.55, 0.62, 0.8, 0.45) : Qt.rgba(0.7, 0.7, 0.68, 0.4)
                scale: 0.6
                fragmentShader: Qt.resolvedUrl("shaders/fog.frag.qsb")
            }
        }

        // the title block: a CAD strip of cells along the bottom: system, sheet, site and weather, machine (Sys),
        // the maker's mark
        Item {
            id: block
            // the logo cell's version and name, from /etc/os-release (desktop.nix sets them)
            FileView {
                id: osRelease
                path: "/etc/os-release"
                blockLoading: true
                printErrors: false
            }
            function osField(key) {
                const m = osRelease.text().match(new RegExp("^" + key + "=\"?([^\"\\n]*)", "m"));
                return m ? m[1] : "";
            }
            // a string, so the strip only rebuilds when the shown minute changes
            readonly property string upText: Sys.uptime ? span(Sys.uptime) : "--"
            function span(sec) {
                const m = Math.floor(sec / 60), hr = Math.floor(m / 60), d = Math.floor(hr / 24);
                return d ? d + "D " + hr % 24 + "H" : hr ? hr + "H " + m % 60 + "M" : m + "M";
            }
            readonly property var ws: win.ws
            opacity: win.fold >= 1 ? 0 : win.sheet
            visible: opacity > 0 && Theme.mode !== "covert"
            transform: Scale {
                origin.x: block.width / 2
                origin.y: block.height / 2
                xScale: win.foldX
                yScale: win.foldY
            }
            Rectangle {
                anchors.fill: parent
                z: 10
                visible: win.foldGlow > 0
                color: block.heading
                opacity: win.foldGlow * 0.85
            }
            // [label, value]; " ▪ " in a value draws a small square dot
            readonly property var siteCells: {
                const iso = root.isomap;
                if (Theme.ice && iso)
                    return [["GRID", iso.place ?? ""], ["SECTOR", iso.name ?? ""]];
                if (Theme.ice) {
                    const tunnel = Vpn.activeTunnel ? "VPN " + Vpn.activeTunnel.name : Ovpn.active ? "OVPN " + Ovpn.active.name : Tailscale.exitNode ? "EXIT " + Tailscale.exitNode.name : "--";
                    return [["MODE", "BLACK ICE"], ["UPLINK", tunnel.toUpperCase()], ["STATE", ServerMode.on ? "OVERCLOCK" : "GHOSTED"]];
                }
                const sh = Survey.sheet;
                return [["STANDORT", sh ? sh.name : "--"], ["WETTER", Survey.weather], ["TEMPERATUR", Survey.temperature],
                    ["WIND", Survey.windSpeed], ["NEUSCHNEE", Survey.freshSnow]];
            }
            readonly property var sysCells: {
                // Replika's sheet gives the NixOS generation its own cell; bartmoss keeps it on the build's
                const own = !Theme.ice && !!Sys.gen;
                return [
                    ["HOST", (Sys.host || "--").toUpperCase()],
                    ["BUILD", (Sys.build || "--").split(".").slice(0, 3).join(".") + (Sys.gen && !own ? " ▪ GEN " + Sys.gen : "")]
                ].concat(own ? [["GEN", String(Sys.gen)]] : [], [
                    ["KERNEL", Sys.kernel || "--"],
                    [Theme.say("LAUFZEIT", "UPTIME", "UPTIME"), upText]
                ]);
            }
            readonly property var cells: [["SYSTEM", Theme.ice ? "BARTMOSS" : "REPLIKA"],
                [Theme.say("BLATT", "SHEET", "NODE"), block.ws ? String(block.ws.num).padStart(2, "0") : "--"]].concat(siteCells, sysCells)
            readonly property int logoW: 190
            // cells sized to their text (monospace, measured once), spare room shared out, scaled down on narrow screens
            TextMetrics {
                id: valueM
                font.family: Theme.font
                font.pixelSize: 16
                font.letterSpacing: 1
                text: "0000000000"
            }
            TextMetrics {
                id: labelM
                font.family: Theme.font
                font.pixelSize: 11
                font.letterSpacing: 1
                text: "0000000000"
            }
            function natural(c) {
                const parts = String(c[1]).split(" ▪ ");
                const value = parts.reduce((t, p) => t + p.length, 0) * valueM.advanceWidth / 10 + (parts.length - 1) * 20;
                // the SYSTEM cell leads with its layer's mark
                return Math.ceil(Math.max(value + (c[0] === "SYSTEM" ? 19 : 0), c[0].length * labelM.advanceWidth / 10)) + 22;
            }
            readonly property var naturals: cells.map(c => natural(c))
            readonly property real naturalSum: naturals.reduce((t, w) => t + w, 0)
            readonly property real room: width - logoW
            readonly property real share: Math.max(0, (room - naturalSum) / Math.max(1, cells.length))
            readonly property real fit: Math.min(1, room / Math.max(1, naturalSum))
            readonly property color heading: Theme.ice ? "#6b7420" : "#8a1c0c"
            readonly property color rule: Theme.ice ? "#1c2a5c" : "#3a3a38"
            readonly property color label: Theme.ice ? "#2c3d82" : "#4a4a48"
            readonly property color value: Theme.ice ? "#6f7fae" : "#7e7f7c"

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: 36
            anchors.rightMargin: 36
            anchors.bottomMargin: 28
            height: 50

            ChamferFrame {
                anchors.fill: parent
                cut: 14
                fill: win.color
                stroke: block.rule
                strokeWidth: 1
                opacity: 0.9
            }
            Row {
                height: parent.height
                Repeater {
                    model: block.cells
                    Item {
                        id: cell
                        required property var modelData
                        required property int index
                        width: Math.floor(block.naturals[index] * block.fit + block.share)
                        height: parent.height
                        clip: true
                        Rectangle {
                            visible: cell.index > 0
                            width: 1
                            height: parent.height
                            color: block.rule
                        }
                        Text {
                            x: 10
                            y: 5
                            text: cell.modelData[0]
                            color: block.label
                            font.family: Theme.font
                            font.pixelSize: 11
                            font.letterSpacing: 1
                            renderType: Text.NativeRendering
                        }
                        Row {
                            x: 10
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 6
                            spacing: 8
                            Repeater {
                                model: String(cell.modelData[1]).split(" ▪ ")
                                Row {
                                    required property string modelData
                                    required property int index
                                    spacing: 8
                                    PixelIcon {
                                        visible: cell.index === 0
                                        anchors.verticalCenter: parent.verticalCenter
                                        px: 1
                                        art: Jack.marks[Theme.ice ? 1 : 0]
                                        color: Theme.ice ? Theme.cyan : Jack.red
                                    }
                                    Rectangle {
                                        visible: index > 0
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 4
                                        height: 4
                                        color: block.value
                                    }
                                    Text {
                                        text: modelData
                                        color: cell.index === 0 ? block.heading : block.value
                                        font.family: Theme.font
                                        font.pixelSize: 16
                                        font.letterSpacing: 1
                                        renderType: Text.NativeRendering
                                    }
                                }
                            }
                        }
                    }
                }
            }
            // the logo cell: KasasagiMark, version over name from /etc/os-release (desktop.nix sets them)
            Item {
                anchors.right: parent.right
                width: block.logoW
                height: parent.height
                Rectangle {
                    width: 1
                    height: parent.height
                    color: block.rule
                }
                Row {
                    anchors.centerIn: parent
                    spacing: 12
                    KasasagiMark {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 30
                        height: 34
                        color: block.heading
                    }
                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 1
                        Text {
                            text: block.osField("VERSION_ID")
                            color: block.heading
                            font.family: Theme.font
                            font.pixelSize: 14
                            font.letterSpacing: 2
                            renderType: Text.NativeRendering
                        }
                        Text {
                            text: block.osField("NAME").toUpperCase()
                            color: block.value
                            font.family: Theme.font
                            font.pixelSize: 14
                            font.letterSpacing: 1
                            renderType: Text.NativeRendering
                        }
                    }
                }
            }
        }
    }
}
