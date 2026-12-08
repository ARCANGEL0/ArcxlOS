pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Hardware watch for paranoid mode, as WHISTLER notifications: mic recording, camera on, a new USB device,
// pings and port scans (firewall log lines: needs the journal group and the ping rule in configuration.nix).
// Mic and camera polled every 2.5 s (pw-dump, /dev/video* handles); USB from udev. cava doesn't count.
Singleton {
    id: root

    property bool mic: false
    property bool pwCam: false
    property bool v4lCam: false
    readonly property bool cam: pwCam || v4lCam
    property string shardName: ""

    // test: qs ipc call privacy shard "Name" / mic / cam / fw "<firewall log line>"
    IpcHandler {
        target: "privacy"
        function shard(name: string): void {
            root.plugged(name);
        }
        function mic(): void {
            root.warn("MIC LIVE", "An input stream just started recording.");
        }
        function cam(): void {
            root.warn("CAMERA LIVE", "A process opened the camera.");
        }
        // e.g. privacy fw "refused connection: IN=wlan0 SRC=10.0.0.9 DPT=22"
        function fw(line: string): void {
            root.firewall(line);
        }
    }

    function warn(summary, body) {
        if (!Paranoid.on)
            return;
        Quickshell.execDetached(["notify-send", "-a", "WHISTLER", "-u", "normal", summary, body]);
        Sound.play("klaxon");
    }

    function plugged(name) {
        shardName = name;
        warn("SHARD DETECTED", name + " was just plugged into the USB bus.");
    }

    onMicChanged: if (mic) warn("MIC LIVE", "An input stream just started recording.")
    // not while the lock screen's own intruder snapshot holds the camera (Intruder.qml)
    onCamChanged: if (cam && !Intruder.busy) warn("CAMERA LIVE", "A process opened the camera.")

    // paranoid off forgets what was live, so turning it on mid-call alarms at once
    Connections {
        target: Paranoid
        function onOnChanged() {
            if (!Paranoid.on) {
                root.mic = false;
                root.pwCam = false;
                root.v4lCam = false;
            }
        }
    }

    Timer {
        interval: 2500
        running: Paranoid.on
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            if (!pw.running)
                pw.running = true;
            if (!v4l.running)
                v4l.running = true;
        }
    }

    Process {
        id: pw
        command: ["pw-dump"]
        stdout: StdioCollector {
            onStreamFinished: {
                let mic = false, cam = false;
                try {
                    for (const o of JSON.parse(text)) {
                        const p = o.info?.props;
                        if (!p || o.info.state !== "running")
                            continue;
                        const cls = p["media.class"];
                        if (cls === "Stream/Input/Audio" && p["stream.capture.sink"] !== true && p["application.name"] !== "cava")
                            mic = true;
                        else if (cls === "Stream/Input/Video")
                            cam = true;
                    }
                } catch (e) {
                    return;
                }
                root.mic = mic;
                root.pwCam = cam;
            }
        }
    }

    Process {
        id: v4l
        command: ["sh", "-c", "find /proc/[0-9]*/fd -lname '/dev/video*' -print -quit 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: root.v4lCam = text.trim().length > 0
        }
    }

    // new top-level USB devices only, hubs skipped
    Process {
        id: usb
        running: true
        command: ["udevadm", "monitor", "--udev", "--property", "--subsystem-match=usb/usb_device"]
        stdout: SplitParser {
            splitMarker: "\n\n"
            onRead: data => {
                if (!/^UDEV\s+\[[^\]]*\]\s+add\s/m.test(data))
                    return;
                const field = k => (data.match(new RegExp("^" + k + "=(.*)$", "m")) ?? [])[1] ?? "";
                if (field("ID_USB_CLASS_FROM_DATABASE") === "Hub" || field("TYPE").startsWith("9/"))
                    return;
                root.plugged(field("ID_MODEL_FROM_DATABASE") || field("ID_MODEL").replace(/_/g, " ") || "USB device");
            }
        }
    }

    property var hits: ({})     // src -> { ports: { port: ms }, scanned: ms, probed: ms }
    property var pinged: ({})   // src -> ms

    function firewall(line) {
        const src = (line.match(/\bSRC=(\S+)/) ?? [])[1];
        if (!src)
            return;
        const now = Date.now();
        if (line.startsWith("ping:")) {
            if (now - (pinged[src] ?? 0) > 30000)
                warn("PING FROM " + src, "Something is probing this machine with ICMP echo.");
            pinged[src] = now;
        } else if (line.startsWith("refused connection:")) {
            const port = (line.match(/\bDPT=(\d+)/) ?? [])[1];
            if (!port)
                return;
            const h = hits[src] ?? { ports: {}, scanned: 0, probed: 0 };
            h.ports[port] = now;
            // a single refused connection looks like nc -z
            if (now - h.probed > 30000) {
                h.probed = now;
                warn("PROBE FROM " + src, "TCP connection attempt to port " + port + ".");
            }
            let n = 0;
            for (const k in h.ports) {
                if (now - h.ports[k] > 10000)
                    delete h.ports[k];
                else
                    n++;
            }
            hits[src] = h;
            if (n >= 5 && now - h.scanned > 60000) {
                h.scanned = now;
                warn("PORT SCAN FROM " + src, n + " different ports probed in the last 10 seconds.");
            }
        }
    }

    Process {
        running: true
        command: ["journalctl", "-k", "-f", "-n", "0", "-o", "cat", "--grep", "^(ping|refused connection): "]
        stdout: SplitParser {
            onRead: line => root.firewall(line)
        }
    }
}
