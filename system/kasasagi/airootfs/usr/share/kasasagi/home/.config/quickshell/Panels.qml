pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// IPC for the bar panels. Panels exist per bar but an IPC target takes one handler, so all of them live here and
// broadcast; only the focused screen's bar acts.
//   qs ipc call battery|network|bluetooth|audio|media|status|calendar|notifications toggle
//   qs ipc call status reveal|dismiss
//   qs ipc call media playpause|next|previous|tape
Singleton {
    id: root

    signal battery(string action)
    signal network(string action)
    signal bluetooth(string action)
    signal audio(string action)
    signal media(string action)
    signal status(string action)
    signal calendar(string action)

    // the panel opened by its keybind takes the keyboard (vim keys); DropPanel clears it on close
    property string keyed: ""
    // `qs ipc call panels key j`: a key to the open panel (scripts, testing)
    signal key(string name)

    IpcHandler {
        target: "battery"
        function toggle(): void {
            root.keyed = "battery";
            root.battery("toggle");
        }
    }
    IpcHandler {
        target: "network"
        function toggle(): void {
            root.keyed = "network";
            root.network("toggle");
        }
    }
    IpcHandler {
        target: "bluetooth"
        function toggle(): void {
            root.keyed = "bluetooth";
            root.bluetooth("toggle");
        }
    }
    IpcHandler {
        target: "audio"
        function toggle(): void {
            root.keyed = "audio";
            root.audio("toggle");
        }
    }
    IpcHandler {
        target: "media"
        function toggle(): void {
            root.keyed = "media";
            root.media("toggle");
        }
        function playpause(): void {
            root.media("playpause");
        }
        function next(): void {
            root.media("next");
        }
        function previous(): void {
            root.media("previous");
        }
        // opens the radio on the tape lists, or toggles them
        function tape(): void {
            root.media("tape");
        }
    }
    IpcHandler {
        target: "status"
        function toggle(): void {
            root.keyed = "status";
            root.status("toggle");
        }
        function reveal(): void {
            root.status("reveal");
        }
        function dismiss(): void {
            root.status("dismiss");
        }
    }
    IpcHandler {
        target: "calendar"
        function toggle(): void {
            root.keyed = "calendar";
            root.calendar("toggle");
        }
    }
    // notifications live in the calendar's panel
    IpcHandler {
        target: "notifications"
        function toggle(): void {
            root.keyed = "calendar";
            root.calendar("toggle");
        }
    }
    IpcHandler {
        target: "panels"
        function key(name: string): void {
            root.key(name);
        }
    }
}
