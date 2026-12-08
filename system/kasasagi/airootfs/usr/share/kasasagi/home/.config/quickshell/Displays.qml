import QtQuick
import Quickshell
import Quickshell.Io

// Display organizer (Super+Shift+D, `qs ipc call displays toggle`). Logic only; the looks are
// DisplaysCovert / DisplaysReplika / DisplaysBartmoss.qml (each gets this as `org`), the board DisplayBoard.qml.
// Keys in onKey(): H J K L pick, Enter lifts / drops, R rotates, M / N mode, + / - scale, 1-0 assign a
// workspace, D power, A apply (reverts after 15 s unless kept).
// Kept layouts go to ~/.local/state/hypr/layouts.json, one per set of connected monitors (hypr/layouts.py, so home and
// work each keep theirs; monitors.py switches to the one that matches), and layouts.py also writes the one in use to
// monitors.lua (by make and model, loaded by hyprland.lua) and workspaces.json (read by hypr/monitors.py).
Scope {
    id: root
    property bool open: false

    readonly property int cell: 320
    readonly property var scales: [1, 1.2, 1.25, 1.5, 1.6, 1.75, 2, 2.5, 3]
    // [{ name, desc, modes: ["1920x1080@60.00"], mode, scale, transform, x, y, off }]
    property var mons: []
    // as it stands, for cancel / revert
    property var saved: []
    // ports Hyprland has off right now
    property var liveOff: []
    // workspace -> port: { 1: "eDP-1", ... }
    property var wsMap: ({})
    property var wsSaved: ({})
    readonly property string wsFile: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/hypr/workspaces.json"
    property int sel: 0
    property bool carrying: false
    property var lifted: null          // the carried monitor as it was, for Esc
    property int confirm: 0            // seconds left to keep an applied layout; 0 none
    // lit in the designs' action menus
    property string lastAct: ""
    readonly property string stateFile: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/hypr/monitors.lua"

    IpcHandler {
        target: "displays"
        function toggle(): void {
            root.open = !root.open;
        }
    }

    onOpenChanged: {
        if (open) {
            Sound.play("click");
            carrying = false;
            // closed and opened again while an applied layout waits to be kept: the countdown goes on (Enter keeps)
            // instead of the applied layout staying live but never written
            if (confirm > 0)
                return;
            lastAct = "LIFT";
            query.running = true;
        }
    }

    // ---------------------------------------------------------------- the monitors
    Process {
        id: query
        command: ["hyprctl", "monitors", "all", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                let list = [];
                try {
                    list = JSON.parse(text);
                } catch (e) {}
                const ms = list.map(m => ({
                    name: m.name,
                    off: !!m.disabled,
                    desc: m.description || m.model || "",
                    make: m.make || "",
                    model: m.model || "",
                    modes: (m.availableModes || []).map(s => s.replace(/Hz$/, "")),
                    // an off monitor reports no mode: use its preferred one
                    mode: m.width > 0 && m.height > 0 ? m.width + "x" + m.height + "@" + m.refreshRate.toFixed(2)
                        : ((m.availableModes || [])[0] || "1920x1080@60.00Hz").replace(/Hz$/, ""),
                    scale: m.scale,
                    transform: m.transform,
                    x: m.x,
                    y: m.y
                }));
                root.mons = ms;
                root.saved = JSON.parse(JSON.stringify(ms));
                root.liveOff = ms.filter(m => m.off).map(m => m.name);
                root.sel = Math.max(0, Math.min(root.sel, ms.length - 1));
                wsQuery.running = true;
            }
        }
    }
    // the workspace plan as kept (default 1-5 laptop, 6-10 external), as monitors.py reads it
    Process {
        id: wsQuery
        command: ["cat", root.wsFile]
        stdout: StdioCollector {
            onStreamFinished: {
                let kept = {};
                try {
                    kept = JSON.parse(text).monitors || {};
                } catch (e) {}
                const ms = root.mons.filter(m => !m.off), laptop = ms.find(m => m.name === "eDP-1"), ext = ms.find(m => m.name !== "eDP-1");
                const map = {};
                for (let n = 1; n <= 10; n++)
                    map[n] = ((n <= 5 ? laptop || ext : ext || laptop) || {}).name || "";
                for (const key in kept) {
                    const m = ms.find(m => key === m.name || key === "desc:" + m.desc);
                    if (m && Array.isArray(kept[key]))
                        kept[key].forEach(n => {
                            if (n >= 1 && n <= 10)
                                map[n] = m.name;
                        });
                }
                root.wsMap = map;
                root.wsSaved = Object.assign({}, map);
            }
        }
    }
    function wsOf(m) {
        const out = [];
        for (let n = 1; n <= 10; n++)
            if (m && wsMap[n] === m.name)
                out.push(n);
        return out;
    }

    function lit(list) {
        return (list || mons).filter(m => !m.off);
    }
    // never the last one on; its workspaces go to the first other one on
    function togglePower() {
        const m = mons[sel];
        if (!m)
            return;
        lastAct = "POWER";
        if (m.off) {
            change(sel, x => x.off = false);
            settle(sel);
            Sound.play("knob");
            return;
        }
        const rest = lit().filter(o => o.name !== m.name);
        if (!rest.length) {
            Sound.play("error");
            return;
        }
        const to = (rest.find(o => o.name === "eDP-1") || rest[0]).name, map = Object.assign({}, wsMap);
        for (let n = 1; n <= 10; n++)
            if (map[n] === m.name)
                map[n] = to;
        wsMap = map;
        change(sel, x => x.off = true);
        Sound.play("knob");
    }
    // the focused screen, unless that one's being turned off
    readonly property var home: {
        const offs = mons.filter(m => m.off).map(m => m.name);
        const f = Theme.focusedScreen;
        if (f && !offs.includes(f.name))
            return f;
        return Quickshell.screens.find(s => !offs.includes(s.name)) ?? f;
    }

    function brand(m) {
        const t = ((m.make || m.desc || "") + "").toUpperCase();
        const known = [["ASUS", "ASUS"], ["INNOLUX", "INNOLUX"], ["CHIMEI", "INNOLUX"], ["DELL", "DELL"], ["LG ", "LG"], ["GOLDSTAR", "LG"],
                       ["SAMSUNG", "SAMSUNG"], ["BENQ", "BENQ"], ["AOC", "AOC"], ["ACER", "ACER"], ["LENOVO", "LENOVO"], ["BOE", "BOE"],
                       ["AU OPTRONICS", "AUO"], ["SHARP", "SHARP"], ["HEWLETT", "HP"], ["HP ", "HP"], ["GIGA", "GIGABYTE"], ["MSI", "MSI"],
                       ["MICRO-STAR", "MSI"], ["PHILIPS", "PHILIPS"], ["VIEWSONIC", "VIEWSONIC"], ["IIYAMA", "IIYAMA"], ["EIZO", "EIZO"],
                       ["APPLE", "APPLE"], ["SONY", "SONY"], ["RED HAT", "QEMU"], ["QEMU", "QEMU"]];
        const k = known.find(p => t.includes(p[0]));
        return k ? k[1] : (t.split(/\s+/)[0] || "DISPLAY").slice(0, 9);
    }
    // the maker once (a Dell's model already reads "DELL P2219H")
    function makeModel(m) {
        const b = brand(m), mo = (m.model || "").trim();
        return !mo ? b : mo.toUpperCase().startsWith(b) ? mo.toUpperCase() : b + " " + mo.toUpperCase();
    }
    // laptop or VM panel
    function builtin(m) {
        return /^(eDP|LVDS|DSI)/.test(m.name);
    }
    function aspect(m) {
        const r = m.mode.match(/^(\d+)x(\d+)/), g = (a, b) => b ? g(b, a % b) : a;
        const w = Number(r[1]), h = Number(r[2]), d = g(w, h);
        const a = w / d + ":" + h / d;
        return a === "8:5" ? "16:10" : a === "64:27" || a === "43:18" ? "21:9" : a;
    }

    // logical: mode over scale, swapped for 90° / 270°
    function dims(m) {
        const r = m.mode.match(/^(\d+)x(\d+)/);
        let w = Math.round(Number(r[1]) / m.scale), h = Math.round(Number(r[2]) / m.scale);
        return m.transform % 2 ? { w: h, h: w } : { w: w, h: h };
    }
    function rect(m) {
        const d = dims(m);
        return { x: m.x, y: m.y, w: d.w, h: d.h };
    }
    function overlaps(a, b) {
        return a.x < b.x + b.w && b.x < a.x + a.w && a.y < b.y + b.h && b.y < a.y + a.h;
    }
    function touches(a, b) {
        const vy = Math.min(a.y + a.h, b.y + b.h) - Math.max(a.y, b.y);
        const vx = Math.min(a.x + a.w, b.x + b.w) - Math.max(a.x, b.x);
        return ((a.x + a.w === b.x || b.x + b.w === a.x) && vy > 0) || ((a.y + a.h === b.y || b.y + b.h === a.y) && vx > 0);
    }
    function clamp(v, lo, hi) {
        return Math.max(lo, Math.min(hi, v));
    }

    // where it is if it overlaps nothing, else the nearest free spot along a neighbour's edge
    function settle(i) {
        const ms = mons.slice();
        const m = Object.assign({}, ms[i]);
        const R = rect(m);
        const others = ms.filter((o, k) => k !== i && !o.off).map(rect);
        if (!others.length)
            return;
        const free = r => !others.some(o => overlaps(r, o));
        if (free(R))
            return;
        let best = null, bd = Infinity;
        for (const O of others) {
            const ys = clamp(R.y, O.y - R.h + 1, O.y + O.h - 1), xs = clamp(R.x, O.x - R.w + 1, O.x + O.w - 1);
            for (const c of [{ x: O.x + O.w, y: ys }, { x: O.x - R.w, y: ys }, { x: xs, y: O.y + O.h }, { x: xs, y: O.y - R.h }]) {
                const r = { x: c.x, y: c.y, w: R.w, h: R.h };
                if (!free(r))
                    continue;
                const d = Math.hypot(c.x - R.x, c.y - R.y);
                if (d < bd) {
                    bd = d;
                    best = c;
                }
            }
        }
        if (best) {
            m.x = best.x;
            m.y = best.y;
            ms[i] = m;
            mons = ms;
        }
    }

    // the board in logical px: the opened layout plus half the largest monitor round it, room to rotate any
    readonly property var field: {
        const box = rs => ({ x: Math.min(...rs.map(r => r.x)), y: Math.min(...rs.map(r => r.y)),
                             x1: Math.max(...rs.map(r => r.x + r.w)), y1: Math.max(...rs.map(r => r.y + r.h)) });
        const base = lit(saved).map(m => rect(m)), now = lit(mons).map(m => rect(m));
        if (!base.length)
            return { x: 0, y: 0, w: cell * 6, h: cell * 4 };
        const pad = Math.ceil(Math.max(...base.map(r => Math.max(r.w, r.h))) / 2 / cell) * cell;
        const b = box(base), n = now.length ? box(now) : b;
        const x0 = Math.floor(Math.min(b.x - pad, n.x) / cell) * cell, y0 = Math.floor(Math.min(b.y - pad, n.y) / cell) * cell;
        const x1 = Math.ceil(Math.max(b.x1 + pad, n.x1) / cell) * cell, y1 = Math.ceil(Math.max(b.y1 + pad, n.y1) / cell) * cell;
        return { x: x0, y: y0, w: x1 - x0, h: y1 - y0 };
    }

    function change(i, f) {
        const ms = mons.slice();
        const m = Object.assign({}, ms[i]);
        f(m);
        ms[i] = m;
        mons = ms;
    }

    // RIGHT OF eDP-1 · BOTTOM 100 PX HIGHER
    function relation(i) {
        if (!mons[i])
            return "";
        if (mons[i].off)
            return "TURNED OFF · KEPT ASIDE";
        if (lit().length < 2)
            return "THE ONLY DISPLAY";
        const R = rect(mons[i]);
        for (let k = 0; k < mons.length; k++) {
            if (k === i || mons[k].off)
                continue;
            const O = rect(mons[k]);
            if (!touches(R, O))
                continue;
            const vert = (d, a, b) => d === 0 ? a + " ALIGNED" : a + " " + Math.abs(d) + " PX " + (d < 0 ? b[0] : b[1]);
            if (R.x === O.x + O.w || R.x + R.w === O.x) {
                const side = R.x === O.x + O.w ? "RIGHT OF " : "LEFT OF ";
                const top = R.y - O.y, bottom = (R.y + R.h) - (O.y + O.h);
                return side + mons[k].name + " · " + (bottom === 0 || top !== 0 && Math.abs(bottom) < Math.abs(top)
                    ? vert(bottom, "BOTTOM", ["HIGHER", "LOWER"]) : vert(top, "TOP", ["HIGHER", "LOWER"]));
            }
            const side = R.y === O.y + O.h ? "BELOW " : "ABOVE ";
            return side + mons[k].name + " · " + vert(R.x - O.x, "LEFT EDGE", ["FURTHER LEFT", "FURTHER RIGHT"]);
        }
        let near = "", gap = Infinity;
        for (let k = 0; k < mons.length; k++) {
            if (k === i || mons[k].off)
                continue;
            const O = rect(mons[k]);
            const gx = Math.max(O.x - (R.x + R.w), R.x - (O.x + O.w), 0), gy = Math.max(O.y - (R.y + R.h), R.y - (O.y + O.h), 0);
            if (Math.hypot(gx, gy) >= gap)
                continue;
            gap = Math.hypot(gx, gy);
            near = gx >= gy ? Math.round(gx) + " PX " + (R.x > O.x ? "RIGHT OF " : "LEFT OF ") + mons[k].name
                            : Math.round(gy) + " PX " + (R.y > O.y ? "BELOW " : "ABOVE ") + mons[k].name;
        }
        return "APART · " + near;
    }

    // ---------------------------------------------------------------- applying
    // byModel: name monitors by make and model (the saved file) instead of port
    function rules(list, byModel) {
        const lua = t => '"' + t.replace(/\\/g, "\\\\").replace(/"/g, '\\"') + '"';
        return list.map(m => "hl.monitor({ output = " + lua(byModel && m.desc ? "desc:" + m.desc : m.name) + (m.off ? ", disabled = true })"
            : ', mode = "' + m.mode + '", position = "' + m.x + "x" + m.y + '", scale = ' + m.scale + ", transform = " + m.transform + " })"));
    }
    function stateBody(list) {
        return "-- written by the display organizer (Quickshell, Displays.qml); hyprland.lua loads it\n" + rules(list, true).join("\n") + "\n";
    }
    // `hyprctl eval` reconfigures monitors that are on, but can't bring a disabled one back: only a reload can.
    // So turning one on writes the saved file (the old one kept as .keep for revert) and reloads; workspace rules
    // go in again after (a reload clears them), and Covert.qml restores the mode's Hyprland look. Returns whether
    // it reloaded.
    function push(list) {
        const wake = list.some(m => !m.off && liveOff.includes(m.name));
        liveOff = list.filter(m => m.off).map(m => m.name);
        if (wake) {
            Quickshell.execDetached(["sh", "-c", 'f="$1"; [ -e "$f.keep" ] || [ -e "$f.none" ] || cp "$f" "$f.keep" 2>/dev/null || : > "$f.none"; '
                + 'mkdir -p "$(dirname "$f")" && printf "%s" "$2" > "$f" && hyprctl reload >/dev/null', "sh", stateFile, stateBody(list)]);
            rewire.restart();
            return true;
        }
        list = list.filter(m => !m.off).concat(list.filter(m => m.off));
        Quickshell.execDetached(["sh", "-c", 'for r in "$@"; do hyprctl eval "$r" >/dev/null; done', "sh", ...rules(list)]);
        return false;
    }
    Timer {
        id: rewire
        interval: 1500
        onTriggered: root.pushWs(root.wsMap)
    }
    // each monitor's lowest workspace is its default; open ones are moved where they belong
    function pushWs(map) {
        const first = {}, cmds = [];
        for (let n = 1; n <= 10; n++) {
            const mon = map[n];
            if (!mon || mons.some(m => m.name === mon && m.off))
                continue;
            if (!(mon in first))
                first[mon] = n;
            cmds.push("eval", 'hl.workspace_rule({ workspace = "' + n + '", monitor = "' + mon + '"' + (first[mon] === n ? ", default = true" : "") + " })");
            const ws = Object.values(Compositor.workspaces).find(w => w.num === n);
            if (ws && ws.output !== mon)
                cmds.push("dispatch", 'hl.dsp.workspace.move({ workspace = "' + n + '", monitor = "' + mon + '" })');
        }
        Quickshell.execDetached(["sh", "-c", 'while [ $# -gt 1 ]; do hyprctl "$1" "$2" >/dev/null; shift 2; done', "sh", ...cmds]);
    }
    function apply() {
        if (!push(mons))
            pushWs(wsMap);
        confirm = 15;
        Sound.play("latch");
    }
    function keep() {
        confirm = 0;
        saved = JSON.parse(JSON.stringify(mons));
        wsSaved = Object.assign({}, wsMap);
        const plan = {};
        mons.forEach(m => plan[m.desc ? "desc:" + m.desc : m.name] = wsOf(m));
        // one layout per set of connected monitors (hypr/layouts.py): keeping one at work leaves home's alone. The
        // helper also rewrites monitors.lua and workspaces.json for the set in use, and drops the revert backup
        Quickshell.execDetached(["python3", Quickshell.env("HOME") + "/.config/hypr/layouts.py", "keep", JSON.stringify({
            mons: mons.map(m => ({ name: m.name, desc: m.desc, off: m.off, mode: m.mode, x: m.x, y: m.y, scale: m.scale, transform: m.transform })),
            plan: plan
        })]);
        Sound.play("click");
    }
    function revert() {
        confirm = 0;
        mons = JSON.parse(JSON.stringify(saved));
        wsMap = Object.assign({}, wsSaved);
        Quickshell.execDetached(["sh", "-c", 'f="$1"; if [ -e "$f.keep" ]; then mv "$f.keep" "$f"; elif [ -e "$f.none" ]; then rm -f "$f" "$f.none"; fi', "sh", stateFile]);
        if (!push(mons))
            pushWs(wsMap);
        Sound.play("error");
    }
    Timer {
        running: root.confirm > 0
        interval: 1000
        repeat: true
        onTriggered: {
            root.confirm--;
            if (root.confirm === 0)
                root.revert();
        }
    }

    // ---------------------------------------------------------------- alignment
    // edges and middle along an axis, as offsets
    function lines(r, axis) {
        return axis === "x" ? [r.x, r.x + r.w / 2, r.x + r.w] : [r.y, r.y + r.h / 2, r.y + r.h];
    }
    // snap edge-to-edge, middle-to-middle or edge-to-far-edge. A move stops at the first of them it passes, so a step
    // can't jump over one (the middle sits half a size difference from the edges, often under a step); a step that
    // passes none still snaps to one within a third of a cell past it
    function snapTo(i, axis, from, to, len, nudge) {
        const offs = [0, len / 2, len], ps = [];
        mons.forEach((o, k) => {
            if (k === i || o.off)
                return;
            for (const v of lines(rect(o), axis))
                for (const off of offs)
                    ps.push(Math.round(v - off));
        });
        const dir = Math.sign(to - from);
        const passed = ps.filter(p => (p - from) * dir > 0 && Math.abs(p - from) <= Math.abs(to - from));
        if (passed.length)
            return passed.reduce((a, b) => Math.abs(b - from) < Math.abs(a - from) ? b : a);
        if (nudge)
            return to;
        const near = ps.filter(p => Math.abs(p - to) <= cell * 0.34);
        return near.length ? near.reduce((a, b) => Math.abs(b - to) < Math.abs(a - to) ? b : a) : to;
    }
    // lines the carried display shares with another, for the boards to draw ({ axis, v })
    readonly property var guides: {
        if (!carrying || !mons[sel])
            return [];
        const R = rect(mons[sel]), out = [];
        mons.forEach((o, k) => {
            if (k === sel || o.off)
                return;
            const O = rect(o);
            for (const axis of ["x", "y"])
                for (const a of lines(R, axis))
                    for (const b of lines(O, axis))
                        if (Math.abs(a - b) < 0.5 && !out.some(g => g.axis === axis && Math.abs(g.v - a) < 0.5))
                            out.push({ axis: axis, v: a });
        });
        return out;
    }

    // ---------------------------------------------------------------- keys
    function pick(dx, dy) {
        if (mons[sel].off) {
            const k = mons.findIndex(m => !m.off);
            if (k >= 0) {
                sel = k;
                Sound.play("tick");
            }
            return;
        }
        const c = rect(mons[sel]);
        const cx = c.x + c.w / 2, cy = c.y + c.h / 2;
        let best = -1, bd = Infinity;
        mons.forEach((m, k) => {
            if (k === sel || m.off)
                return;
            const r = rect(m), ox = r.x + r.w / 2 - cx, oy = r.y + r.h / 2 - cy;
            if ((dx && Math.sign(ox) !== dx) || (dy && Math.sign(oy) !== dy))
                return;
            const d = Math.hypot(ox, oy);
            if (d < bd) {
                bd = d;
                best = k;
            }
        });
        if (best >= 0) {
            sel = best;
            Sound.play("tick");
        }
    }
    function onKey(e) {
        const k = e.key, shift = e.modifiers & Qt.ShiftModifier;
        const dir = k === Qt.Key_H || k === Qt.Key_Left ? [-1, 0] : k === Qt.Key_L || k === Qt.Key_Right ? [1, 0]
            : k === Qt.Key_K || k === Qt.Key_Up ? [0, -1] : k === Qt.Key_J || k === Qt.Key_Down ? [0, 1] : null;
        if (confirm > 0) {
            if (k === Qt.Key_Return || k === Qt.Key_Enter)
                keep();
            else if (k === Qt.Key_Escape)
                revert();
            return true;
        }
        if (!mons.length) {
            if (k === Qt.Key_Escape)
                open = false;
            return true;
        }
        if (carrying) {
            if (dir) {
                const step = shift ? 10 : cell;
                lastAct = "MOVE";
                change(sel, m => {
                    const r = rect(m), f = field;
                    const ox = m.x, oy = m.y;
                    m.x = clamp(m.x + dir[0] * step, f.x, f.x + f.w - r.w);
                    m.y = clamp(m.y + dir[1] * step, f.y, f.y + f.h - r.h);
                    if (dir[0])
                        m.x = snapTo(sel, "x", ox, m.x, r.w, shift);
                    if (dir[1])
                        m.y = snapTo(sel, "y", oy, m.y, r.h, shift);
                });
                Sound.play("tick");
            } else if (k === Qt.Key_R) {
                lastAct = "ROTATE";
                change(sel, m => m.transform = (m.transform + 1) % 4);
                Sound.play("knob");
            } else if (k === Qt.Key_M || k === Qt.Key_N) {
                lastAct = "RESOLUTION";
                change(sel, m => {
                    if (!m.modes.length)
                        return;
                    const i = m.modes.indexOf(m.mode);
                    m.mode = m.modes[((i < 0 ? 0 : i) + (k === Qt.Key_M ? 1 : -1) + m.modes.length) % m.modes.length];
                });
                Sound.play("knob");
            } else if (k === Qt.Key_Plus || k === Qt.Key_Equal || k === Qt.Key_Minus) {
                lastAct = "SCALE";
                change(sel, m => {
                    const up = k !== Qt.Key_Minus;
                    const next = up ? scales.find(s => s > m.scale + 0.001) : scales.slice().reverse().find(s => s < m.scale - 0.001);
                    if (next)
                        m.scale = next;
                });
                Sound.play("knob");
            } else if (k === Qt.Key_Return || k === Qt.Key_Enter) {
                carrying = false;
                settle(sel);
                lastAct = "LIFT";
                Sound.play("latch");
            } else if (k === Qt.Key_Escape) {
                const ms = mons.slice();
                ms[sel] = lifted;
                mons = ms;
                carrying = false;
                Sound.play("tick");
            }
            return true;
        }
        if (dir)
            pick(dir[0], dir[1]);
        else if (k === Qt.Key_Tab) {
            sel = (sel + 1) % mons.length;
            Sound.play("tick");
        } else if (k === Qt.Key_D) {
            togglePower();
        } else if ((k === Qt.Key_Return || k === Qt.Key_Enter) && !mons[sel].off) {
            lifted = Object.assign({}, mons[sel]);
            carrying = true;
            lastAct = "MOVE";
            Sound.play("click");
        } else if (k >= Qt.Key_0 && k <= Qt.Key_9) {
            const n = k === Qt.Key_0 ? 10 : k - Qt.Key_0, map = Object.assign({}, wsMap);
            lastAct = "WORKSPACE";
            if (map[n] === mons[sel].name || mons[sel].off)
                return true;
            map[n] = mons[sel].name;
            wsMap = map;
            Sound.play("knob");
        } else if (k === Qt.Key_A) {
            lastAct = "APPLY";
            apply();
        } else if (k === Qt.Key_Escape)
            open = false;
        return true;
    }

    Overlay {
        screen: root.home
        visible: root.open
        // bartmoss: outside hyprland.lua's blur rule (which matches qs-displays)
        layerName: Theme.ice ? "qs-organizer" : "qs-displays"
        color: Theme.ice ? Qt.rgba(0, 0, 0, 0.92) : Qt.rgba(0, 0, 0, 0.72)

        Item {
            id: keyCatcher
            focus: true
            Keys.onPressed: e => e.accepted = root.onKey(e)
            Connections {
                target: root
                function onOpenChanged() {
                    if (root.open)
                        Qt.callLater(() => keyCatcher.forceActiveFocus());
                }
            }
        }
        MouseArea {
            anchors.fill: parent
            onClicked: if (root.confirm === 0) root.open = false
        }

        // each design built only while open in its mode
        Loader {
            anchors.fill: parent
            active: root.open && Theme.icons
            sourceComponent: Component { DisplaysCovert { org: root } }
        }
        Loader {
            anchors.fill: parent
            active: root.open && !Theme.icons && !Theme.ice
            sourceComponent: Component { DisplaysReplika { org: root } }
        }
        Loader {
            anchors.fill: parent
            active: root.open && Theme.ice
            sourceComponent: Component { DisplaysBartmoss { org: root } }
        }

        // ---------------------------------------------------------------- keep it?
        Rectangle {
            visible: root.confirm > 0
            anchors.centerIn: parent
            width: 420
            height: 110
            color: Theme.icons ? Qt.alpha(Theme.bg, 0.92) : Theme.bg
            border.width: 2
            border.color: Theme.icons || Theme.ice ? Theme.accent : Theme.warn
            Column {
                anchors.centerIn: parent
                spacing: 8
                BarText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "KEEP THIS LAYOUT?"
                    font.family: Theme.pixelFont
                    font.pixelSize: 24
                    color: Theme.icons ? Theme.accent : Theme.warn
                }
                BarText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "REVERTING IN " + root.confirm + " S · ENTER KEEPS"
                    color: Theme.fg
                }
            }
        }
    }
}
