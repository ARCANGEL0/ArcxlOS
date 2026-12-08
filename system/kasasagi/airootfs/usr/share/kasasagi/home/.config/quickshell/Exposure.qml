pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Network watch, every 15 s while paranoid mode is on or a tunnel is up (the hardware side is Privacy.qml):
//   - a new port listening beyond loopback (ports open when it arms count as known)
//   - a device new to this network, from the neighbour table (no scan); known ones per gateway MAC in
//     ~/.local/state/quickshell/known-devices.json
//   - always while a full tunnel is up: DNS going around the VPN (the bar shows DNS LEAK)
// Alerts come as WHISTLER notifications.
Singleton {
    id: root

    property bool leak: false
    readonly property bool tunnelUp: Vpn.activeTunnel !== null || Tailscale.exitNode !== null || Ovpn.fullTunnel

    property var listening: ({})   // "tcp 0.0.0.0:8000" -> true, as of the last look
    property bool primed: false    // the first look after paranoid mode came on only learns
    property var known: ({})       // gateway MAC -> { device MAC: true }

    // test: qs ipc call exposure port "tcp 0.0.0.0:8000 (python3)" / device "192.168.1.9 aa:bb:cc:dd:ee:ff"
    IpcHandler {
        target: "exposure"
        function port(what: string): void {
            Privacy.warn("PORT OPEN", what + " is listening beyond this machine.");
        }
        function device(what: string): void {
            Privacy.warn(Theme.ice ? "UNKNOWN NODE" : "NEW DEVICE", what + " is new on this network.");
        }
    }

    Connections {
        target: Paranoid
        function onOnChanged() {
            root.primed = false;
            root.listening = {};
        }
    }

    Timer {
        interval: 15000
        running: Paranoid.on || root.tunnelUp
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!look.running) look.running = true
    }
    onTunnelUpChanged: if (!tunnelUp) leak = false

    Process {
        id: look
        command: ["sh", "-c",
            "echo @@listen; ss -Hltnp 2>/dev/null; " +
            "echo @@route; ip -4 route show default 2>/dev/null | grep ' via ' | head -1; " +
            "echo @@neigh; dev=$(ip -4 route show default 2>/dev/null | awk '/ via / { for (i = 1; i < NF; i++) if ($i == \"dev\") { print $(i + 1); exit } }'); " +
            "[ -n \"$dev\" ] && ip -4 neigh show dev \"$dev\" 2>/dev/null; " +
            "echo @@dns; resolvectl status 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                const part = name => (text.split("@@" + name + "\n")[1] ?? "").split("\n@@")[0];
                if (Paranoid.on) {
                    root.ports(part("listen"));
                    root.devices(part("route"), part("neigh"));
                }
                root.dns(part("dns"));
            }
        }
    }

    // parses ss: "LISTEN 0 5 0.0.0.0:8000 0.0.0.0:* users:(("python3",pid=1,fd=3))"
    function ports(out) {
        const now = {};
        for (const line of out.split("\n")) {
            const f = line.trim().split(/\s+/);
            if (f.length < 4)
                continue;
            const local = f[3];
            if (/^(127\.|\[::1\]|::1:|\[::ffff:127\.)/.test(local) || local.includes("%lo:"))
                continue;
            const proc = (line.match(/users:\(\("([^"]+)"/) ?? [])[1];
            now["tcp " + local] = proc ?? "";
        }
        if (primed)
            for (const k of Object.keys(now))
                if (!(k in listening))
                    Privacy.warn("PORT OPEN", k + (now[k] ? " (" + now[k] + ")" : "") + " is listening beyond this machine.");
        listening = now;
        primed = true;
    }

    function devices(route, neigh) {
        const gw = (route.match(/ via (\S+)/) ?? [])[1];
        const rows = neigh.split("\n").map(l => l.trim().split(/\s+/)).filter(f => f.length >= 4 && f[1] === "lladdr"
            && !/FAILED|INCOMPLETE/.test(f.join(" ")));
        const gwMac = rows.find(f => f[0] === gw)?.[2];
        if (!gwMac)
            return;
        const first = !(gwMac in known);
        const seen = Object.assign({}, known[gwMac] ?? {});
        let changed = first;
        for (const f of rows) {
            if (seen[f[2]])
                continue;
            seen[f[2]] = true;
            changed = true;
            if (!first)
                Privacy.warn(Theme.ice ? "UNKNOWN NODE" : "NEW DEVICE", f[0] + " (" + f[2] + ") is new on this network.");
        }
        if (changed) {
            const k = Object.assign({}, known);
            k[gwMac] = seen;
            known = k;
            store.setText(JSON.stringify(known));
        }
    }

    // parses resolvectl: "Link 2 (enp0s31f6)" blocks with "Default Route: yes" and "DNS Servers: ..."
    function dns(out) {
        if (!tunnelUp) {
            leak = false;
            return;
        }
        const tunnelName = Vpn.activeTunnel?.name ?? "";
        const isTunnel = n => /^(wg|tun|tailscale)/.test(n) || (tunnelName && n === tunnelName);
        let bare = "";
        for (const block of out.split(/\n(?=Link \d+ \()/)) {
            const name = (block.match(/^Link \d+ \(([^)]+)\)/) ?? [])[1];
            if (!name || isTunnel(name))
                continue;
            if (/Default Route: yes/.test(block) && /DNS Servers: \S/.test(block))
                bare = name;
        }
        const was = leak;
        leak = bare !== "";
        if (leak && !was) {
            Quickshell.execDetached(["notify-send", "-a", "WHISTLER", "-u", "critical", "DNS LEAK",
                "The VPN is up, but " + bare + " still takes DNS queries outside the tunnel."]);
            Sound.play("klaxon");
        }
    }

    FileView {
        id: store
        path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/quickshell/known-devices.json"
        blockLoading: true
        printErrors: false
    }
    Component.onCompleted: {
        try {
            known = JSON.parse(store.text() || "{}");
        } catch (e) {
            known = {};
        }
    }
}
