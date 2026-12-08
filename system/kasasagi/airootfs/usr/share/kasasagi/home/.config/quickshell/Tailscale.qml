pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Tailscale state from `tailscale status --json`. Your user is the tailscale operator, so no root.
Singleton {
    id: root
    property bool running: false
    property bool installed: true
    property string busy: ""        // "up", "down" or "exit"
    property string ip: ""
    property int online: 0          // peers currently online
    property var exitNodes: []      // [{ id, name, online, active }]

    readonly property var exitNode: exitNodes.find(n => n.active) ?? null
    readonly property bool connecting: busy !== ""

    function refresh() {
        poll.running = true;
    }

    function run(kind, args) {
        busy = kind;
        runner.command = ["tailscale"].concat(args);
        runner.running = true;
    }

    function toggle() {
        if (!connecting)
            run(running ? "down" : "up", [running ? "down" : "up"]);
    }

    function setExit(node) {
        if (!connecting)
            run("exit", ["set", "--exit-node=" + (node && !node.active ? node.id : "")]);
    }

    Process {
        id: poll
        command: ["tailscale", "status", "--json"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text);
                    root.running = d.BackendState === "Running";
                    root.ip = d.Self?.TailscaleIPs?.[0] ?? "";
                    const peers = Object.values(d.Peer ?? {});
                    root.online = peers.filter(p => p.Online).length;
                    root.exitNodes = peers.filter(p => p.ExitNodeOption || p.ExitNode).map(p => ({
                        id: p.TailscaleIPs[0],
                        name: p.HostName,
                        online: p.Online,
                        active: !!p.ExitNode
                    }));
                } catch (e) {
                    root.running = false;
                    root.ip = "";
                    root.online = 0;
                    root.exitNodes = [];
                }
            }
        }
        onExited: code => root.installed = code !== 127
    }

    Timer {
        // no event stream to follow: 1 s while connecting, else 30 s
        interval: root.connecting ? 1000 : 30000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }

    Process {
        id: runner
        onExited: {
            root.busy = "";
            root.refresh();
        }
    }
}
