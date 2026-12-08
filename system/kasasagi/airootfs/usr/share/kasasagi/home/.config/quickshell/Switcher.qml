import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Hyprland

// Window switcher (Super+Tab; `qs ipc call switcher toggle|last|reveal|dismiss`, three-finger swipes).
// Replika / bartmoss: a site plan, a floor per monitor, a room per workspace, the windows drawn where they
// sit, the chosen workspace's windows listed below. Covert: CovertNet.qml over the same state and keys.
// Keys: H J K L move, Enter jumps, Tab into a workspace's windows and back, gg / G, 1-9, / filters, X closes,
// M 1-9 sends, M a-z marks, ' a-z jumps to a mark. Double-tap Super+Tab: previous window.
// Mouse: pushing the pointer into a screen's top-left corner opens it (not over a fullscreen window).
Scope {
    id: root
    property bool open: false
    // [{ name, num, output, rect, scratch, wins: [{ id, rect, title, app, focused, floating, marks }] }]
    property var all: []
    property string filter: ""
    property bool filtering: false
    // filtered: workspaces keep matching windows, empty ones drop
    readonly property var groups: {
        const q = filter.trim().toLowerCase();
        if (!q)
            return all;
        return all.map(g => Object.assign({}, g, { wins: g.wins.filter(w => (w.title + " " + w.app).toLowerCase().includes(q)) })).filter(g => g.wins.length > 0);
    }
    property int level: 0
    property int wsIdx: 0
    property int winIdx: 0
    // "g" (gg), "m" (send / mark), "'" (go to mark)
    property string pending: ""
    readonly property bool status: filtering || filter !== "" || pending !== ""
    property bool keep: false
    property bool quick: false
    property double openedAt: 0
    property var curId: -1
    property var prevId: -1
    readonly property var wins: groups[wsIdx]?.wins ?? []
    readonly property var current: level === 1 ? (wins[winIdx] ?? null) : null
    readonly property int mapCols: 4
    // covert: a row per monitor, scratchpad last
    readonly property var netRows: {
        const out = [];
        groups.forEach((g, i) => {
            const key = g.scratch ? "SCRATCH" : g.output;
            let r = out.find(o => o.key === key);
            if (!r) {
                r = { key: key, x: g.scratch ? 1e9 : g.rect.x, idx: [] };
                out.push(r);
            }
            r.idx.push(i);
        });
        return out.sort((a, b) => a.x - b.x);
    }
    // the plan's floors: a row per monitor top to bottom, five rooms to a line, scratchpads last
    readonly property var mapRows: {
        const decks = [];
        groups.forEach((g, i) => {
            const key = g.scratch ? "ANNEX" : g.output;
            let d = decks.find(o => o.key === key);
            if (!d) {
                d = { key: key, scratch: !!g.scratch, x: g.rect.x, y: g.rect.y, idx: [] };
                decks.push(d);
            }
            d.idx.push(i);
        });
        decks.sort((a, b) => (a.scratch - b.scratch) || (a.y - b.y) || (a.x - b.x));
        const out = [];
        decks.forEach(d => {
            for (let c = 0; c < d.idx.length; c += 5)
                out.push({ key: d.key, scratch: d.scratch, first: c === 0, idx: d.idx.slice(c, c + 5) });
        });
        return out;
    }
    property int here: -1
    property var onScreen: []
    readonly property int rows: Math.min(10, Math.max(all.length, all.reduce((n, g) => Math.max(n, g.wins.length), 1)))

    IpcHandler {
        target: "switcher"
        function toggle(): void {
            // a second tap right after the first flips to the previous window
            if (query.running) {
                root.quick = true;
            } else if (root.open) {
                root.open = false;
                if (Date.now() - root.openedAt < 450)
                    root.focusLast();
            } else {
                root.show();
            }
        }
        function last(): void {
            root.focusLast();
        }
        // swipe up / down: only opens / only closes
        function reveal(): void {
            if (!root.open)
                root.show();
        }
        function dismiss(): void {
            root.open = false;
        }
    }

    // hot corner: a 1 px trigger in each screen's top-left, only where it is a true corner of the layout
    // (no other screen beside or above it, so the pointer stops there instead of passing through)
    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: corner
            required property var modelData
            readonly property bool outer: !Quickshell.screens.some(s => s !== modelData
                && [[-1, 0], [0, -1], [-1, -1]].some(([dx, dy]) => {
                    const px = modelData.x + dx, py = modelData.y + dy;
                    return px >= s.x && px < s.x + s.width && py >= s.y && py < s.y + s.height;
                }))

            screen: modelData
            visible: outer
            anchors {
                top: true
                left: true
            }
            implicitWidth: 1
            implicitHeight: 1
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            WlrLayershell.namespace: "qs-hotcorner"

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                onEntered: {
                    if (!root.open && !Hyprland.monitorFor(corner.modelData)?.activeWorkspace?.hasFullscreen)
                        root.show();
                }
            }
        }
    }

    function focusLast(): void {
        if (prevId && prevId !== -1)
            focusWin(prevId);
    }

    function focusWin(id): void {
        hypr("focus({ window = \"address:" + id + "\" })");
    }

    // hypr("focus({ ... })") runs hyprctl dispatch hl.dsp.focus({ ... })
    function hypr(dsp: string): void {
        Quickshell.execDetached(["hyprctl", "dispatch", "hl.dsp." + dsp]);
    }

    // the last two focused windows, from Hyprland's events
    Connections {
        target: Hyprland
        function onRawEvent(ev): void {
            const id = "0x" + ev.data;
            if (ev.name === "activewindowv2" && ev.data && id !== root.curId) {
                root.prevId = root.curId;
                root.curId = id;
            } else if (ev.name === "closewindow" && id === root.prevId) {
                root.prevId = -1;
            }
        }
    }

    function refresh(): void {
        keep = true;
        if (!query.running)
            query.running = true;
    }

    Timer {
        id: refreshTimer
        interval: 220
        onTriggered: root.refresh()
    }

    onGroupsChanged: {
        if (!groups.length)
            return;
        wsIdx = Math.min(wsIdx, groups.length - 1);
        winIdx = Math.min(winIdx, Math.max(0, wins.length - 1));
    }

    // display name from the desktop entry (classes can be reverse-DNS ids), else the class
    function appName(cls: string): string {
        return DesktopEntries.heuristicLookup(cls)?.name ?? cls;
    }

    function label(g): string {
        if (g?.scratch)
            return Theme.icons || !g.special ? "SCRATCH" : g.special.replace(/^special:/, "").toUpperCase();
        return "WS " + (g?.name ?? "");
    }

    // a window onto another workspace (the plan's drag and drop); g is a group from `groups`
    function moveTo(id: string, g): void {
        const ws = g.scratch ? "\"" + g.special + "\"" : g.num;
        hypr("window.move({ workspace = " + ws + ", follow = false, window = \"address:" + id + "\" })");
        Sound.play("click");
        refreshTimer.restart();
    }

    function chord(p: string, t: string): void {
        const w = wins[winIdx];
        if (p === "g" && t === "g") {
            edge(false);
        } else if (p === "m" && w && /^[0-9]$/.test(t)) {
            hypr("window.move({ workspace = " + (t === "0" ? 10 : t) + ", follow = false, window = \"address:" + w.id + "\" })");
            Sound.play("click");
            refreshTimer.restart();
        } else if (p === "m" && w && /^[a-z]$/.test(t)) {
            hypr("window.tag({ tag = \"+m_" + t + "\", window = \"address:" + w.id + "\" })");
            Sound.play("click");
            refreshTimer.restart();
        } else if (p === "'" && /^[a-z]$/.test(t)) {
            open = false;
            Sound.play("click");
            hypr("focus({ window = \"tag:m_" + t + "\" })");
        }
    }

    function digit(t: string): void {
        if (level === 0) {
            const i = groups.findIndex(g => g.name === t);
            if (i >= 0) {
                wsIdx = i;
                winIdx = Math.max(0, wins.findIndex(w => w.focused));
                Sound.play("tick");
            }
        } else if (wins[Number(t) - 1]) {
            winIdx = Number(t) - 1;
            Sound.play("tick");
        }
    }

    // empty workspaces as vacant rooms: 1-10 where their rules put them
    function vacant(g, o): void {
        const have = new Set(g.filter(x => !x.scratch).map(x => x.num)), where = {};
        o.r.forEach(r => {
            if (r.n >= 1 && r.n <= 10)
                where[r.n] = r.mon;
        });
        o.w.forEach(w => where[w.n] = w.mon);
        for (const n in where) {
            if (have.has(Number(n)))
                continue;
            const mm = o.m.find(m => m.name === where[n] || "desc:" + m.desc === where[n]);
            if (mm)
                g.push({ name: String(n), special: "", num: Number(n), scratch: false, empty: true, output: mm.name, rect: mm.rect, wins: [] });
        }
        g.sort((a, b) => a.num - b.num);
    }

    function closeWindow(): void {
        const w = wins[winIdx];
        if (level === 1 && w) {
            hypr("window.close({ window = \"address:" + w.id + "\" })");
            Sound.play("click");
            refreshTimer.restart();
        }
    }

    function show(): void {
        if (!query.running)
            query.running = true;
    }

    onOpenChanged: if (!open) {
        pending = "";
        filter = "";
        filtering = false;
    }

    Timer {
        id: pendingTimer
        interval: 1500
        onTriggered: root.pending = ""
    }

    function vertical(d: int): void {
        if (!groups.length)
            return;
        if (level === 0) {
            wsIdx = (wsIdx + d + groups.length) % groups.length;
            winIdx = Math.max(0, wins.findIndex(w => w.focused));
        } else {
            winIdx = (winIdx + d + wins.length) % wins.length;
        }
        Sound.play("tick");
    }

    function edge(last: bool): void {
        if (!groups.length)
            return;
        if (level === 0) {
            wsIdx = last ? groups.length - 1 : 0;
            winIdx = Math.max(0, wins.findIndex(w => w.focused));
        } else {
            winIdx = last ? wins.length - 1 : 0;
        }
        Sound.play("tick");
    }

    function enter(): void {
        if (level === 1) {
            jump();
            return;
        }
        const g = groups[wsIdx];
        if (!g)
            return;
        root.open = false;
        Sound.play("click");
        if (g.scratch) {
            // the scratchpad has no workspace: bring up its last used window
            const w = g.wins.slice().sort((a, b) => a.hist - b.hist)[0];
            if (w)
                focusWin(w.id);
        } else {
            hypr("focus({ workspace = \"" + g.name + "\" })");
        }
    }

    function drill(): void {
        if (level === 1) {
            back();
        } else if (wins.length) {
            level = 1;
            Sound.play("click");
        }
    }

    // level 0 between rooms, level 1 to the nearest window that way (scratchpad by list order: no geometry)
    function move(dx: int, dy: int): void {
        if (!groups.length)
            return;
        if (level === 0) {
            const rs = Theme.icons ? netRows : mapRows;
            const r = rs.findIndex(o => o.idx.includes(wsIdx));
            if (r < 0)
                return;
            const c = rs[r].idx.indexOf(wsIdx);
            const row = rs[r + dy];
            const to = dy ? row?.idx[Math.min(c, (row?.idx.length ?? 1) - 1)] : rs[r].idx[c + dx];
            if (to === undefined)
                return;
            wsIdx = to;
            winIdx = Math.max(0, wins.findIndex(w => w.focused));
            Sound.play("tick");
            return;
        }
        const cur = wins[winIdx];
        if (!cur || wins.length < 2)
            return;
        if (groups[wsIdx]?.scratch) {
            winIdx = (winIdx + dx + dy + wins.length) % wins.length;
            Sound.play("tick");
            return;
        }
        const cx = w => w.rect.x + w.rect.width / 2, cy = w => w.rect.y + w.rect.height / 2;
        let best = -1, bestScore = Infinity;
        wins.forEach((w, i) => {
            if (i === winIdx)
                return;
            const ddx = cx(w) - cx(cur), ddy = cy(w) - cy(cur);
            // must lie that way; nearest along it, then best aligned
            const along = dx ? ddx * dx : ddy * dy;
            const across = Math.abs(dx ? ddy : ddx);
            if (along <= 0)
                return;
            const score = along + across * 2;
            if (score < bestScore) {
                bestScore = score;
                best = i;
            }
        });
        if (best >= 0) {
            winIdx = best;
            Sound.play("tick");
        }
    }

    function back(): void {
        if (level === 1) {
            level = 0;
            Sound.play("tick");
        }
    }

    function jump(): void {
        const w = wins[winIdx];
        if (!w)
            return;
        root.open = false;
        Sound.play("click");
        focusWin(w.id);
    }

    Process {
        id: query
        command: ["sh", "-c", "{ hyprctl -j clients; hyprctl -j workspaces; hyprctl -j monitors; hyprctl -j workspacerules; } | jq -cs '.[0] as $c | .[1] as $w | .[2] as $m | .[3] as $r | def box($mm): {x: $mm.x, y: $mm.y, width: (($mm.width / $mm.scale) | floor), height: (($mm.height / $mm.scale) | floor)}; {g: ([$c[] | select(.mapped)] | group_by(.workspace.name) | map(.[0].workspace as $ws | ($ws.name | startswith(\"special:\")) as $s | (if $s then $m[0] else ($m | map(select(.name == ($w | map(select(.id == $ws.id))[0].monitor)))[0]) end) as $mm | {name: (if $s then \"SCRATCH\" else $ws.name end), special: (if $s then $ws.name else \"\" end), num: (if $s then 999 else $ws.id end), scratch: $s, output: (if $s then \"\" else $mm.name end), rect: box($mm), wins: map({id: .address, rect: {x: .at[0], y: .at[1], width: .size[0], height: .size[1]}, marks: [(.tags // [])[] | select(startswith(\"m_\")) | ltrimstr(\"m_\")], title: .title, app: .class, focused: (.focusHistoryID == 0), hist: .focusHistoryID, floating: .floating})}) | sort_by(.num)), m: [$m[] | {name: .name, desc: .description, rect: box(.)}], r: [$r[] | select((.workspaceString // \"\") | test(\"^[0-9]+$\")) | {n: (.workspaceString | tonumber), mon: .monitor}], w: [$w[] | select(.id > 0) | {n: .id, mon: .monitor}], f: (($m | map(select(.focused))[0].activeWorkspace.id) // -1), v: [$m[] | .activeWorkspace.id]}'"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const o = JSON.parse(text), g = o.g;
                    root.here = o.f;
                    root.onScreen = o.v;
                    if (!Theme.icons)
                        root.vacant(g, o);
                    const any = g.some(x => x.wins.length);
                    if (root.quick) {
                        root.quick = false;
                        root.focusLast();
                        return;
                    }
                    if (root.keep) {
                        // refresh in place, keeping the selection
                        root.keep = false;
                        const id = root.wins[root.winIdx]?.id;
                        root.all = g;
                        const gi = root.groups.findIndex(x => x.wins.some(w => w.id === id));
                        if (gi >= 0) {
                            root.wsIdx = gi;
                            root.winIdx = root.groups[gi].wins.findIndex(w => w.id === id);
                        }
                        if (!any)
                            root.open = false;
                        return;
                    }
                    if (!g.length)
                        return;
                    root.all = g;
                    root.level = 0;
                    const at = Theme.icons ? -1 : g.findIndex(x => !x.scratch && x.num === o.f);
                    root.wsIdx = at >= 0 ? at : Math.max(0, g.findIndex(x => x.wins.some(w => w.focused)));
                    root.winIdx = Math.max(0, g[root.wsIdx].wins.findIndex(w => w.focused));
                    root.openedAt = Date.now();
                    root.open = true;
                    Sound.play("click");
                } catch (e) {}
            }
        }
    }

    Overlay {
        screen: Theme.focusedScreen
        visible: root.open
        layerName: "qs-switcher"
        color: Theme.icons ? Qt.rgba(0.02, 0.025, 0.03, 0.9) : Qt.rgba(0, 0, 0, 0.72)

        MouseArea {
            anchors.fill: parent
            onClicked: root.open = false
        }

        FocusScope {
            anchors.fill: parent
            focus: true
            onVisibleChanged: if (visible) forceActiveFocus()

            Keys.onPressed: event => {
                const k = event.key;
                const t = event.text;
                const mod = event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier);
                event.accepted = true;

                if (root.filtering) {
                    if (k === Qt.Key_Escape) {
                        root.filter = "";
                        root.filtering = false;
                    } else if (k === Qt.Key_Return || k === Qt.Key_Enter) {
                        root.filtering = false;
                        if (root.groups.length)
                            root.level = 1;
                    } else if (k === Qt.Key_Backspace) {
                        if (root.filter.length)
                            root.filter = root.filter.slice(0, -1);
                        else
                            root.filtering = false;
                    } else if (k === Qt.Key_Down) {
                        root.vertical(1);
                    } else if (k === Qt.Key_Up) {
                        root.vertical(-1);
                    } else if (!mod && t.length === 1 && t >= " ") {
                        root.filter += t;
                    } else {
                        event.accepted = false;
                    }
                    return;
                }

                if (root.pending !== "") {
                    const p = root.pending;
                    root.pending = "";
                    root.chord(p, t);
                    return;
                }

                if (mod) {
                    event.accepted = false;
                } else if (k === Qt.Key_Escape) {
                    if (root.filter.length)
                        root.filter = "";
                    else if (root.level === 1)
                        root.back();
                    else
                        root.open = false;
                } else if (t === "g" || t === "'" || (t === "m" && root.level === 1)) {
                    root.pending = t;
                    pendingTimer.restart();
                } else if (t === "G" || k === Qt.Key_End) {
                    root.edge(true);
                } else if (k === Qt.Key_Home) {
                    root.edge(false);
                } else if (t === "/") {
                    root.level = 0;
                    root.filtering = true;
                } else if (t === "x") {
                    root.closeWindow();
                } else if (/^[0-9]$/.test(t)) {
                    root.digit(t);
                } else if (k === Qt.Key_Return || k === Qt.Key_Enter) {
                    root.enter();
                } else if (k === Qt.Key_Tab || k === Qt.Key_Backtab) {
                    root.drill();
                } else if (k === Qt.Key_Backspace) {
                    root.back();
                } else if (k === Qt.Key_H || k === Qt.Key_Left) {
                    root.move(-1, 0);
                } else if (k === Qt.Key_L || k === Qt.Key_Right) {
                    root.move(1, 0);
                } else if (k === Qt.Key_J || k === Qt.Key_Down) {
                    root.move(0, 1);
                } else if (k === Qt.Key_K || k === Qt.Key_Up) {
                    root.move(0, -1);
                } else {
                    event.accepted = false;
                }
            }

            // covert: the hacking network instead (same state and keys)
            CovertNet {
                anchors.fill: parent
                visible: Theme.icons
                sw: root
            }

            Item {
                id: win
                visible: !Theme.icons
                anchors.centerIn: parent
                width: Math.min(1040, parent.width - 80)
                readonly property int tableH: 14 + Math.min(6, Math.max(1, root.wins.length)) * 26
                readonly property int contentH: mapView.mapH + tableH
                height: 28 + 20 + contentH + 20 + 54

                MouseArea {
                    anchors.fill: parent
                }

                // a window: the frame lit, the shadow in the frame's resting colour
                HatchShadow { color: Theme.frame }
                MenuFrame { id: mapFrame; w: 0; anchors.fill: parent }
                WindowFrame { anchors.fill: parent }

                Rectangle {
                    x: 2
                    y: 2
                    width: parent.width - 4
                    height: 26
                    // no band: the title as text, TITLE > (covert keeps its dark band)
                    color: Theme.icons ? Theme.frameLive : "transparent"

                    TitlePill {
                        id: mapTitle
                        boxed: false
                        textColor: Theme.icons ? Theme.bandTitle : Theme.fg
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.level === 0 ? (Theme.ice ? "NET ARCHITECTURE · FLOORS" : "SITE PLAN · WORKSPACES")
                            : (Theme.ice ? "NET ARCHITECTURE · " : "SITE PLAN · ") + root.label(root.groups[root.wsIdx])
                    }
                    WindowChevron {
                        id: mapChevron
                        visible: !Theme.icons
                        anchors.left: mapTitle.right
                        anchors.leftMargin: Theme.icons ? 0 : 8
                        width: Theme.icons ? 0 : implicitWidth
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    BarText {
                        anchors.left: mapChevron.right
                        anchors.leftMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        text: "窓"
                        visible: !Theme.english
                        font.family: "Noto Sans CJK JP"
                        color: Theme.icons ? Theme.bg : Theme.muted
                        font.pixelSize: Theme.fontSize - 1
                    }
                    BarText {
                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        readonly property int open: root.all.reduce((n, g) => n + g.wins.length, 0)
                        text: Theme.icons ? open + " OPEN" : "[" + open + " OPEN]"
                        color: Theme.icons ? Theme.bg : Theme.accent
                        font.pixelSize: Theme.fontSize - 3
                        font.letterSpacing: 1
                    }
                }

                Item {
                    id: mapView
                    x: 22
                    y: 48
                    width: win.width - 44
                    height: mapH

                    readonly property int gap: 14
                    readonly property int headW: 92
                    readonly property int lines: root.mapRows.length
                    readonly property bool annex: root.mapRows.some(r => r.scratch)
                    readonly property int annexGap: annex ? 22 : 0
                    readonly property real tileW: Math.floor((width - headW - gap * 4) / 5)
                    readonly property real tileH: Math.round(tileW * 9 / 16) + 20
                    readonly property real mapH: lines * (tileH + gap) - gap + annexGap
                    readonly property var cellOf: {
                        const out = {};
                        root.mapRows.forEach((r, ri) => r.idx.forEach((i, c) => out[i] = { row: ri, col: c, scratch: r.scratch }));
                        return out;
                    }
                    function rowY(ri) {
                        return ri * (tileH + gap) + (root.mapRows[ri]?.scratch ? annexGap : 0);
                    }

                    // dragging a window between rooms: what's carried, where the pointer is, the room under it
                    property var dragWin: null
                    property int dragFrom: -1
                    property point dragAt: Qt.point(0, 0)
                    property size dragSize: Qt.size(0, 0)
                    readonly property int dropIdx: dragWin ? tileAt(dragAt.x, dragAt.y) : -1
                    function tileAt(x, y) {
                        for (const i in cellOf) {
                            const c = cellOf[i], tx = headW + c.col * (tileW + gap), ty = rowY(c.row);
                            if (x >= tx && x < tx + tileW && y >= ty && y < ty + tileH)
                                return Number(i);
                        }
                        return -1;
                    }
                    // the room it would land in, and the carried window following the pointer
                    Rectangle {
                        z: 50
                        visible: mapView.dropIdx >= 0 && mapView.dropIdx !== mapView.dragFrom
                        readonly property var c: mapView.cellOf[mapView.dropIdx] ?? { row: 0, col: 0 }
                        x: mapView.headW + c.col * (mapView.tileW + mapView.gap) - 4
                        y: mapView.rowY(c.row) - 4
                        width: mapView.tileW + 8
                        height: mapView.tileH + 8
                        color: "transparent"
                        border.width: 2
                        border.color: Theme.accent
                    }
                    Rectangle {
                        z: 51
                        visible: !!mapView.dragWin
                        x: mapView.dragAt.x - width / 2
                        y: mapView.dragAt.y - height / 2
                        width: Math.max(24, mapView.dragSize.width)
                        height: Math.max(16, mapView.dragSize.height)
                        color: Qt.alpha(Theme.accent, 0.25)
                        border.width: 1
                        border.color: Theme.accent
                    }
                    function drop() {
                        const g = root.groups[dropIdx];
                        if (g && dropIdx !== dragFrom)
                            root.moveTo(dragWin.id, g);
                        dragWin = null;
                    }

                    Canvas {
                        anchors.fill: parent
                        anchors.margins: -6
                        onWidthChanged: requestPaint()
                        onHeightChanged: requestPaint()
                        onPaint: {
                            const ctx = getContext("2d");
                            ctx.reset();
                            ctx.fillStyle = "rgba(255,255,255,0.07)";
                            for (let y = 3; y < height; y += 12)
                                for (let x = 3; x < width; x += 12)
                                    ctx.fillRect(x, y, 1, 1);
                        }
                    }

                    Repeater {
                        model: root.mapRows
                        Column {
                            required property var modelData
                            required property int index
                            readonly property int floor: root.mapRows.slice(0, index + 1).filter(r => r.first && !r.scratch).length
                            visible: modelData.first
                            x: 0
                            y: mapView.rowY(index) + 20
                            width: mapView.headW - 12
                            spacing: 2
                            BarText {
                                text: Theme.ice ? (modelData.scratch ? "STASH" : "FLOOR " + String(parent.floor).padStart(2, "0"))
                                    : modelData.scratch ? "ANNEX" : String(parent.floor) + "F"
                                color: Theme.fg
                                font.pixelSize: Theme.ice ? Theme.fontSize + 1 : Theme.fontSize + 6
                                font.letterSpacing: 1
                            }
                            BarText {
                                text: modelData.scratch ? "SCRATCH" : modelData.key
                                color: Theme.muted
                                font.pixelSize: Theme.fontSize - 4
                                font.letterSpacing: 1
                            }
                            Rectangle {
                                width: 24
                                height: 2
                                color: Theme.border
                            }
                        }
                    }
                    Canvas {
                        visible: mapView.annex
                        x: 0
                        y: mapView.rowY(root.mapRows.findIndex(r => r.scratch)) - mapView.annexGap / 2 - mapView.gap / 2 - 1
                        width: mapView.width
                        height: 2
                        onWidthChanged: requestPaint()
                        onPaint: {
                            const ctx = getContext("2d");
                            ctx.reset();
                            ctx.fillStyle = String(Theme.border);
                            for (let x = 0; x < width; x += 10)
                                ctx.fillRect(x, 0, 5, 1);
                        }
                    }

                    Repeater {
                        model: root.groups

                        delegate: Item {
                            id: tile
                            required property var modelData
                            required property int index
                            readonly property bool chosen: index === root.wsIdx
                            readonly property bool vacant: modelData.empty === true
                            readonly property bool here: !modelData.scratch && modelData.num === root.here
                            readonly property bool shown: !modelData.scratch && !here && root.onScreen.includes(modelData.num)
                            readonly property var cell: mapView.cellOf[index] ?? { row: 0, col: 0 }
                            readonly property real k: (width - 4) / Math.max(1, modelData.rect.width)
                            x: mapView.headW + cell.col * (mapView.tileW + mapView.gap)
                            y: mapView.rowY(cell.row)
                            width: mapView.tileW
                            height: mapView.tileH

                            ChamferFrame {
                                visible: !tile.vacant
                                anchors.fill: parent
                                cut: 10
                                strokeWidth: 1
                                stroke: tile.chosen ? Theme.fg : tile.here ? Theme.accent : Theme.border
                                fill: "#0c0c0c"
                            }
                            Canvas {
                                visible: tile.vacant
                                anchors.fill: parent
                                readonly property color ink: tile.chosen ? Theme.fg : tile.here ? Theme.accent : Theme.dim
                                onInkChanged: requestPaint()
                                onWidthChanged: requestPaint()
                                onHeightChanged: requestPaint()
                                onPaint: {
                                    const ctx = getContext("2d");
                                    ctx.reset();
                                    ctx.strokeStyle = String(ink);
                                    ctx.lineWidth = 1;
                                    ctx.setLineDash([4, 4]);
                                    ctx.beginPath();
                                    ctx.moveTo(0.5, 0.5);
                                    ctx.lineTo(width - 10.5, 0.5);
                                    ctx.lineTo(width - 0.5, 10.5);
                                    ctx.lineTo(width - 0.5, height - 0.5);
                                    ctx.lineTo(0.5, height - 0.5);
                                    ctx.closePath();
                                    ctx.stroke();
                                }
                            }
                            Rectangle {
                                anchors.fill: parent
                                anchors.margins: -5
                                visible: tile.chosen
                                color: "transparent"
                                border.width: 2
                                border.color: Theme.select
                            }

                            Row {
                                x: 6
                                y: 3
                                spacing: 6
                                Rectangle {
                                    visible: tile.here || tile.shown
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 7
                                    height: 7
                                    rotation: 45
                                    color: tile.here ? Theme.accent : "transparent"
                                    border.width: tile.here ? 0 : 1
                                    border.color: Theme.muted
                                }
                                BarText {
                                    text: root.label(tile.modelData)
                                    color: tile.chosen ? Theme.fg : tile.here ? Theme.accent : tile.vacant ? Theme.dim : Theme.muted
                                    font.pixelSize: Theme.fontSize - 3
                                    font.letterSpacing: 1
                                }
                            }
                            BarText {
                                visible: !tile.vacant
                                anchors.right: parent.right
                                anchors.rightMargin: 14
                                y: 3
                                text: String(tile.modelData.wins.length)
                                color: Theme.border
                                font.pixelSize: Theme.fontSize - 5
                            }
                            BarText {
                                visible: tile.vacant
                                anchors.centerIn: parent
                                anchors.verticalCenterOffset: 8
                                text: Theme.ice ? "EMPTY FLOOR" : "VACANT"
                                color: tile.chosen ? Theme.muted : Theme.dim
                                font.pixelSize: Theme.fontSize - 4
                                font.letterSpacing: 2
                            }

                            Item {
                                x: 2
                                y: 20
                                width: parent.width - 4
                                height: parent.height - 22
                                clip: true

                                // the scratchpad as a list: no geometry worth drawing
                                Column {
                                    visible: tile.modelData.scratch === true
                                    anchors.centerIn: parent
                                    spacing: 2
                                    Repeater {
                                        model: tile.modelData.scratch ? tile.modelData.wins : []
                                        BarText {
                                            required property var modelData
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            text: root.appName(modelData.app)
                                            color: Theme.muted
                                            font.pixelSize: Theme.fontSize - 4
                                            font.letterSpacing: 1
                                        }
                                    }
                                }

                                Repeater {
                                    model: tile.modelData.scratch ? [] : tile.modelData.wins

                                    delegate: Item {
                                        id: blk
                                        required property var modelData
                                        readonly property bool picked: tile.chosen && root.level === 1 && modelData.id === root.wins[root.winIdx]?.id
                                        x: (modelData.rect.x - tile.modelData.rect.x) * tile.k
                                        y: (modelData.rect.y - tile.modelData.rect.y) * tile.k
                                        width: Math.max(6, modelData.rect.width * tile.k - 2)
                                        height: Math.max(6, modelData.rect.height * tile.k - 2)
                                        z: modelData.floating ? 1 : 0

                                        Rectangle {
                                            anchors.fill: parent
                                            color: "#0c0c0c"
                                            border.width: blk.picked ? 2 : 1
                                            border.color: blk.picked ? Theme.select : blk.modelData.focused ? Theme.accent : blk.modelData.floating ? Theme.cyan : Theme.muted
                                        }
                                        Canvas {
                                            visible: blk.modelData.focused
                                            anchors.fill: parent
                                            anchors.margins: 2
                                            onWidthChanged: requestPaint()
                                            onHeightChanged: requestPaint()
                                            onPaint: {
                                                const ctx = getContext("2d");
                                                ctx.reset();
                                                ctx.strokeStyle = String(Theme.accent);
                                                ctx.globalAlpha = 0.35;
                                                ctx.lineWidth = 1;
                                                for (let d = -height; d < width; d += 6) {
                                                    ctx.beginPath();
                                                    ctx.moveTo(d, height);
                                                    ctx.lineTo(d + height, 0);
                                                    ctx.stroke();
                                                }
                                            }
                                        }
                                        BarText {
                                            anchors.centerIn: parent
                                            width: parent.width - 6
                                            horizontalAlignment: Text.AlignHCenter
                                            visible: parent.width > 30 && parent.height > 14
                                            text: root.appName(blk.modelData.app)
                                            elide: Text.ElideRight
                                            color: blk.picked ? Theme.fg : blk.modelData.focused ? Theme.fg : Theme.muted
                                            font.pixelSize: Theme.fontSize - 5
                                            font.letterSpacing: 1
                                        }
                                        // click jumps to it; drag it onto another room to move it there
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: dragging ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                                            preventStealing: true
                                            property point start
                                            property bool dragging: false
                                            onPressed: m => start = Qt.point(m.x, m.y)
                                            onPositionChanged: m => {
                                                if (!dragging && Math.hypot(m.x - start.x, m.y - start.y) > 6) {
                                                    dragging = true;
                                                    mapView.dragFrom = tile.index;
                                                    mapView.dragSize = Qt.size(blk.width, blk.height);
                                                    mapView.dragWin = blk.modelData;
                                                }
                                                if (dragging)
                                                    mapView.dragAt = mapToItem(mapView, m.x, m.y);
                                            }
                                            property bool dropped: false
                                            onReleased: {
                                                dropped = dragging;
                                                if (dragging)
                                                    mapView.drop();
                                                dragging = false;
                                            }
                                            onCanceled: {
                                                dragging = false;
                                                mapView.dragWin = null;
                                            }
                                            onClicked: {
                                                if (dropped)
                                                    return;
                                                root.wsIdx = tile.index;
                                                root.level = 1;
                                                root.winIdx = Math.max(0, root.wins.findIndex(w => w.id === blk.modelData.id));
                                                root.jump();
                                            }
                                        }
                                    }
                                }
                            }

                            // hover picks; click goes there (a window drawn in it: that window)
                            HoverHandler {
                                onHoveredChanged: if (hovered && root.level === 0) {
                                    root.wsIdx = tile.index;
                                    root.winIdx = Math.max(0, root.wins.findIndex(w => w.focused));
                                }
                            }
                            TapHandler {
                                onTapped: {
                                    root.wsIdx = tile.index;
                                    root.winIdx = Math.max(0, root.wins.findIndex(w => w.focused));
                                    root.level = 0;
                                    root.enter();
                                }
                            }
                        }
                    }
                }

                // the chosen workspace's windows
                ListView {
                    id: winList
                    x: 22
                    y: 48 + mapView.mapH + 14
                    width: win.width - 44
                    height: win.tableH - 14
                    clip: true
                    model: root.wins
                    currentIndex: root.winIdx
                    boundsBehavior: Flickable.StopAtBounds
                    onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)

                    delegate: Item {
                        id: wrow
                        required property var modelData
                        required property int index
                        readonly property bool current: index === root.winIdx && root.level === 1
                        width: winList.width
                        height: 26
                        opacity: root.level === 0 ? 0.55 : 1

                        Rectangle {
                            anchors.fill: parent
                            visible: wrow.current
                            color: Theme.fg
                        }
                        Rectangle {
                            visible: !wrow.current
                            anchors.bottom: parent.bottom
                            width: parent.width
                            height: 1
                            color: Theme.dim
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 12
                            BarText {
                                Layout.preferredWidth: 22
                                text: String(wrow.index + 1).padStart(2, "0")
                                color: wrow.current ? Theme.bg : Theme.border
                                font.family: Theme.font
                                font.pixelSize: Theme.fontSize - 2
                            }
                            BarText {
                                Layout.preferredWidth: 110
                                text: root.appName(wrow.modelData.app)
                                color: wrow.current ? Theme.bg : wrow.modelData.focused ? Theme.accent : Theme.muted
                                font.pixelSize: Theme.fontSize - 2
                                font.letterSpacing: 1
                                elide: Text.ElideRight
                            }
                            BarText {
                                Layout.fillWidth: true
                                text: wrow.modelData.title || wrow.modelData.app
                                color: wrow.current ? Theme.bg : Theme.fg
                                font.family: Theme.font
                                font.capitalization: Font.MixedCase
                                font.pixelSize: Theme.fontSize - 1
                                elide: Text.ElideRight
                            }
                            BarText {
                                visible: text.length > 0
                                text: (wrow.modelData.marks ?? []).filter(m => m.length === 1).map(m => "'" + m).join(" ")
                                color: wrow.current ? Theme.bg : Theme.teal
                                font.weight: Font.DemiBold
                            }
                            BarText {
                                visible: wrow.modelData.floating
                                text: "FLOAT"
                                color: wrow.current ? Theme.bg : Theme.cyan
                                font.pixelSize: Theme.fontSize - 4
                                font.letterSpacing: 1
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            onEntered: if (root.level === 1) root.winIdx = wrow.index
                            onClicked: {
                                root.level = 1;
                                root.winIdx = wrow.index;
                                root.jump();
                            }
                        }
                    }
                }

                Column {
                    anchors.left: parent.left
                    anchors.leftMargin: 22
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 8
                    spacing: 6

                    Row {
                        spacing: 16
                        KeyCap { key: "H J K L"; label: "MOVE" }
                        KeyCap { key: "ENTER"; label: "JUMP" }
                        KeyCap { key: "TAB"; label: root.level === 0 ? "WINDOWS" : "WORKSPACES" }
                        KeyCap { key: "ESC"; label: root.level === 0 ? "CLOSE" : "BACK" }
                        KeyCap { key: "/"; label: "FILTER" }
                    }

                    // status: the filter, a pending prefix, or the actions
                    Row {
                        spacing: 16
                        visible: !root.status
                        opacity: root.level === 1 ? 1 : 0.4
                        KeyCap { key: "X"; label: "CLOSE WINDOW" }
                        KeyCap { key: "M 1-9"; label: "SEND" }
                        KeyCap { key: "M A-Z"; label: "MARK" }
                        KeyCap { key: "' A-Z"; label: "GO TO MARK" }
                    }
                    BarText {
                        visible: root.status
                        height: 16
                        verticalAlignment: Text.AlignVCenter
                        color: Theme.accent
                        font.letterSpacing: 1
                        font.pixelSize: Theme.fontSize - 2
                        text: root.filtering ? "/ " + root.filter + "█"
                            : root.filter !== "" ? "FILTER: " + root.filter + "   (Esc clears)"
                            : root.pending === "m" ? "SEND: 1-9 workspace   ·   MARK: a-z"
                            : root.pending === "'" ? "GO TO MARK: a-z"
                            : "g…"
                    }
                }
            }
        }
    }
}
