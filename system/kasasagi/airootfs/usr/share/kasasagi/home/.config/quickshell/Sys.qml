pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// System readings every 2 s: CPU, memory, temperature, network throughput, uptime; and host, kernel,
// NixOS build and generation (build and generation each minute, for rebuilds). From /proc and files; the
// only processes are the sensor search at start and the generation's readlink.
Singleton {
    id: root

    property real cpu: 0
    property real mem: 0
    property real temp: 0           // degrees C, 0 when no sensor was found
    property real uptime: 0         // seconds
    property string host: ""
    property string kernel: ""
    property string build: ""      // "26.11.20261111.d4f25a3"
    property string gen: ""        // the system profile's generation number
    property real down: 0           // bytes per second
    property real up: 0
    readonly property int points: 24
    property var cpuHistory: new Array(points).fill(0)
    property var memHistory: new Array(points).fill(0)
    property var downHistory: new Array(points).fill(0)
    property var upHistory: new Array(points).fill(0)

    property var lastCpu: null
    property var lastNet: null

    // caution above 60 °C, danger above 80 °C
    readonly property bool hot: temp > 60
    readonly property bool critical: temp > 80

    // averaged over three samples, so a spike doesn't count
    readonly property real cpuLoad: (cpuHistory.slice(-3).reduce((a, b) => a + b, 0)) / 3

    function rate(bytes) {
        if (bytes >= 1048576)
            return (bytes / 1048576).toFixed(1) + " MB/s";
        if (bytes >= 1024)
            return Math.round(bytes / 1024) + " KB/s";
        return Math.round(bytes) + " B/s";
    }

    function sample() {
        for (const f of [statF, memF, netF, upF])
            f.reload();
        const f = statF.text().split("\n")[0].split(/\s+/).slice(1).map(Number);
        const idle = f[3] + f[4];
        const total = f.reduce((a, b) => a + b, 0);
        if (lastCpu) {
            const dt = total - lastCpu.total;
            if (dt > 0)
                cpu = 1 - (idle - lastCpu.idle) / dt;
            cpuHistory = cpuHistory.slice(1).concat(cpu);
        }
        lastCpu = { idle: idle, total: total };

        const meminfo = memF.text().split("\n");
        const kb = name => Number((meminfo.find(l => l.startsWith(name + ":")) ?? "0 0").split(/\s+/)[1]);
        if (kb("MemTotal") > 0) {
            mem = 1 - kb("MemAvailable") / kb("MemTotal");
            memHistory = memHistory.slice(1).concat(mem);
        }

        let rx = 0, tx = 0;
        for (const l of netF.text().split("\n")) {
            const m = l.match(/^\s*([^:\s]+):\s*(\d+)(?:\s+\d+){7}\s+(\d+)/);
            if (!m || /^(lo|docker|veth|br-|virbr|incus|tailscale|wg)/.test(m[1]))
                continue;
            rx += Number(m[2]);
            tx += Number(m[3]);
        }
        const now = Date.now();
        if (lastNet && now > lastNet.t) {
            const s = (now - lastNet.t) / 1000;
            down = Math.max(0, (rx - lastNet.rx) / s);
            up = Math.max(0, (tx - lastNet.tx) / s);
            downHistory = downHistory.slice(1).concat(down);
            upHistory = upHistory.slice(1).concat(up);
        }
        lastNet = { rx: rx, tx: tx, t: now };

        uptime = Number(upF.text().split(" ")[0]) || 0;
        if (tempF.path !== "") {
            tempF.reload();
            const t = Number(tempF.text().trim());
            temp = t > 1000 ? t / 1000 : t;
        }
    }

    FileView { id: statF; path: "/proc/stat"; blockLoading: true; printErrors: false }
    FileView { id: memF; path: "/proc/meminfo"; blockLoading: true; printErrors: false }
    FileView { id: netF; path: "/proc/net/dev"; blockLoading: true; printErrors: false }
    FileView { id: upF; path: "/proc/uptime"; blockLoading: true; printErrors: false }
    // coretemp / k10temp / zenpower / cpu_thermal temp1; none, no temperature
    FileView { id: tempF; path: ""; blockLoading: true; printErrors: false }
    FileView {
        id: hostF
        path: "/proc/sys/kernel/hostname"
        blockLoading: true
        printErrors: false
        Component.onCompleted: root.host = text().trim().split(".")[0]
    }
    FileView {
        path: "/proc/sys/kernel/osrelease"
        blockLoading: true
        printErrors: false
        Component.onCompleted: root.kernel = text().trim()
    }
    // /run/current-system moves on a rebuild, so it's reopened; off NixOS the distro's version from os-release
    FileView { id: buildF; path: "/run/current-system/nixos-version"; blockLoading: true; printErrors: false }
    FileView { id: osF; path: "/etc/os-release"; blockLoading: true; printErrors: false }
    Process {
        id: genP
        command: ["readlink", "/nix/var/nix/profiles/system"]
        stdout: StdioCollector {
            onStreamFinished: root.gen = (text.match(/system-(\d+)-link/) ?? ["", ""])[1]
        }
    }
    Timer {
        interval: 60000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            buildF.reload();
            const os = osF.text();
            root.build = buildF.text().trim() || ((os.match(/^VERSION_ID="?([^"\n]*)/m) ?? os.match(/^BUILD_ID="?([^"\n]*)/m) ?? ["", ""])[1]);
            genP.running = true;
        }
    }
    Process {
        running: true
        command: ["sh", "-c", "for d in /sys/class/hwmon/hwmon*; do case $(cat $d/name 2>/dev/null) in coretemp|k10temp|zenpower|cpu_thermal) [ -r $d/temp1_input ] && { echo $d/temp1_input; exit; };; esac; done"]
        stdout: StdioCollector {
            onStreamFinished: tempF.path = text.trim()
        }
    }

    Timer {
        interval: 2000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.sample()
    }
}
