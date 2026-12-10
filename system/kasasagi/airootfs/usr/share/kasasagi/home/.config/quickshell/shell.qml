//@ pragma IconTheme Papirus-Replika
import QtQuick
import Quickshell
import Quickshell.Io
import "axs" as AXS

// Entry point: one Bar and Backdrop per screen, plus every window and service that isn't a lazy singleton.
// Run via run.sh (restarts it on crash or Super+Shift+C).
ShellRoot {
    // no live reload: Quickshell 0.3.2 on Qt 6.12 segfaults reloading a live config (QWindow::setScreen)
    settings.watchFiles: false

    Variants {
        model: Quickshell.screens

        Backdrop {}
    }
    // Super+Ctrl+H hides the title block on every Backdrop
    FileView {
        id: backdropBare
        path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/quickshell/backdrop-bare"
        blockLoading: true
        printErrors: false
    }
    FileView {
        id: backdropAlt
        path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/quickshell/backdrop-alt"
        blockLoading: true
        printErrors: false
    }
    IpcHandler {
        target: "backdrop"
        function toggle(): void {
            backdropBare.setText(backdropBare.text().trim() === "1" ? "0\n" : "1\n");
            Sound.play("click");
        }
        // the layer's alternate wallpaper (Replika: Penrose, bartmoss: Ono-Sendai) on / off
        function alt(): void {
            backdropAlt.setText(backdropAlt.text().trim() === "1" ? "0\n" : "1\n");
            Sound.play("click");
        }
    }
    IpcHandler {
        target: "redteam-launcher"
        function toggle(): void {
            RedteamLauncher.toggle();
        }
    }
    IpcHandler {
        target: "settings"
        function open(page: string): void {
            AXS.SettingsWindow.open(page);
        }
        function toggle(): void {
            AXS.SettingsWindow.toggle();
        }
        function close(): void {
            AXS.SettingsWindow.close();
        }
    }

    Variants {
        model: Quickshell.screens

        Bar {}
    }

    // modem sounds as a VPN comes up and goes down
    Item {
        readonly property bool up: Vpn.activeTunnel !== null || Ovpn.active !== null || Tailscale.exitNode !== null
        property bool ready: false
        Component.onCompleted: ready = true
        onUpChanged: if (ready) Sound.play(up ? "jackin" : "jackout")
    }

    // login drone once per session (marker in the runtime dir, wiped at logout)
    Item {
        Component.onCompleted: Quickshell.execDetached(["sh", "-c",
            "f=\"${XDG_RUNTIME_DIR:-/tmp}/qs-login-sound\"; [ -e \"$f\" ] || { touch \"$f\"; [ \"$(cat \"${XDG_STATE_HOME:-$HOME/.local/state}/quickshell/covert\" 2>/dev/null)\" = on ] || pw-play --volume=\"$1\" \"$2\"; }",
            "sh", String(Sound.volume), Sound.dir + "drone.wav"])
    }

    // touch Privacy so the singleton starts
    Item {
        Component.onCompleted: Privacy.shardName
    }

    BatterySounds {}

    BlackIce {}

    // bound here so the saved covert state applies at start
    Binding {
        target: Theme
        property: "covert"
        value: Covert.on
    }

    // parchment: day-mode toggle, saved in state dir
    FileView {
        id: parchmentState
        path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/quickshell/parchment"
        blockLoading: true
        printErrors: false
    }
    Binding {
        target: Theme
        property: "parchment"
        value: parchmentState.text().trim() === "on"
    }
    IpcHandler {
        target: "parchment"
        function toggle(): void {
            parchmentState.setText(parchmentState.text().trim() === "on" ? "off\n" : "on\n");
            Sound.play("click");
        }
    }

    Lock {}

    Power {}

    Launcher {}

    RedteamLauncher {}

    AXS.SettingsWindow {}
    AXS.PolkitPrompt {}

    Osd {}

    NotificationPopups {}

    SharePicker {}

    Switcher {}

    Clipboard {}

    CheatSheet {}
    Quickhack {}
    Displays {}

    SshAlert {}
}
