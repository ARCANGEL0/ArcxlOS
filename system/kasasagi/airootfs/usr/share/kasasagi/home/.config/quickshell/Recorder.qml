pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Recording state for the bar's red dot. hypr/record.sh reports `qs ipc call recorder started|stopped`; a check
// at start catches one already running.
Singleton {
    id: root

    property bool recording: false
    property real startedAt: 0
    property int elapsed: 0   // seconds

    function stop(): void {
        Quickshell.execDetached([Quickshell.env("HOME") + "/.config/hypr/record.sh"]);
    }

    IpcHandler {
        target: "recorder"
        function started(): void {
            root.startedAt = Date.now();
            root.elapsed = 0;
            root.recording = true;
        }
        function stopped(): void {
            root.recording = false;
        }
    }

    Process {
        running: true
        command: ["pgrep", "-x", "wf-recorder"]
        onExited: code => {
            if (code === 0 && !root.recording) {
                root.startedAt = Date.now();
                root.recording = true;
            }
        }
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.recording
        onTriggered: root.elapsed = Math.floor((Date.now() - root.startedAt) / 1000)
    }
}
