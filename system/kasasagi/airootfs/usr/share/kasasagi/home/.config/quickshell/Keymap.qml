pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

// Keyboard layout, the same on every keyboard and across logins (Hyprland switches per keyboard, and new
// keyboards start on the first). The wanted index into kb_layout is saved in
// ~/.local/state/quickshell/layout-index. next(): Super+Space, the bar, `qs ipc call layout next`.
// Not named Layout: that's QtQuick.Layouts' attached property.
Singleton {
    id: root

    property string name: ""
    property int want: -1
    property int count: 2

    readonly property string stateFile: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/quickshell/layout-index"

    function next(): void {
        want = (Math.max(0, want) + 1) % count;
        save();
        apply();
    }
    function save(): void {
        store.setText(want + "\n");
    }
    FileView {
        id: store
        path: root.stateFile
        printErrors: false
    }
    function apply(): void {
        if (want >= 0)
            Quickshell.execDetached(["hyprctl", "switchxkblayout", "all", String(want)]);
    }

    // start: the layouts, the saved choice (else the main keyboard's), every keyboard onto it
    Process {
        running: true
        command: ["sh", "-c", "hyprctl getoption input:kb_layout | sed -n 's/^str: //p'; hyprctl -j devices | jq -r '.keyboards | (map(select(.main))[0] // .[0]) | \"\\(.active_layout_index)\\t\\(.active_keymap)\"'; cat \"$1\" 2>/dev/null", "sh", root.stateFile]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n");
                root.count = Math.max(1, (lines[0] ?? "").split(",").filter(s => s.trim()).length);
                const main = (lines[1] ?? "").split("\t");
                root.name = main[1] ?? "";
                const saved = parseInt(lines[2]);
                const known = !isNaN(saved) && saved >= 0 && saved < root.count;
                root.want = known ? saved : (parseInt(main[0]) || 0);
                if (!known)
                    root.save();
                root.apply();
            }
        }
    }

    // a keyboard drifted (plugged in, reload): pull it back, debounced
    Process {
        id: check
        command: ["sh", "-c", "hyprctl -j devices | jq -r '[.keyboards[].active_layout_index] | unique | join(\" \")'"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.trim() !== String(root.want))
                    root.apply();
            }
        }
    }
    Timer {
        id: settle
        interval: 300
        onTriggered: if (root.want >= 0 && !check.running) check.running = true
    }
    Connections {
        target: Hyprland
        function onRawEvent(ev): void {
            if (ev.name === "activelayout") {
                root.name = ev.data.slice(ev.data.indexOf(",") + 1);
                settle.restart();
            } else if (ev.name === "configreloaded") {
                settle.restart();
            }
        }
    }

    IpcHandler {
        target: "layout"
        function next(): void {
            root.next();
        }
    }
}
