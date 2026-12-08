pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Lucid: keeps the screen awake (each Bar holds an idle inhibitor while on). DEEP DIVE (ServerMode) keeps the
// whole system up.
Singleton {
    id: root
    property alias on: saved.on

    SavedFlag {
        id: saved
        name: "lucid"
    }

    IpcHandler {
        target: "lucid"
        function toggle(): void {
            root.on = !root.on;
        }
    }
}
