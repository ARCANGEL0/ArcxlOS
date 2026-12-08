pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// NetworkManager events, one `nmcli monitor` for the whole shell. `changed` fires once per burst; Network,
// Vpn and Ovpn re-read their state on it instead of polling.
Singleton {
    id: root
    signal changed

    Process {
        id: monitor
        running: true
        // --pdeathsig: dies with the shell, even on SIGKILL
        command: ["setpriv", "--pdeathsig", "TERM", "nmcli", "monitor"]
        stdout: SplitParser {
            onRead: settle.restart()
        }
        onExited: rewatch.restart()
    }
    Timer {
        id: rewatch
        interval: 5000
        onTriggered: monitor.running = true
    }
    Timer {
        id: settle
        interval: 400
        onTriggered: root.changed()
    }
}
