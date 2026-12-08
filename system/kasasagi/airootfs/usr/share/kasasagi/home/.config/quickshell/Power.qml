import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Power menu (Super+Shift+E, `qs ipc call power toggle`): a rotary knob over the actions and a latch.
// Turn (H / L, 1-5, wheel, click), Enter throws the latch, Enter again runs it on key release. Actions in
// `actions` below. Covert uses a menu screen instead.
Scope {
    id: power
    property bool open: false

    // de: the label shown (net: bartmoss's); danger: ends the session
    readonly property var actions: [
        { icon: 0xf033e, label: "Lock", de: "SPERREN", net: "LOCK DECK", danger: false, cmd: [Quickshell.env("HOME") + "/.config/quickshell/lock.sh"] },
        { icon: 0xf04b2, label: "Suspend", de: "RUHEZUSTAND", net: "DOWNTIME", danger: false, cmd: ["systemctl", "suspend"] },
        { icon: 0xf0343, label: "Log out", de: "ABMELDEN", net: "DELTA", danger: true, cmd: ["hyprctl", "dispatch", "hl.dsp.exit()"] },
        { icon: 0xf0709, label: "Reboot", de: "NEUSTART", net: "REBOOT DECK", danger: true, cmd: ["systemctl", "reboot"] },
        { icon: 0xf0425, label: "Shut down", de: "ABSCHALTEN", net: "FLATLINE", danger: true, cmd: ["systemctl", "poweroff"] }
    ]

    property int sel: 0

    // runs on the key's release, never while it's down: a key-up arriving during suspend woke the machine back up
    property bool latched: false
    property bool armed: false
    function press(): void {
        if (!latched) {
            latched = true;
            Sound.play("latch");
        } else {
            armed = true;
        }
    }
    function release(): void {
        if (armed) {
            armed = false;
            fire.restart();
        }
    }
    function reset(): void {
        latched = false;
        armed = false;
        fire.stop();
    }

    onOpenChanged: reset()

    function pick(i: int): void {
        if (i < 0 || i >= actions.length || i === sel)
            return;
        reset();
        sel = i;
        Sound.play("knob");
    }
    function step(d: int): void {
        pick((sel + d + actions.length) % actions.length);
    }
    // a beat after the release so the key-up is long gone
    Timer {
        id: fire
        interval: 220
        onTriggered: {
            const cmd = power.actions[power.sel].cmd;
            power.open = false;
            Quickshell.execDetached(cmd);
        }
    }

    IpcHandler {
        target: "power"
        function toggle(): void {
            power.open = !power.open;
        }
        function isOpen(): bool {
            return power.open;
        }
    }

    DropPanel {
        title: "Power"
        plate: true
        hatch: true
        open: power.open
        screen: Theme.focusedScreen
        centered: true
        dim: true
        panelWidth: 600
        panelHeight: (Theme.icons ? covertBody.implicitHeight : body.implicitHeight) + 30
        onCloseRequested: power.open = false
        hoverOpen: false
        keyboardFocus: power.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        // Enter / Space through the key handler: the action waits for the release, which a Shortcut can't see
        Item {
            id: keyCatcher
            focus: true
            Keys.onPressed: e => {
                if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) {
                    if (!e.isAutoRepeat)
                        power.press();
                    e.accepted = true;
                    return;
                }
                // 1-5 pick directly; Esc is DropPanel's
                const back = [Qt.Key_Left, Qt.Key_H, Qt.Key_Backtab, Qt.Key_Up, Qt.Key_K];
                const fwd = [Qt.Key_Right, Qt.Key_L, Qt.Key_Tab, Qt.Key_Down, Qt.Key_J];
                if (back.includes(e.key))
                    power.step(-1);
                else if (fwd.includes(e.key))
                    power.step(1);
                else if (e.key >= Qt.Key_1 && e.key <= Qt.Key_5)
                    power.pick(e.key - Qt.Key_1);
                else
                    return;
                e.accepted = true;
            }
            Keys.onReleased: e => {
                if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) && !e.isAutoRepeat) {
                    power.release();
                    e.accepted = true;
                }
            }
            Connections {
                target: power
                function onOpenChanged() {
                    if (power.open)
                        Qt.callLater(() => keyCatcher.forceActiveFocus());
                }
            }
        }

        ColumnLayout {
            id: body
            visible: !Theme.icons
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 16
            anchors.leftMargin: 24
            anchors.rightMargin: 24
            spacing: 14

            RowLayout {
                Layout.fillWidth: true
                spacing: 20

                // five positions on a 220° arc
                Item {
                    id: dial
                    Layout.alignment: Qt.AlignVCenter
                    implicitWidth: 380
                    implicitHeight: 236
                    readonly property var angles: [-110, -55, 0, 55, 110]
                    readonly property real cx: width / 2
                    readonly property real cy: 128

                    Repeater {
                        model: 23
                        Rectangle {
                            required property int index
                            readonly property real deg: -110 + index * 10
                            readonly property real a: deg * Math.PI / 180
                            x: dial.cx + Math.sin(a) * 62 - 1
                            y: dial.cy - Math.cos(a) * 62 - 2
                            width: 1
                            height: 4
                            rotation: deg
                            color: Theme.dim
                        }
                    }

                    Repeater {
                        model: power.actions
                        Item {
                            id: pos
                            required property var modelData
                            required property int index
                            readonly property real a: dial.angles[index] * Math.PI / 180
                            readonly property bool chosen: index === power.sel
                            readonly property color tone: modelData.danger ? Theme.warn : Theme.cyan
                            Rectangle {
                                x: dial.cx + Math.sin(pos.a) * 62 - 1.5
                                y: dial.cy - Math.cos(pos.a) * 62 - 6
                                width: 3
                                height: 12
                                rotation: dial.angles[pos.index]
                                color: pos.chosen ? Theme.fg : Theme.border
                            }
                            Column {
                                id: tag
                                // names grow away from the knob so they never reach the dial
                                readonly property real px: dial.cx + Math.sin(pos.a) * 96
                                x: dial.angles[pos.index] < -1 ? px - width : dial.angles[pos.index] > 1 ? px : px - width / 2
                                y: dial.cy - Math.cos(pos.a) * 92 - height / 2
                                spacing: 2
                                BarText {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: Theme.glyph(pos.modelData.icon)
                                    color: pos.chosen ? (power.latched ? Theme.accent : pos.tone) : Theme.border
                                    font.family: Theme.iconFont
                                    font.pixelSize: 22
                                }
                                BarText {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: Theme.say(pos.modelData.de, pos.modelData.label.toUpperCase(), pos.modelData.net)
                                    color: pos.chosen ? Theme.fg : Theme.muted
                                    font.pixelSize: Theme.fontSize - 3
                                    font.letterSpacing: 1
                                }
                            }
                            MouseArea {
                                x: tag.x - 6
                                y: tag.y - 4
                                width: tag.width + 12
                                height: tag.height + 8
                                cursorShape: Qt.PointingHandCursor
                                onClicked: power.pick(pos.index)
                            }
                        }
                    }

                    Rectangle {
                        x: dial.cx - 44
                        y: dial.cy - 44
                        width: 88
                        height: 88
                        radius: 44
                        color: "#141414"
                        border.width: 2
                        border.color: power.latched ? Theme.accent : Theme.border
                        rotation: dial.angles[power.sel]
                        Behavior on rotation {
                            NumberAnimation { duration: 260; easing.type: Easing.OutBack; easing.overshoot: 1.6 }
                        }
                        Repeater {
                            model: 12
                            Rectangle {
                                required property int index
                                x: 44 + Math.sin(index * Math.PI / 6) * 38 - 1
                                y: 44 - Math.cos(index * Math.PI / 6) * 38 - 3
                                width: 2
                                height: 6
                                rotation: index * 30
                                color: "#2a2a2a"
                            }
                        }
                        Rectangle {
                            anchors.centerIn: parent
                            width: 56
                            height: 56
                            radius: 28
                            color: Theme.dim
                        }
                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: 6
                            width: 6
                            height: 30
                            color: Theme.accent
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: power.step(1)
                        }
                    }
                    WheelHandler {
                        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                        onWheel: e => power.step(e.angleDelta.y > 0 ? -1 : 1)
                    }
                }

                Item {
                    id: latch
                    Layout.alignment: Qt.AlignVCenter
                    implicitWidth: 92
                    implicitHeight: 196

                    BarText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "LATCH"
                        color: power.latched ? Theme.accent : Theme.muted
                        font.pixelSize: Theme.fontSize - 3
                        font.letterSpacing: 2
                    }
                    ChamferFrame {
                        id: plate
                        y: 20
                        width: parent.width
                        height: 150
                        cut: 12
                        strokeWidth: 2
                        fill: "#0e0e0e"
                        stroke: power.latched ? Theme.accent : Theme.dim
                    }
                    BarText {
                        x: 12
                        y: plate.y + 18
                        text: "I"
                        color: power.latched ? Theme.dim : Theme.cyan
                        font.pixelSize: Theme.fontSize - 2
                    }
                    BarText {
                        x: 11
                        y: plate.y + 108
                        text: "O"
                        color: power.latched ? Theme.accent : Theme.dim
                        font.pixelSize: Theme.fontSize - 2
                    }
                    Rectangle {
                        id: slot
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: plate.y + 18
                        width: 14
                        height: 110
                        color: "#050505"
                        border.width: 1
                        border.color: "#262626"
                    }
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 40
                        height: 26
                        y: slot.y - 4 + (power.latched ? slot.height - height + 8 : 0)
                        Behavior on y {
                            NumberAnimation { duration: 90; easing.type: Easing.InQuad }
                        }
                        color: power.latched ? Theme.accent : Theme.fg
                        Column {
                            anchors.centerIn: parent
                            spacing: 3
                            Repeater {
                                model: 3
                                Rectangle {
                                    width: 24
                                    height: 2
                                    color: Qt.rgba(0, 0, 0, 0.45)
                                }
                            }
                        }
                    }
                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: plate.y + plate.height + 10
                        spacing: 5
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 8
                            height: 8
                            color: power.latched ? Theme.accent : Theme.cyan
                            opacity: power.latched ? (blink.on ? 1 : 0.25) : 1
                        }
                        BarText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: Theme.english || Theme.ice ? (power.latched ? "ARMED" : "SAFE") : power.latched ? "SCHARF" : "SICHER"
                            color: power.latched ? Theme.accent : Theme.cyan
                            font.pixelSize: Theme.fontSize - 4
                            font.letterSpacing: 1
                        }
                    }
                    MouseArea {
                        x: 0
                        y: plate.y
                        width: plate.width
                        height: plate.height
                        cursorShape: Qt.PointingHandCursor
                        onPressed: power.press()
                        onReleased: power.release()
                        onCanceled: power.armed = false
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 30
                color: power.latched ? Theme.danger : "#0b0b0b"
                border.width: 1
                border.color: power.latched ? Theme.accent : Theme.dim

                BarText {
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: Theme.say(power.actions[power.sel].de, power.actions[power.sel].label.toUpperCase(), power.actions[power.sel].net)
                    color: Theme.fg
                    font.pixelSize: Theme.fontSize
                    font.letterSpacing: 1
                }
                BarText {
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: power.latched ? "ARMED · ENTER TO EXECUTE" : "ENTER TO ARM"
                    color: power.latched ? Theme.fg : Theme.muted
                    font.pixelSize: Theme.fontSize - 2
                    font.letterSpacing: 1
                }
            }

            Row {
                spacing: 16
                KeyCap { key: "H L"; label: "TURN" }
                KeyCap { key: "ENTER"; label: power.latched ? "EXECUTE" : "ARM" }
                KeyCap { key: "ESC"; label: "CLOSE" }
            }
        }

        // covert: the menu screen: list left, detail pane right; Enter confirms, Enter again runs on release
        ColumnLayout {
            id: covertBody
            visible: Theme.icons
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 16
            anchors.leftMargin: 24
            anchors.rightMargin: 24
            spacing: 14

            readonly property var a: power.actions[power.sel]
            readonly property var notes: [
                "Locks the screen. Everything keeps running behind it.",
                "Puts the machine to sleep. Your session comes back as you left it.",
                "Ends the session. Anything unsaved in open apps is lost.",
                "Restarts the machine. Anything unsaved in open apps is lost.",
                "Turns the machine off. Anything unsaved in open apps is lost."
            ]
            function upFor(s) {
                const d = Math.floor(s / 86400), h = Math.floor(s % 86400 / 3600), m = Math.floor(s % 3600 / 60);
                return (d > 0 ? d + "d " : "") + String(h).padStart(2, "0") + "h " + String(m).padStart(2, "0") + "m";
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 24

                Column {
                    Layout.alignment: Qt.AlignTop
                    Layout.preferredWidth: 230
                    spacing: 4
                    Repeater {
                        model: power.actions
                        Item {
                            id: row
                            required property var modelData
                            required property int index
                            readonly property bool chosen: index === power.sel
                            readonly property bool confirm: chosen && power.latched
                            width: 230
                            height: 32

                            Text {
                                visible: row.chosen
                                x: -20
                                anchors.verticalCenter: parent.verticalCenter
                                text: Theme.glyph(0xf040a)
                                color: Theme.soft
                                font.family: Theme.iconFont
                                font.pixelSize: 16
                            }
                            Rectangle {
                                anchors.fill: parent
                                // a command palette's cells: outlined in the accent, the chosen one solid (covert: filled chips)
                                color: row.confirm ? Theme.caution : row.chosen ? Theme.select : rowHover.hovered ? Theme.lift
                                    : Theme.icons ? Qt.alpha(Theme.chipDeep, 0.85) : "transparent"
                                border.width: Theme.icons || row.chosen ? 0 : 1
                                border.color: Theme.accent
                                Behavior on color {
                                    ColorAnimation { duration: 120 }
                                }
                                Text {
                                    anchors.left: parent.left
                                    anchors.leftMargin: 10
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: row.confirm ? "CONFIRM " + row.modelData.label.toUpperCase() : row.modelData.label.toUpperCase()
                                    color: row.chosen ? Theme.selectFg : Theme.fg
                                    font.family: Theme.font
                                    font.pixelSize: 14
                                    font.letterSpacing: 1
                                }
                                Text {
                                    visible: row.modelData.danger
                                    anchors.right: parent.right
                                    anchors.rightMargin: 10
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "▲"
                                    color: row.chosen ? Theme.selectFg : Theme.caution
                                    font.pixelSize: 8
                                }
                            }
                            HoverHandler {
                                id: rowHover
                                cursorShape: Qt.PointingHandCursor
                            }
                            // a click on the chosen row works like Enter
                            TapHandler {
                                onPressedChanged: {
                                    if (!row.chosen)
                                        return;
                                    if (pressed)
                                        power.press();
                                    else
                                        power.release();
                                }
                                onTapped: if (!row.chosen) power.pick(row.index)
                                onCanceled: power.armed = false
                            }
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 5 * 32 + 4 * 4
                    color: Qt.alpha(Theme.chipDeep, 0.85)
                    border.width: power.latched ? 1 : 0
                    border.color: Theme.caution

                    Text {
                        id: bigIcon
                        x: 16
                        y: 14
                        text: Theme.glyph(covertBody.a.icon)
                        font.family: Theme.iconFont
                        font.pixelSize: 30
                        color: power.latched ? Theme.caution : Theme.soft
                    }
                    Text {
                        anchors.left: bigIcon.right
                        anchors.leftMargin: 12
                        anchors.verticalCenter: bigIcon.verticalCenter
                        text: covertBody.a.label.toUpperCase()
                        color: Theme.fg
                        font.family: Theme.font
                        font.pixelSize: 16
                        font.weight: Font.DemiBold
                        font.letterSpacing: 1
                    }
                    Text {
                        x: 16
                        y: 62
                        width: parent.width - 32
                        text: power.latched ? "Press Enter again to confirm." : covertBody.notes[power.sel]
                        color: power.latched ? Theme.caution : Theme.accent
                        font.family: Theme.font
                        font.pixelSize: 13
                        wrapMode: Text.WordWrap
                        lineHeight: 1.2
                    }
                    Column {
                        x: 16
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 12
                        width: parent.width - 32
                        spacing: 4
                        Repeater {
                            model: [["Session", covertBody.a.danger ? "ENDS" : "KEPT"], ["Uptime", covertBody.upFor(Sys.uptime)]]
                            Item {
                                required property var modelData
                                width: parent.width
                                height: 18
                                Text {
                                    text: modelData[0]
                                    color: Theme.muted
                                    font.family: Theme.font
                                    font.pixelSize: 13
                                }
                                Text {
                                    anchors.right: parent.right
                                    text: modelData[1]
                                    color: modelData[1] === "ENDS" ? Theme.caution : Theme.fg
                                    font.family: Theme.font
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                }
                            }
                        }
                    }
                }
            }

            Row {
                Layout.alignment: Qt.AlignRight
                spacing: 6
                Repeater {
                    model: power.latched ? [["ENTER", "Confirm"], ["ESC", "Cancel"]] : [["H L", "Select"], ["ENTER", "Choose"], ["ESC", "Back"]]
                    Rectangle {
                        required property var modelData
                        width: btnText.implicitWidth + 20
                        height: 28
                        color: btnHover.hovered && modelData[0] === "ESC" ? Theme.lift : Qt.alpha(Theme.chipDeep, 0.85)
                        border.width: 1
                        border.color: Qt.alpha(Theme.fg, 0.28)
                        Text {
                            id: btnText
                            anchors.centerIn: parent
                            textFormat: Text.StyledText
                            text: "<font color='" + Theme.accent + "'>[" + modelData[0] + "]</font> " + modelData[1]
                            color: Theme.fg
                            font.family: Theme.font
                            font.pixelSize: 12
                        }
                        HoverHandler {
                            id: btnHover
                            cursorShape: modelData[0] === "ESC" ? Qt.PointingHandCursor : Qt.ArrowCursor
                        }
                        TapHandler {
                            enabled: modelData[0] === "ESC"
                            onTapped: power.latched ? power.reset() : (power.open = false)
                        }
                    }
                }
            }
        }

        Timer {
            id: blink
            property bool on: true
            interval: 140
            repeat: true
            running: power.latched
            onTriggered: on = !on
            onRunningChanged: on = true
        }
    }
}
