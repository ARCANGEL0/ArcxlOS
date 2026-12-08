import QtQuick
import Quickshell.Io
import Quickshell

// Dot-grid spectrum scope, drawn by shaders/scope.frag. Runs its own cava (36 bands) only while `active`.
ShaderEffect {
    id: root
    property bool active: false

    readonly property int bands: 36          // cava-media.conf bars
    property var amp: new Array(bands).fill(0)
    property var peaks: new Array(bands).fill(0)
    property string lastLine: ""
    // decay runs on `tick`, not on cava's output: in silence cava repeats one zero line or stops writing, and the
    // release froze mid-fall
    property var target: new Array(bands).fill(0)
    property double lastFrame: 0

    implicitWidth: 270
    implicitHeight: 72
    fragmentShader: Qt.resolvedUrl("shaders/scope.frag.qsb")

    onActiveChanged: if (!active) {
        amp = new Array(bands).fill(0);
        peaks = new Array(bands).fill(0);
        target = new Array(bands).fill(0);
        lastLine = "";
    }

    Process {
        running: root.active
        command: ["setpriv", "--pdeathsig", "TERM", "cava", "-p", Quickshell.env("HOME") + "/.config/quickshell/cava-media.conf"]
        stdout: SplitParser {
            onRead: data => {
                root.lastFrame = Date.now();
                if (data === root.lastLine)
                    return;
                root.lastLine = data;
                const lv = data.split(";").filter(s => s.length).map(n => Math.min(1, Number(n) / 100));
                if (lv.length === root.bands)
                    root.target = lv;
            }
        }
    }

    // fast attack, slow release; 20 fps like cava-media.conf
    Timer {
        id: tick
        interval: 50
        repeat: true
        running: root.active
        onTriggered: {
            // cava went quiet (sink suspended): treat as silence
            if (Date.now() - root.lastFrame > 250 && root.target.some(v => v > 0))
                root.target = new Array(root.bands).fill(0);
            const lv = root.target, a = root.amp.slice(), p = root.peaks.slice();
            let moving = false;
            for (let i = 0; i < root.bands; i++) {
                a[i] = lv[i] > a[i] ? lv[i] : a[i] * 0.78 + lv[i] * 0.22;
                if (a[i] < 0.002)
                    a[i] = 0;
                p[i] = Math.max(a[i], p[i] - 0.035);
                if (a[i] > 0 || p[i] > 0)
                    moving = true;
            }
            // settled at zero: skip the redraw
            if (!moving && !root.amp.some(v => v > 0) && !root.peaks.some(v => v > 0))
                return;
            root.amp = a;
            root.peaks = p;
        }
    }

    // 4 bands per vec4
    function quad(arr, i) {
        return Qt.vector4d(arr[i * 4] ?? 0, arr[i * 4 + 1] ?? 0, arr[i * 4 + 2] ?? 0, arr[i * 4 + 3] ?? 0);
    }

    property point grid: Qt.point(60, 16)
    property vector4d l0: quad(amp, 0)
    property vector4d l1: quad(amp, 1)
    property vector4d l2: quad(amp, 2)
    property vector4d l3: quad(amp, 3)
    property vector4d l4: quad(amp, 4)
    property vector4d l5: quad(amp, 5)
    property vector4d l6: quad(amp, 6)
    property vector4d l7: quad(amp, 7)
    property vector4d l8: quad(amp, 8)
    property vector4d p0: quad(peaks, 0)
    property vector4d p1: quad(peaks, 1)
    property vector4d p2: quad(peaks, 2)
    property vector4d p3: quad(peaks, 3)
    property vector4d p4: quad(peaks, 4)
    property vector4d p5: quad(peaks, 5)
    property vector4d p6: quad(peaks, 6)
    property vector4d p7: quad(peaks, 7)
    property vector4d p8: quad(peaks, 8)
    property color cLine: Theme.border
    property color cEdge: Theme.fg
    property color cCore: Theme.fg
    property color cPeak: Theme.fg
}
