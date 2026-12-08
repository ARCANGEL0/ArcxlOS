import QtQuick
import Quickshell
import Quickshell.Io

// bartmoss (Black ICE) colour mode, switched by the layer mark hidden on the display organizer's screen (Jack.qml).
// Covert overrides it.
// The shell recolours through Theme.ice; hypr/blackice.sh recolours Hyprland, kitty and KDE apps.
Scope {
    id: root

    readonly property bool on: Jack.on && !Covert.on

    // the theme follows `applied`, which flips at the transition's peak (fx.swap) so the recolour never shows
    property bool ready: false
    property bool applied: false
    Binding {
        target: Theme
        property: "ice"
        value: root.applied
    }

    BlackIceFx {
        id: fx
        onSwap: {
            if (root.applied === root.on)
                return;
            root.applied = root.on;
            root.apply();
        }
    }

    // `qs ipc call blackice glitch|enter|exit`: play the transition only, to check it
    IpcHandler {
        target: "blackice"
        function glitch(): void {
            fx.play(!root.applied);
        }
        function enter(): void {
            fx.play(true);
        }
        function exit(): void {
            fx.play(false);
        }
    }
    Component.onCompleted: {
        ready = true;
        applied = on;
        if (on)
            apply();
        else
            // off at start: undo bartmoss outside the shell if it was left on (only then, so covert's colours stay)
            Quickshell.execDetached(["sh", "-c", "[ -s \"${XDG_CACHE_HOME:-$HOME/.cache}/kitty-blackice.conf\" ] && exec \"$HOME/.config/hypr/blackice.sh\" off"]);
    }
    // the glitch belongs to magpie's two layers (Replika <-> bartmoss); covert coming or going swaps quietly, its
    // own transition covers it. Decided a tick later so Covert's change is seen whichever handler runs first.
    property double covertAt: 0
    Connections {
        target: Covert
        function onOnChanged() {
            root.covertAt = Date.now();
        }
    }
    onOnChanged: {
        if (ready)
            Qt.callLater(root.follow);
    }
    function follow() {
        if (applied === on)
            return;
        if (Covert.on || Date.now() - covertAt < 1500) {
            applied = on;
            apply();
            return;
        }
        fx.play(on);
        Sound.play(on ? "blackice" : "jackout");
    }

    function apply() {
        Quickshell.execDetached([Quickshell.env("HOME") + "/.config/hypr/blackice.sh", on ? "on" : "off"]);
    }
}
