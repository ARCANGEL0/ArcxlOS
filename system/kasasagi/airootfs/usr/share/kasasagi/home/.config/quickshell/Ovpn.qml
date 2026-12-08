pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// OpenVPN via NetworkManager (networkmanager-openvpn, configuration.nix). One up at a time. .ovpn files in
// the downloads folder (XDG) are offered too; picking one imports it (named after the file) and brings it up.
Singleton {
    id: root
    property var connections: []    // [{ name, active, state, full }]; full: it takes the default route (not never-default)
    property var files: []          // downloads folder *.ovpn not imported yet (paths)
    property string busy: ""        // the connection being switched
    readonly property var active: connections.find(c => c.active) ?? null
    readonly property bool fullTunnel: active !== null && active.full
    readonly property bool connecting: busy !== "" || connections.some(c => c.state === "activating" || c.state === "deactivating")
    readonly property bool installed: pluginFound
    property string address: ""     // the tun interface's address while one is up

    property bool pluginFound: false

    function refresh() {
        if (!poll.running)
            poll.running = true;
    }

    function setUp(name, up) {
        if (connecting)
            return;
        busy = name;
        const others = connections.filter(c => c.active && c.name !== name).map(c => c.name);
        switcher.command = ["sh", "-c",
            "name=$1; up=$2; shift 2; if [ \"$up\" = up ]; then for o in \"$@\"; do nmcli connection down id \"$o\"; done; fi; " +
            "nmcli connection \"$up\" id \"$name\"", "sh", name, up ? "up" : "down", ...others];
        switcher.running = true;
    }

    function toggle(name) {
        const c = connections.find(c => c.name === name);
        if (c)
            setUp(name, !c.active);
    }

    // default route only if the file asks (redirect-gateway); otherwise it stays a split tunnel, which NM
    // wouldn't do on its own
    function importFile(path) {
        if (connecting)
            return;
        const name = path.split("/").pop().replace(/\.ovpn$/i, "");
        busy = name;
        const others = connections.filter(c => c.active).map(c => c.name);
        switcher.command = ["sh", "-c",
            "f=$1; name=$2; shift 2; nmcli connection import type openvpn file \"$f\" >/dev/null || exit 1; " +
            "grep -qiE '^[[:space:]]*redirect-gateway' \"$f\" || nmcli connection modify id \"$name\" ipv4.never-default yes ipv6.never-default yes; " +
            "for o in \"$@\"; do nmcli connection down id \"$o\"; done; nmcli connection up id \"$name\"", "sh", path, name, ...others];
        switcher.running = true;
    }

    Process {
        id: poll
        command: ["sh", "-c",
            "for u in $(nmcli -t -f UUID,TYPE connection show | awk -F: '$2 == \"vpn\" { print $1 }'); do " +
            "  nmcli -g vpn.service-type connection show \"$u\" | grep -q openvpn && { n=$(nmcli -g connection.id connection show \"$u\"); " +
            "    echo \"conn:$n\"; echo \"nd:$(nmcli -g ipv4.never-default connection show \"$u\"):$n\"; }; done; " +
            "nmcli -t -f NAME,TYPE,STATE connection show --active | awk -F: '$(NF-1) == \"vpn\" { print \"active:\" $0 }'; " +
            "f=\"${XDG_CONFIG_HOME:-$HOME/.config}/user-dirs.dirs\"; [ -r \"$f\" ] && . \"$f\"; " +
            "for f in \"${XDG_DOWNLOAD_DIR:-$HOME/Downloads}\"/*.ovpn; do [ -e \"$f\" ] && echo \"file:$f\"; done; " +
            "ls /etc/NetworkManager/VPN/*openvpn* >/dev/null 2>&1 && echo plugin; " +
            "ip -4 -br addr show type tun 2>/dev/null | awk '$1 ~ /^tun/ { sub(/\\/.*/, \"\", $3); print \"tun:\" $3; exit }'"]
        stdout: StdioCollector {
            onStreamFinished: {
                const names = [], states = {}, files = [], split = {};
                let plugin = false, tun = "";
                for (const line of text.split("\n")) {
                    if (line.startsWith("conn:"))
                        names.push(line.slice(5));
                    else if (line.startsWith("nd:")) {
                        const r = line.slice(3), i = r.indexOf(":");
                        split[r.slice(i + 1)] = r.slice(0, i) === "yes";
                    } else if (line.startsWith("active:")) {
                        const f = line.slice(7).split(":");
                        states[f.slice(0, -2).join(":").replace(/\\:/g, ":")] = f[f.length - 1];
                    } else if (line.startsWith("file:"))
                        files.push(line.slice(5));
                    else if (line === "plugin")
                        plugin = true;
                    else if (line.startsWith("tun:"))
                        tun = line.slice(4);
                }
                root.connections = names.map(n => ({ name: n, state: states[n] ?? "", active: states[n] === "activated", full: split[n] === false }));
                root.files = files.filter(f => !names.includes(f.split("/").pop().replace(/\.ovpn$/i, "")));
                root.pluginFound = plugin;
                root.address = root.connections.some(c => c.active) ? tun : "";
            }
        }
    }

    // re-read on NM events; every 1 s while switching
    Connections {
        target: NmEvents
        function onChanged() {
            root.refresh();
        }
    }
    Timer {
        interval: 1000
        running: root.connecting
        repeat: true
        onTriggered: root.refresh()
    }
    Component.onCompleted: refresh()

    Process {
        id: switcher
        stderr: StdioCollector {
            id: switchErr
        }
        onExited: code => {
            if (code !== 0) {
                const msg = switchErr.text.trim().split("\n").pop()?.replace(/^Error:\s*/, "") || "Could not switch the VPN";
                Quickshell.execDetached(["notify-send", "-u", "critical", "OpenVPN", msg]);
            }
            root.busy = "";
            root.refresh();
        }
    }
}
