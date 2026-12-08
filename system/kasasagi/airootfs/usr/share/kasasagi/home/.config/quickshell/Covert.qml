pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

// Covert mode (battery panel): Theme.covert switches palette, fonts and see-through panels; hypr/covert.sh
// switches Hyprland's look. It overrides bartmoss (Jack.qml) while on.
Singleton {
    id: root
    property alias on: saved.on

    SavedFlag {
        id: saved
        name: "covert"
        onToggled: Sound.cloak(on)
    }

    // on every mode change, and at start when saved as covert
    function applyHypr() {
        Quickshell.execDetached([Quickshell.env("HOME") + "/.config/hypr/covert.sh", Theme.mode]);
    }
    Connections {
        target: Theme
        function onModeChanged() { root.applyHypr(); }
    }
    // a Hyprland reload resets live settings to hyprland.lua's: put the mode's look back (Black ICE's too)
    Connections {
        target: Hyprland
        function onRawEvent(ev): void {
            if (ev.name === "configreloaded")
                reapply.restart();
        }
    }
    Timer {
        id: reapply
        interval: 400
        onTriggered: Quickshell.execDetached(["sh", "-c", '"$HOME/.config/hypr/covert.sh" "$1"; [ "$1" = bartmoss ] && "$HOME/.config/hypr/blackice.sh" on; :', "sh", Theme.mode])
    }

    IpcHandler {
        target: "covert"
        function toggle(): void {
            root.on = !root.on;
        }
    }
}
