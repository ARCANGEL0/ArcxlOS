pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// Hyprland state for the bar (workspaces, focused monitor, window counts): one hyprctl + jq pass, refreshed
// on Hyprland's events.
Singleton {
    id: root

    // name -> { name, num, focused, visible, urgent, output, windows, tiled }
    property var workspaces: ({})
    // a stable list of strings, so models don't rebuild their delegates
    property var names: []
    property string focusedOutput: ""
    // urgent until focused
    property var urgentNames: []

    function activate(name: string): void {
        Quickshell.execDetached(["hyprctl", "dispatch", "hl.dsp.focus({ workspace = " + JSON.stringify(name) + " })"]);
    }

    // the next / previous workspace on this output, wrapping (the bar's swipe)
    function stepOn(output: string, dir: int): void {
        const mine = root.names.filter(n => !output || root.workspaces[n]?.output === output);
        const at = mine.findIndex(n => root.workspaces[n]?.visible);
        if (at < 0 || mine.length < 2)
            return;
        root.activate(mine[(at + dir + mine.length) % mine.length]);
    }

    function refresh(): void {
        if (!query.running)
            query.running = true;
        else
            again = true;
    }
    property bool again: false

    Process {
        id: query
        running: true
        command: ["sh", "-c", "{ hyprctl -j workspaces; hyprctl -j monitors; hyprctl -j clients; } | jq -cs '.[0] as $w | .[1] as $m | .[2] as $c | {ws: [$w[] | select(.id > 0) | . as $x | ($m | map(select(.name == $x.monitor))[0]) as $mm | {name: .name, num: .id, focused: ($mm.focused and $mm.activeWorkspace.id == .id), visible: ($mm.activeWorkspace.id == .id), urgent: false, output: .monitor, windows: .windows, tiled: ([$c[] | select(.workspace.id == $x.id and (.floating | not))] | length)}], focused: ($m | map(select(.focused))[0].name // \"\")}'"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(text);
                    const map = {};
                    // focused or gone: no longer urgent
                    const live = r.ws.map(w => w.name);
                    root.urgentNames = root.urgentNames.filter(n => live.includes(n) && !r.ws.find(w => w.name === n)?.focused);
                    for (const w of r.ws) {
                        w.urgent = root.urgentNames.includes(w.name);
                        map[w.name] = w;
                    }
                    root.workspaces = map;
                    const sorted = r.ws.slice().sort((a, b) => a.num - b.num).map(w => w.name);
                    if (JSON.stringify(sorted) !== JSON.stringify(root.names))
                        root.names = sorted;
                    if (r.focused)
                        root.focusedOutput = r.focused;
                } catch (e) {}
            }
        }
        onExited: {
            if (root.again) {
                root.again = false;
                running = true;
            }
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(ev): void {
            // focus and title changes don't matter here
            if (/^(workspace|focusedmon|createworkspace|destroyworkspace|moveworkspace|monitor|openwindow|closewindow|movewindow|changefloatingmode)/.test(ev.name))
                debounce.restart();
            else if (ev.name === "urgent") {
                urgentLookup.address = ev.data.startsWith("0x") ? ev.data : "0x" + ev.data;
                urgentLookup.running = true;
            }
        }
    }

    Process {
        id: urgentLookup
        property string address: ""
        command: ["sh", "-c", "hyprctl -j clients | jq -r --arg a \"$1\" '.[] | select(.address == $a) | .workspace.name'", "sh", address]
        stdout: StdioCollector {
            onStreamFinished: {
                const name = text.trim();
                if (name && !name.startsWith("special") && !root.urgentNames.includes(name) && !root.workspaces[name]?.focused) {
                    root.urgentNames = [...root.urgentNames, name];
                    root.refresh();
                }
            }
        }
    }

    // a burst of events (a monitor reconnecting) becomes one query
    Timer {
        id: debounce
        interval: 40
        onTriggered: root.refresh()
    }
}
