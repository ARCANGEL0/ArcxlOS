pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire

// Where the default output plays: SPK | HP | USB | BT | HDMI (OSD readout, volume headset icon). PipeWire
// doesn't expose the active port, so pactl is read at start and on sink / card / server events.
// `read` fires after every reading.
Singleton {
    id: root
    property string route: "SPK"
    signal read

    function refresh(): void {
        if (!sinks.running)
            sinks.running = true;
    }

    function classify(s) {
        const p = s.properties ?? {};
        const port = (s.active_port ?? "").toLowerCase();
        const name = (s.name ?? "").toLowerCase();
        if (name.startsWith("bluez") || p["device.api"] === "bluez5")
            return "BT";
        if (port.includes("hdmi") || name.includes("hdmi"))
            return "HDMI";
        if (port.includes("headphone") || p["device.form_factor"] === "headphone" || p["device.form_factor"] === "headset")
            return "HP";
        if (p["device.bus"] === "usb")
            return "USB";
        return "SPK";
    }
    Process {
        id: sinks
        running: true
        command: ["pactl", "-f", "json", "list", "sinks"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const want = Pipewire.defaultAudioSink?.name ?? "";
                    const s = JSON.parse(text).find(x => x.name === want);
                    if (s)
                        root.route = root.classify(s);
                } catch (e) {}
                root.read();
            }
        }
    }
    Process {
        id: events
        running: true
        // --pdeathsig: dies with the shell, even on SIGKILL
        command: ["setpriv", "--pdeathsig", "TERM", "pactl", "subscribe"]
        stdout: SplitParser {
            onRead: line => {
                if (/ on (sink|card|server) /.test(line))
                    settle.restart();
            }
        }
        onExited: rewatch.restart()
    }
    Timer {
        id: rewatch
        interval: 5000
        onTriggered: events.running = true
    }
    Timer {
        id: settle
        interval: 250
        onTriggered: root.refresh()
    }
}
