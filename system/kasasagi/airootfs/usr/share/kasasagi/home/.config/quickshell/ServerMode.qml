pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// DEEP DIVE (`qs ipc call servermode toggle`, battery panel): no suspend from idle, lid or sleep key; locking
// and screen-off still happen. A systemd-inhibit helper holds it and drops a marker the idle suspend checks.
Singleton {
    id: root
    property alias on: saved.on

    SavedFlag {
        id: saved
        name: "servermode"
    }

    readonly property string marker: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/qs-server-mode"

    // the helper is tied to this Quickshell with --pdeathsig: a crashed shell doesn't take its children along,
    // and a respawn never leaves an old inhibitor blocking the lid
    Process {
        running: root.on
        command: ["systemd-inhibit", "--what=sleep:handle-lid-switch", "--who=quickshell", "--why=Server mode", "--mode=block",
            "sh", "-c", "trap 'rm -f \"$1\"; kill $p 2>/dev/null' EXIT; trap exit TERM INT HUP; touch \"$1\"; "
            + "qs=$(ps -o ppid= -p $PPID); tail --pid=$qs -f /dev/null & p=$!; wait", "sh", root.marker]
    }

    IpcHandler {
        target: "servermode"
        function toggle(): void {
            root.on = !root.on;
        }
    }
}
