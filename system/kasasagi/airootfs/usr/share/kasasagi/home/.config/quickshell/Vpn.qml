pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// WireGuard via NetworkManager. One tunnel up at a time: bringing one up drops the others.
// Add a tunnel: nmcli connection import type wireguard file wg0.conf
// The chosen tunnel is saved in ~/.local/state/quickshell/wireguard. No root: NM lets the user switch.
Singleton {
    id: root
    property var tunnels: []        // [{ name, active, state }]
    property string preferred: ""   // the chosen tunnel (persisted in stateFile)
    property string busy: ""        // tunnel being switched
    property bool failed: false     // the last switch failed (cleared after a while)

    readonly property var activeTunnel: tunnels.find(t => t.active) ?? null
    // active, else chosen, else first
    readonly property string selected: activeTunnel?.name ?? (tunnels.some(t => t.name === preferred) ? preferred : tunnels[0]?.name ?? "")

    readonly property string stateFile: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/quickshell/wireguard"
    FileView {
        id: store
        path: root.stateFile
        blockLoading: true
        printErrors: false
        onLoaded: root.preferred = text().trim()
    }
    function remember(name) {
        preferred = name;
        store.setText(name + "\n");
    }
    readonly property bool connecting: busy !== "" || tunnels.some(t => t.state === "activating" || t.state === "deactivating")

    function refresh() {
        if (!poll.running)
            poll.running = true;
    }

    // autoconnect follows the switch, so a tunnel survives reboots only if left on
    function setTunnel(name, up) {
        busy = name;
        failed = false;
        if (up)
            remember(name);
        const others = tunnels.filter(t => t.name !== name).map(t => t.name);
        switcher.command = ["sh", "-c", `
            name=$1; up=$2; shift 2
            if [ "$up" = up ]; then
                for o in "$@"; do
                    nmcli connection modify id "$o" connection.autoconnect no
                    nmcli -t -f NAME connection show --active | grep -qxF "$o" && nmcli connection down id "$o"
                done
                nmcli connection modify id "$name" connection.autoconnect yes
            else
                nmcli connection modify id "$name" connection.autoconnect no
            fi
            nmcli connection "$up" id "$name"`, "sh", name, up ? "up" : "down", ...others];
        switcher.running = true;
    }

    function toggle() {
        if (connecting || !selected)
            return;
        Sound.cue(activeTunnel ? "off" : "on");
        setTunnel(selected, !activeTunnel);
    }

    // remembered; if another tunnel is up, switch over
    function select(name) {
        if (connecting || name === selected)
            return;
        if (activeTunnel)
            setTunnel(name, true);
        else
            remember(name);
    }

    Process {
        id: poll
        command: ["sh", "-c", "nmcli -t -f NAME,TYPE,FILENAME connection show | awk -F: -v OFS=: '$(NF-1) == \"wireguard\" && $NF !~ /^\\/run\\// { NF--; print \"conn:\" $0 }'; nmcli -t -f NAME,TYPE,STATE connection show --active | awk -F: '$2 == \"wireguard\" { print \"active:\" $0 }'"]
        stdout: StdioCollector {
            onStreamFinished: {
                const states = {};
                const names = [];
                for (const line of text.split("\n")) {
                    if (line.startsWith("conn:"))
                        names.push(line.slice(5).replace(/:wireguard$/, "").replace(/\\:/g, ":"));
                    else if (line.startsWith("active:")) {
                        const f = line.slice(7).split(":");
                        states[f.slice(0, -2).join(":").replace(/\\:/g, ":")] = f[f.length - 1];
                    }
                }
                root.tunnels = names.map(n => ({ name: n, state: states[n] ?? "", active: states[n] === "activated" }));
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
            if (code !== 0)
                failText.restart();
            root.busy = "";
            root.refresh();
        }
    }

    Timer {
        id: failText
        interval: 150
        onTriggered: {
            const msg = switchErr.text.trim().split("\n").pop()?.replace(/^Error:\s*/, "") || "Could not switch the VPN";
            Quickshell.execDetached(["notify-send", "-u", "critical", "WireGuard", msg]);
            root.failed = true;
            failClear.restart();
        }
    }

    Timer {
        id: failClear
        interval: 20000
        onTriggered: root.failed = false
    }

    IpcHandler {
        target: "vpn"
        function toggle(): void {
            root.toggle();
        }
    }
}
