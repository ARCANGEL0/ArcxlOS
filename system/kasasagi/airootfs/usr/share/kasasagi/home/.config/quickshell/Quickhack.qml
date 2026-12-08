import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// bartmoss quickhacks (Super+Q, `qs ipc call quickhack toggle`): actions on the focused window (close, kill,
// mute, float, fullscreen, scratchpad), each costing RAM cells that refill every 2 s. Add one in `hacks`.
// J / K or the number picks, Enter runs.
Scope {
    id: root
    property bool open: false
    property int sel: 0
    // kept between uses
    property int ram: 8
    readonly property int ramMax: 8
    // read on open: { address, cls, title, pid }
    property var target: null
    // 0 .. 1
    property real upload: 0
    property int running: -1

    readonly property var hacks: [
        { name: "CLOSE", note: "Close the window", cost: 2 },
        { name: "KILL PROCESS", note: "Kill its process outright (SIGKILL)", cost: 5 },
        { name: "MUTE AUDIO", note: "Mute / unmute what it plays", cost: 2 },
        { name: "FLOAT", note: "Float / tile it", cost: 1 },
        { name: "FULLSCREEN", note: "Fullscreen / back", cost: 1 },
        { name: "STASH", note: "Send it to the scratchpad", cost: 1 }
    ]

    IpcHandler {
        target: "quickhack"
        function toggle(): void {
            if (!Theme.ice)
                return;
            if (root.open)
                root.open = false;
            else
                probe.running = true;
        }
    }

    Process {
        id: probe
        command: ["hyprctl", "-j", "activewindow"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const w = JSON.parse(text);
                    if (!w || !w.address)
                        return;
                    root.target = { address: w.address, cls: (w.class || "?").toUpperCase(), title: w.title || "", pid: w.pid };
                    root.sel = 0;
                    root.upload = 0;
                    root.running = -1;
                    root.open = true;
                    Sound.play("click");
                } catch (e) {}
            }
        }
    }

    Timer {
        interval: 2000
        repeat: true
        running: root.ram < root.ramMax
        onTriggered: root.ram = Math.min(root.ramMax, root.ram + 1)
    }

    function hypr(dsp: string): void {
        Quickshell.execDetached(["hyprctl", "dispatch", "hl.dsp." + dsp]);
    }
    function fire(i: int): void {
        const t = target, a = "address:" + t.address;
        if (i === 0)
            hypr("window.close({ window = \"" + a + "\" })");
        else if (i === 1)
            Quickshell.execDetached(["kill", "-KILL", String(t.pid)]);
        else if (i === 2)
            Quickshell.execDetached(["sh", "-c", "pactl -f json list sink-inputs | jq -r --arg p \"$1\" '.[] | select(.properties[\"application.process.id\"] == $p) | .index' | xargs -r -I{} pactl set-sink-input-mute {} toggle", "sh", String(t.pid)]);
        else if (i === 3)
            hypr("window.float({ action = \"toggle\", window = \"" + a + "\" })");
        else if (i === 4)
            hypr("window.fullscreen()");
        else if (i === 5)
            hypr("window.move({ workspace = \"special:scratch\", follow = false, window = \"" + a + "\" })");
    }
    function start(i: int): void {
        if (running >= 0 || !target)
            return;
        sel = i;
        running = i;
        const short = ram < hacks[i].cost;
        ram = Math.max(0, ram - hacks[i].cost);
        uploadAnim.duration = short ? 900 : 300;
        Sound.play("plug");
        uploadAnim.restart();
    }
    NumberAnimation {
        id: uploadAnim
        target: root
        property: "upload"
        from: 0
        to: 1
        onFinished: {
            const i = root.running;
            root.open = false;
            root.running = -1;
            root.fire(i);
        }
    }

    Overlay {
        screen: Theme.focusedScreen
        visible: root.open
        layerName: "qs-quickhack"
        color: "transparent"

        Item {
            id: keys
            focus: true
            Keys.onPressed: e => {
                if (root.running >= 0)
                    return;
                if (e.key === Qt.Key_Escape)
                    root.open = false;
                else if (e.key === Qt.Key_J || e.key === Qt.Key_Down || e.key === Qt.Key_Tab)
                    root.sel = (root.sel + 1) % root.hacks.length;
                else if (e.key === Qt.Key_K || e.key === Qt.Key_Up || e.key === Qt.Key_Backtab)
                    root.sel = (root.sel + root.hacks.length - 1) % root.hacks.length;
                else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter)
                    root.start(root.sel);
                else if (e.key >= Qt.Key_1 && e.key < Qt.Key_1 + root.hacks.length)
                    root.start(e.key - Qt.Key_1);
                else
                    return;
                if (e.key !== Qt.Key_Escape && root.running < 0)
                    Sound.play("tick");
                e.accepted = true;
            }
            Connections {
                target: root
                function onOpenChanged() {
                    if (root.open)
                        Qt.callLater(() => keys.forceActiveFocus());
                }
            }
        }
        MouseArea {
            anchors.fill: parent
            onClicked: if (root.running < 0)
                root.open = false
        }

        Rectangle {
            id: card
            anchors.verticalCenter: parent.verticalCenter
            x: Math.round(parent.width * 0.14)
            width: 380
            height: col.implicitHeight + 24
            color: Theme.bg
            border.width: 1
            border.color: Theme.border
            MouseArea {
                anchors.fill: parent
            }

            ColumnLayout {
                id: col
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 12
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true
                    BarText {
                        text: "QUICKHACKS"
                        font.family: Theme.pixelFont
                        color: Theme.accent
                        font.letterSpacing: 2
                    }
                    Item {
                        Layout.fillWidth: true
                    }
                    BarText {
                        text: "RAM"
                        color: Theme.muted
                        rightPadding: 4
                    }
                    Row {
                        spacing: 2
                        Repeater {
                            model: root.ramMax
                            Rectangle {
                                required property int index
                                width: 5
                                height: 11
                                color: index < root.ram ? Theme.accent : "transparent"
                                border.width: index < root.ram ? 0 : 1
                                border.color: Theme.border
                            }
                        }
                    }
                }
                BarText {
                    Layout.fillWidth: true
                    text: root.target ? "TARGET · " + root.target.cls + (root.target.title ? " · " + root.target.title : "") : ""
                    color: Theme.muted
                    font.pixelSize: Theme.fontSize - 2
                    elide: Text.ElideRight
                }
                Rectangle {
                    Layout.fillWidth: true
                    Layout.bottomMargin: 2
                    implicitHeight: 1
                    color: Theme.border
                }

                Repeater {
                    model: root.hacks
                    Rectangle {
                        id: row
                        required property var modelData
                        required property int index
                        readonly property bool chosen: root.sel === index
                        Layout.fillWidth: true
                        implicitHeight: 30
                        color: chosen ? Qt.alpha(Theme.accent, 0.14) : "transparent"
                        border.width: chosen ? 1 : 0
                        border.color: Theme.accent
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 10
                            BarText {
                                text: String(row.index + 1)
                                color: Theme.muted
                            }
                            BarText {
                                Layout.fillWidth: true
                                text: row.modelData.name
                                color: row.chosen ? Theme.fg : Theme.muted
                            }
                            Row {
                                spacing: 2
                                Repeater {
                                    model: row.modelData.cost
                                    Rectangle {
                                        width: 4
                                        height: 9
                                        color: row.modelData.cost > root.ram ? Theme.warn : Theme.accent
                                    }
                                }
                            }
                        }
                        Rectangle {
                            visible: root.running === row.index
                            anchors.bottom: parent.bottom
                            height: 2
                            width: parent.width * root.upload
                            color: Theme.accent
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.start(row.index)
                        }
                    }
                }
                BarText {
                    Layout.fillWidth: true
                    Layout.topMargin: 2
                    text: root.running >= 0 ? "UPLOADING…" : root.hacks[root.sel].note
                    color: Theme.muted
                    font.capitalization: Font.MixedCase
                    font.pixelSize: Theme.fontSize - 2
                }
            }
        }
    }
}
