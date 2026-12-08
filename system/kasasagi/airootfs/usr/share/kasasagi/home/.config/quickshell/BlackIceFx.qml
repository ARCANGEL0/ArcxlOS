import QtQuick
import Quickshell
import Quickshell.Wayland

// The bartmoss switch transition (1150 ms): the focused screen freezes, tears, collapses to a beam, sits dead
// with a stop code and the boot splash's mark, then recovers through macroblocks (shaders/crash.frag), all
// from a capture of the real screen. `swap()` fires while the screen is dead so the recolour never shows;
// other screens black out briefly. Needs hyprland.lua's "blackice-instant" layer rule (no Hyprland animation).
// Phases (ms): freeze 0-180, collapse 180-306, dead 180-720, recover 720-1150.
Scope {
    id: root

    property bool shown: false
    property bool entering: true
    property real ms: 0
    signal swap

    // fixed for the whole run
    property var target: null

    readonly property color coverColor: entering ? "#05070f" : "#030303"
    readonly property color barA: entering ? "#5fe3f0" : "#D41900"
    readonly property color barB: entering ? "#dcec3c" : "#ffffff"
    readonly property color accent: entering ? "#5fe3f0" : "#D41900"
    // a new random roll every 32 ms
    readonly property int step: Math.floor(ms / 32)
    property bool swapped: false
    property int seed: 1
    // a fresh fault going in, the all-clear coming out
    property string stopCode: ""

    function play(on) {
        entering = on;
        target = Theme.focusedScreen;
        swapped = false;
        seed = 1 + Math.floor(Math.random() * 997);
        stopCode = on ? "0x" + Math.floor(Math.random() * 0xFFFFFFFF).toString(16).toUpperCase().padStart(8, "0") : "0x00000000";
        shown = true;
        run.restart();
    }
    function hash(a, b, c) {
        const v = Math.sin(a * 12.9898 + b * 78.233 + c * 37.719 + root.seed * 4.581) * 43758.5453;
        return v - Math.floor(v);
    }
    function rnd(a, b) {
        return hash(a + 3, b, root.step + 1);
    }
    function ease(x) {
        x = Math.max(0, Math.min(1, x));
        return 1 - Math.pow(1 - x, 3);
    }
    function phase(a, b) {
        return Math.max(0, Math.min(1, (ms - a) / (b - a)));
    }

    readonly property real total: 1150
    readonly property real freezeEnd: 180
    readonly property real deadEnd: 720
    readonly property real swapAt: 450

    readonly property bool freezing: ms < freezeEnd
    readonly property real collapse: phase(180, 243)   // vertical squeeze into the beam
    readonly property real pinch: phase(243, 270)      // the beam shrinking away
    readonly property bool dead: ms >= freezeEnd && ms < deadEnd
    readonly property bool redrop: ms >= 826 && ms < 858
    readonly property real roll: ms > 99 && ms < 149 ? 0.06 + 0.35 * ease((ms - 99) / 50) : 0
    readonly property bool blackout: (ms >= 189 && ms < 252) || redrop

    onMsChanged: if (!swapped && ms >= swapAt) {
        swapped = true;
        swap();
    }

    // letters eaten to blanks or shades, a new bite every 64 ms
    function eaten(str) {
        const bite = Math.floor(ms / 64);
        let out = "";
        for (let i = 0; i < str.length; i++) {
            const h = hash(i, bite, 21);
            out += str[i] === " " || h > 0.3 ? str[i] : h < 0.17 ? " " : h < 0.24 ? "░" : "▒";
        }
        return out;
    }

    NumberAnimation {
        id: run
        target: root
        property: "ms"
        from: 0
        to: root.total
        duration: root.total
        onFinished: root.shown = false
    }

    Variants {
        model: Quickshell.screens
        PanelWindow {
            required property var modelData
            screen: modelData
            visible: root.shown && root.target !== null && modelData !== root.target
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "qs-blackice"
            mask: Region {}
            color: "transparent"
            Rectangle {
                anchors.fill: parent
                visible: root.blackout
                color: "#000000"
            }
        }
    }

    PanelWindow {
        id: win
        screen: root.target ?? Theme.focusedScreen
        visible: root.shown
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "qs-blackice"
        mask: Region {}
        color: "transparent"

        Item {
            id: stage
            anchors.fill: parent

            // captured once, reused by every torn piece
            ScreencopyView {
                id: grab
                anchors.fill: parent
                captureSource: root.shown ? win.screen : null
                live: false
            }
            ShaderEffectSource {
                id: frozen
                sourceItem: grab
                hideSource: true
                visible: false
            }
            readonly property bool haveFrame: grab.hasContent

            Item {
                anchors.fill: parent
                visible: root.freezing && stage.haveFrame
                clip: true
                ShaderEffect {
                    y: -root.roll * stage.height
                    width: stage.width
                    height: stage.height
                    property variant source: frozen
                }
                Rectangle {
                    visible: root.roll > 0
                    y: (1 - root.roll) * stage.height
                    width: stage.width
                    height: 22
                    color: "#000000"
                }
                ShaderEffect {
                    visible: root.roll > 0
                    y: (1 - root.roll) * stage.height + 22
                    width: stage.width
                    height: stage.height
                    property variant source: frozen
                }
            }

            Repeater {
                model: 9
                Item {
                    id: slice
                    required property int index
                    readonly property real r: root.rnd(index, 1)
                    readonly property real r2: root.rnd(index, 2)
                    visible: root.freezing && stage.haveFrame && r < 0.25 + root.ms / 300
                    y: Math.floor(stage.height * root.rnd(index, 3))
                    width: stage.width
                    height: 4 + Math.floor((r2 > 0.8 ? 140 : 46) * root.rnd(index, 4))
                    clip: true
                    readonly property real shift: (r2 - 0.5) * (r2 > 0.85 ? 420 : 140)

                    ShaderEffect {
                        x: slice.shift
                        y: -slice.y
                        width: stage.width
                        height: stage.height
                        property variant source: frozen
                    }
                    ShaderEffect {
                        x: slice.shift + (slice.r > 0.5 ? 9 : -9)
                        y: -slice.y
                        width: stage.width
                        height: stage.height
                        opacity: 0.45
                        property variant source: frozen
                    }
                    Rectangle {
                        width: parent.width
                        height: 1
                        color: slice.index % 2 ? root.barA : root.barB
                        opacity: 0.8
                    }
                    Rectangle {
                        y: parent.height - 1
                        width: parent.width
                        height: 1
                        color: slice.index % 2 ? root.barB : root.barA
                        opacity: 0.5
                    }
                }
            }

            Rectangle {
                anchors.fill: parent
                visible: root.dead || root.redrop
                color: root.coverColor
            }

            Item {
                id: beam
                visible: root.ms >= 180 && root.ms < 306
                readonly property real hgt: Math.max(2, stage.height * (1 - root.ease(root.collapse)))
                readonly property real wid: stage.width * (1 - root.ease(root.pinch)) + 3
                x: (stage.width - wid) / 2
                y: (stage.height - hgt) / 2
                width: wid
                height: hgt
                ShaderEffect {
                    anchors.fill: parent
                    visible: stage.haveFrame && root.collapse < 1
                    property variant source: frozen
                }
                Rectangle {
                    anchors.fill: parent
                    color: "#ffffff"
                    opacity: root.ms < 270 ? 0.2 + 0.8 * root.collapse : 1 - root.phase(270, 306)
                }
            }

            // the splash's right column (plymouth-replika/replika.script): copies of its images (icons/boot-*.png)
            Column {
                id: bootCol
                readonly property real kanjiH: Math.round(stage.height * 0.58)
                readonly property real colW: kanji.sourceSize.height > 0 ? Math.round(kanji.sourceSize.width * kanjiH / kanji.sourceSize.height) : 0
                visible: tag.visible && colW > 0
                x: stage.width - Math.round(stage.width * 0.045) - colW
                y: Math.round(stage.height * 0.06)
                spacing: Math.round(stage.height * 0.025)
                Image {
                    source: Qt.resolvedUrl("icons/boot-logo.png")
                    width: bootCol.colW
                    height: bootCol.colW
                    smooth: false
                }
                Image {
                    id: kanji
                    source: Qt.resolvedUrl("icons/boot-title.png")
                    width: bootCol.colW
                    height: bootCol.kanjiH
                    smooth: false
                }
            }

            Row {
                id: tag
                visible: root.ms >= 300 && root.ms < 700 && !(root.ms < 380 && root.step % 2)
                x: 48
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 44
                spacing: 24
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.stopCode
                    color: "#c8ccd0"
                    opacity: 0.85
                    // Unscii 16, the splash's font: crisp at multiples of 16 px
                    font.family: "unscii"
                    font.styleName: "16"
                    font.pixelSize: 32
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.eaten(root.entering ? "NORMALBETRIEB UNTERBROCHEN" : "NORMALBETRIEB WIEDERHERGESTELLT")
                    color: "#c8ccd0"
                    opacity: 0.85
                    font.family: "unscii"
                    font.styleName: "16"
                    font.pixelSize: 32
                }
            }

            Repeater {
                model: 4
                Item {
                    id: stale
                    required property int index
                    visible: root.ms > 745 && root.ms < 817 && stage.haveFrame && root.rnd(index + 40, 1) > 0.35
                    y: Math.floor(stage.height * root.rnd(index + 40, 2))
                    width: stage.width
                    height: 6 + Math.floor(60 * root.rnd(index + 40, 3))
                    clip: true
                    ShaderEffect {
                        x: (root.rnd(stale.index + 40, 4) - 0.5) * 260
                        y: -stale.y - (root.rnd(stale.index + 40, 5) - 0.5) * 200
                        width: stage.width
                        height: stage.height
                        property variant source: frozen
                    }
                }
            }

            // ~24 px cells cut from the frozen frame
            ShaderEffect {
                anchors.fill: parent
                visible: root.shown
                property variant source: frozen
                readonly property vector2d grid: Qt.vector2d(80, Math.max(1, Math.round(80 * stage.height / Math.max(1, stage.width))))
                readonly property real ms: root.ms
                readonly property real step: root.step
                readonly property real seed: root.seed
                readonly property real freezeEnd: root.freezeEnd
                readonly property real staticFrom: 270
                readonly property real deadEnd: root.deadEnd
                readonly property real recoverSpan: 360
                readonly property real end: root.total - 35
                readonly property real redrop: root.redrop ? 1 : 0
                readonly property real haveFrame: stage.haveFrame ? 1 : 0
                readonly property color cover: root.coverColor
                readonly property color accent: root.accent
                fragmentShader: Qt.resolvedUrl("shaders/crash.frag.qsb")
            }
        }
    }
}
