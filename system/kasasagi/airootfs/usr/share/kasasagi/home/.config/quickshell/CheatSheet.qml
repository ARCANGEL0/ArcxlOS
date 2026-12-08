import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// Keybind cheat sheet (Super+F1, `qs ipc call cheatsheet toggle`): a keyboard schematic (`binds`, `rows`, `extras`),
// every bound key outlined with what it does; Tab or a click on Shift / Ctrl flips the layer, hovering a key lists its
// bindings. Written by hand from hypr/hyprland.lua: update `binds` when the binds change.
Scope {
    id: root
    property bool open: false
    // 0 Super, 1 Super+Shift, 2 Super+Ctrl
    property int layer: 0
    readonly property var layers: [["SUPER", "s"], ["SUPER + SHIFT", "ss"], ["SUPER + CTRL", "sc"]]
    readonly property color layerInk: layer === 2 ? Theme.warn : layer === 1 ? Theme.fg : Theme.cyan
    property string hovered: ""

    IpcHandler {
        target: "cheatsheet"
        function toggle(): void {
            root.open = !root.open;
        }
    }

    onOpenChanged: if (open) {
        Sound.play("click");
        layer = 0;
        hovered = "";
    }

    // key -> { s: [short, long] for Super+key, ss: for Super+Shift+key }
    readonly property var binds: ({
        "ESC": { s: ["LOCK", "Lock the screen (also Super+Ctrl+L)"] },
        // Super+Ctrl: the bar's panels, opened holding the keyboard
        "C": { ss: ["RELOAD", "Reload the Hyprland config and restart the shell"],
            sc: ["CALENDAR", "Calendar and inbox. H L a day, J K a week, Tab / Shift+Tab a month; T to the inbox: J K the messages, Enter unfolds and copies one, C clears them"] },
        "A": { s: ["PSEUDO", "Pseudotile the window"], ss: ["MARK UP", "Screenshot an area and annotate it"],
            sc: ["MIXER", "Audio mixer. Tab / Shift+Tab a slider, J K its volume, H L its device, M mute; P play / pause, , and . previous / next"] },
        "T": { sc: ["BLUETOOTH", "Bluetooth. H J K L through the devices, Enter connects / disconnects (pairs a nearby one), X forgets, O the adapter on / off"] },
        "N": { s: ["FILES", "File manager (Yazi)"], ss: ["DOLPHIN", "GUI file manager (Dolphin)"],
            sc: ["NETWORK", "Network. H L the link lamps (Enter flips one), J K down the Wi-Fi list (Enter connects or disconnects), R rescans, S settings"] },
        "B": { s: ["SPLIT →", "Next window opens to the right"],
            sc: ["BATTERY", "Battery and display. J K through the controls (corner brackets), Enter uses one, H L adjusts it"] },
        "W": { s: ["GROUP", "Group windows as tabs (Super+Alt+H J K L pulls a neighbour in, Super+S next tab)"], ss: ["UNGROUP", "Take the window out of its group"],
            sc: ["WIREGUARD", "WireGuard: the selected tunnel up / down"] },
        "X": { s: ["SCRATCH", "Show the scratchpad"], ss: ["→ SCR", "Send the window to the scratchpad"],
            sc: ["COVERT", "Covert mode on / off"] },
        "L": { s: ["FOCUS →", "Focus the window to the right"], ss: ["MOVE →", "Move the window right"], sc: ["LOCK", "Lock the screen"] },
        // no Super needed: same on both layers
        "PRINT": { s: ["SCREEN", "Screenshot of the whole monitor (no Super needed)"], ss: ["SCREEN", "Screenshot of the whole monitor (no Super needed)"] },
        "F1": { s: ["KEYS", "This key map"] },
        "TAB": { s: ["SWITCH", "Window switcher: the site plan (H J K L, Enter, / filter, X, M, ' marks)"], ss: ["PREV", "Flip to the previous window"] },
        "-": { s: ["VOL −", "Volume down"], ss: ["BRT −", "Brightness down"] },
        "+": { s: ["VOL +", "Volume up (to 150%)"], ss: ["BRT +", "Brightness up"] },
        "Q": { s: ["HACKS", "Quickhacks on the focused window (bartmoss only)"], ss: ["CLOSE", "Close the window"] },
        "E": { s: ["SPLIT", "Toggle the split direction"], ss: ["POWER", "Power menu (hold Enter to run)"] },
        "R": { s: ["RESIZE", "Resize mode: H J K L or arrows, Enter / Esc to leave"], ss: ["REC", "Start / stop a screen recording"] },
        "I": { s: ["MONITOR", "Monitoring: the instrument rack"] },
        "S": { s: ["TAB →", "Next tab in the group"], ss: ["SHOT", "Screenshot an area (copied and saved)"],
            sc: ["LOGO", "The layer's logo on a plain ground, on / off: Replika's Penrose, bartmoss's Ono-Sendai"] },
        "D": { s: ["LAUNCH", "App launcher"],
            ss: ["DISPLAYS", "Display organizer: H J K L pick a monitor, Enter lifts it (H J K L a cell of 320 px, Shift 10 px, R rotate, M / N resolution, + / - scale, Enter puts it down); A applies, Enter keeps"] },
        "F": { s: ["FULL", "Fullscreen"] },
        "H": { s: ["FOCUS ←", "Focus the window to the left"], ss: ["MOVE ←", "Move the window left"],
            sc: ["BARE", "The desktop's title block and OS stamp away / back (they switch off like an old tube)"] },
        "J": { s: ["FOCUS ↓", "Focus the window below"], ss: ["MOVE ↓", "Move the window down"] },
        "K": { s: ["FOCUS ↑", "Focus the window above"], ss: ["MOVE ↑", "Move the window up"] },
        "ENTER": { s: ["TERM", "Terminal (kitty)"] },
        "Z": { s: ["DROP", "Drop-down terminal"] },
        "V": { s: ["SPLIT ↓", "Next window opens below"], ss: ["CLIP", "Clipboard history"] },
        "M": { s: ["SIGNAL", "SIGNAL radio. J K stations, Enter tunes, T the tape (J K / Enter / H back, / search, A sort), C spectrum / transcript / cover, P pause, , . tracks"] },
        "<": { s: ["WS ←", "Previous workspace on this monitor (wraps around)"] },
        ">": { s: ["WS →", "Next workspace on this monitor (wraps around)"] },
        "P": { s: ["ICE", "Arm / disarm ICE (intrusion countermeasures: all alarms)"] },
        "SPACE": { ss: ["FLOAT", "Float / tile the window"] },
        "←": { s: ["FOCUS", "Focus by arrow"], ss: ["MOVE", "Move the window by arrow"] },
        "↓": { s: ["FOCUS", "Focus by arrow"], ss: ["MOVE", "Move the window by arrow"] },
        "↑": { s: ["FOCUS", "Focus by arrow"], ss: ["MOVE", "Move the window by arrow"] },
        "→": { s: ["FOCUS", "Focus by arrow"], ss: ["MOVE", "Move the window by arrow"] }
    })
    // the number row: 0 is the tenth workspace
    function bindOf(k) {
        if (/^[0-9]$/.test(k)) {
            const n = k === "0" ? 10 : Number(k);
            return { s: ["WS " + n, "Go to workspace " + n], ss: ["→ " + n, "Send the window to workspace " + n] };
        }
        return binds[k] ?? null;
    }

    // rows of [label, width in key units]
    readonly property var rows: [
        [["ESC", 1.25], ["F1", 1], ["", 0.5], ["PRINT", 1.25]],
        [["1", 1], ["2", 1], ["3", 1], ["4", 1], ["5", 1], ["6", 1], ["7", 1], ["8", 1], ["9", 1], ["0", 1], ["-", 1], ["+", 1]],
        [["TAB", 1.5], ["Q", 1], ["W", 1], ["E", 1], ["R", 1], ["T", 1], ["Y", 1], ["U", 1], ["I", 1], ["O", 1], ["P", 1]],
        [["CAPS", 1.75], ["A", 1], ["S", 1], ["D", 1], ["F", 1], ["G", 1], ["H", 1], ["J", 1], ["K", 1], ["L", 1], ["ENTER", 1.75]],
        [["SHIFT", 2.25], ["Z", 1], ["X", 1], ["C", 1], ["V", 1], ["B", 1], ["N", 1], ["M", 1], ["<", 1], [">", 1], ["", 0.5], ["↑", 1]],
        [["CTRL", 1.25], ["SUPER", 1.25], ["ALT", 1.25], ["SPACE", 4.5], ["", 2.5], ["←", 1], ["↓", 1], ["→", 1]]
    ]
    // binds off the keyboard, shown when nothing is hovered
    readonly property var extras: [
        ["PRINT", "Screenshot of the whole monitor"],
        ["VOL ± / MUTE", "Volume (up to 150%), mute; mic mute"],
        ["BRIGHT ±", "Brightness"],
        ["PLAY / NEXT / PREV", "Media keys"],
        ["SUPER + DRAG", "Move a window (Alt works too)"],
        ["SUPER + R-DRAG", "Resize a window"],
        ["SUPER + WHEEL", "Resize: width (Shift: height)"]
    ]

    Overlay {
        screen: Theme.focusedScreen
        visible: root.open
        layerName: "qs-cheatsheet"
        color: Qt.rgba(0, 0, 0, 0.72)

        // keys via a focused item, not Shortcuts: Qt 6.12 crashes tearing those down
        Item {
            id: keyCatcher
            focus: true
            Keys.onPressed: e => {
                if (e.key === Qt.Key_Escape && root.open) {
                    root.open = false;
                    e.accepted = true;
                } else if (e.key === Qt.Key_Tab || e.key === Qt.Key_Backtab) {
                    const back = e.key === Qt.Key_Backtab || e.modifiers & Qt.ShiftModifier;
                    root.layer = (root.layer + (back ? 2 : 1)) % 3;
                    Sound.play("tick");
                    e.accepted = true;
                }
            }
            Connections {
                target: root
                function onOpenChanged() {
                    if (root.open)
                        Qt.callLater(() => keyCatcher.forceActiveFocus());
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            onClicked: root.open = false
        }

        Item {
            id: win
            anchors.centerIn: parent
            readonly property int unit: 50
            readonly property int gap: 5
            width: board.width + detail.width + 22 * 2 + 24
            height: 28 + 20 + board.height + 20 + 34
            MouseArea {
                anchors.fill: parent
            }

            // a window: the frame lit, the shadow in the frame's resting colour
            HatchShadow { color: Theme.frame }
            CarbonBg {
                visible: Theme.icons
                anchors.fill: parent
                shards: true
            }
            ChamferFrame {
                id: frame
                anchors.fill: parent
                cut: 0
                fill: Theme.icons ? "transparent" : Theme.bg
                strokeWidth: 0
            }
            WindowFrame { anchors.fill: parent }

            Rectangle {
                x: 2
                y: 2
                width: parent.width - 4
                height: 26
                // no band: the title as text, TITLE > (covert keeps its dark band)
                color: Theme.icons ? Theme.frame : "transparent"

                TitlePill {
                    id: sheetTitle
                    boxed: false
                    textColor: Theme.icons ? Theme.bandTitle : Theme.fg
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: "KEY MAP"
                }
                WindowChevron {
                    visible: !Theme.icons
                    anchors.left: sheetTitle.right
                    anchors.leftMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                }
                Row {
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4
                    Repeater {
                        model: root.layers
                        Rectangle {
                            required property var modelData
                            required property int index
                            readonly property bool chosen: root.layer === index
                            width: layerText.implicitWidth + 14
                            height: 18
                            color: chosen ? (Theme.icons ? Theme.bandFg : Theme.fg) : "transparent"
                            border.width: 1
                            border.color: Theme.icons ? Theme.bandFg : chosen ? Theme.fg : Theme.accent
                            BarText {
                                id: layerText
                                anchors.centerIn: parent
                                text: modelData[0]
                                color: Theme.icons ? (parent.chosen ? Theme.bandInk : Theme.bandFg) : parent.chosen ? Theme.bg : Theme.accent
                                font.pixelSize: Theme.fontSize - 4
                                font.letterSpacing: 1
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.layer = index
                            }
                        }
                    }
                }
            }

            Column {
                id: board
                x: 22
                y: 28 + 20
                spacing: win.gap
                Repeater {
                    model: root.rows
                    Row {
                        required property var modelData
                        required property int index
                        spacing: win.gap
                        bottomPadding: index === 0 ? 8 : 0
                        Repeater {
                            model: modelData
                            Key {
                                required property var modelData
                                label: modelData[0]
                                units: modelData[1]
                            }
                        }
                    }
                }
            }

            Rectangle {
                id: detail
                x: board.x + board.width + 24
                y: board.y
                width: 290
                height: board.height
                color: "#0c0c0c"
                border.width: 1
                border.color: Theme.border

                readonly property var b: root.hovered ? root.bindOf(root.hovered) : null

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 10

                    RowLayout {
                        visible: root.hovered !== ""
                        spacing: 10
                        Rectangle {
                            implicitWidth: Math.max(40, hoverCap.implicitWidth + 16)
                            implicitHeight: 36
                            color: Theme.dim
                            border.width: 1
                            border.color: Theme.fg
                            BarText {
                                id: hoverCap
                                anchors.centerIn: parent
                                text: root.hovered
                                color: Theme.fg
                                font.pixelSize: Theme.fontSize + 2
                            }
                        }
                        BarText {
                            text: detail.b ? "" : "NOT BOUND"
                            color: Theme.border
                            font.pixelSize: Theme.fontSize - 3
                            font.letterSpacing: 1
                        }
                    }
                    Repeater {
                        model: root.hovered && detail.b ? [["SUPER", detail.b.s, Theme.cyan], ["SUPER + SHIFT", detail.b.ss, Theme.fg], ["SUPER + CTRL", detail.b.sc, Theme.warn]].filter(r => r[1]) : []
                        ColumnLayout {
                            required property var modelData
                            Layout.fillWidth: true
                            spacing: 2
                            BarText {
                                text: root.hovered === "PRINT" ? "PRINT" : modelData[0] + " + " + root.hovered
                                color: modelData[2]
                                font.pixelSize: Theme.fontSize - 3
                                font.letterSpacing: 1
                            }
                            BarText {
                                Layout.fillWidth: true
                                text: modelData[1][1]
                                color: Theme.fg
                                font.family: Theme.font
                                font.capitalization: Font.MixedCase
                                font.pixelSize: Theme.fontSize - 1
                                wrapMode: Text.WordWrap
                            }
                        }
                    }

                    BarText {
                        visible: root.hovered === ""
                        text: "OFF THE KEYBOARD"
                        color: Theme.cyan
                        font.pixelSize: Theme.fontSize - 3
                        font.letterSpacing: 2
                    }
                    Repeater {
                        model: root.hovered === "" ? root.extras : []
                        ColumnLayout {
                            required property var modelData
                            Layout.fillWidth: true
                            spacing: 0
                            BarText {
                                text: modelData[0]
                                color: Theme.fg
                                font.pixelSize: Theme.fontSize - 3
                                font.letterSpacing: 1
                            }
                            BarText {
                                Layout.fillWidth: true
                                text: modelData[1]
                                color: Theme.muted
                                font.family: Theme.font
                                font.capitalization: Font.MixedCase
                                font.pixelSize: Theme.fontSize - 2
                                elide: Text.ElideRight
                            }
                        }
                    }
                    Item {
                        Layout.fillHeight: true
                        Layout.fillWidth: true
                        XGrid {
                            anchors.fill: parent
                            anchors.topMargin: 10
                            step: 24
                        }
                    }
                }
            }

            Row {
                anchors.left: parent.left
                anchors.leftMargin: 22
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 8
                spacing: 16
                KeyCap { key: "HOVER"; label: "DETAILS" }
                KeyCap { key: "TAB"; label: "LAYER" }
                KeyCap { key: "ESC"; label: "CLOSE" }
            }
        }
    }

    // outlined when bound on the shown layer; modifiers filled grey
    component Key: Rectangle {
        id: key
        property string label: ""
        property real units: 1
        readonly property var bind: root.bindOf(label)
        readonly property var shown: bind ? bind[root.layers[root.layer][1]] : null
        readonly property bool modifier: ["SHIFT", "SUPER", "CTRL", "ALT", "CAPS"].includes(label)
        readonly property bool held: (label === "SUPER") || (label === "SHIFT" && root.layer === 1) || (label === "CTRL" && root.layer === 2)

        width: Math.round(units * win.unit + (units - 1) * win.gap)
        height: win.unit
        visible: label !== "" || true
        color: label === "" ? "transparent" : held ? Theme.fg : modifier ? Theme.dim : "#101010"
        border.width: label === "" ? 0 : shown ? 1 : 1
        border.color: hover.hovered && label !== "" ? Theme.select : shown ? root.layerInk : Theme.dim
        opacity: label === "" ? 0 : 1

        BarText {
            x: 5
            y: 3
            text: key.label
            color: key.held ? Theme.bg : key.shown ? Theme.fg : Theme.muted
            font.pixelSize: Theme.fontSize - (key.label.length > 2 ? 4 : 2)
        }
        BarText {
            visible: !!key.shown
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 3
            x: 4
            width: parent.width - 8
            text: key.shown ? key.shown[0] : ""
            color: root.layerInk
            font.pixelSize: Theme.fontSize - 6
            font.letterSpacing: 0.5
            elide: Text.ElideRight
        }

        HoverHandler {
            id: hover
            enabled: key.label !== ""
            onHoveredChanged: {
                if (hovered)
                    root.hovered = key.label;
                else if (root.hovered === key.label)
                    root.hovered = "";
            }
        }
        TapHandler {
            enabled: key.label === "SHIFT" || key.label === "CTRL"
            onTapped: {
                const to = key.label === "SHIFT" ? 1 : 2;
                root.layer = root.layer === to ? 0 : to;
            }
        }
    }
}
