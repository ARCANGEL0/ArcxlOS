pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Paranoid mode (ICE): arms the alarms (SSH logins, mic, camera, USB, scans). Off means nothing is even
// polled. Switch in the monitoring window; `qs ipc call paranoid toggle`.
Singleton {
    id: root
    property alias on: saved.on

    SavedFlag {
        id: saved
        name: "paranoid"
        onToggled: Sound.play("ice")
    }

    IpcHandler {
        target: "paranoid"
        function toggle(): void {
            root.on = !root.on;
        }
    }
}
