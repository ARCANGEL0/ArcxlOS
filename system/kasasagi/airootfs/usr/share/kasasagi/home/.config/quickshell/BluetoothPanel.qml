import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import QtQuick.Shapes
import Quickshell.Wayland

// Bluetooth panel as an inventory: paired devices in slots (click: connect / disconnect, ✕ forgets), nearby ones
// as dashed slots while scanning (click: pair, trust, connect). Scans only while open.
// Keys: H J K L move, Enter connects or pairs, X forgets, O adapter on / off.
Item {
    id: root
    property bool open: false
    property var screen: null

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool enabled: adapter?.enabled ?? false
    readonly property var devices: adapter ? [...adapter.devices.values] : []
    readonly property var paired: devices.filter(d => d.paired || d.bonded)
        .sort((a, b) => (b.connected - a.connected) || a.name.localeCompare(b.name))
    // hide unnamed (MAC-only) devices
    readonly property var nearby: devices.filter(d => !d.paired && !d.bonded && d.name && d.name.replace(/[-:]/g, "") !== d.address.replace(/:/g, ""))
        .sort((a, b) => (iconFor(a) === 0xf00af) - (iconFor(b) === 0xf00af) || a.name.localeCompare(b.name))
    readonly property int nearbyShown: 6

    property string status: ""
    property bool statusBad: false

    property var hovered: null
    readonly property var focusDev: hovered ?? keyDev ?? paired.find(d => d.connected) ?? null

    readonly property bool keyed: btPanel.viaKeys
    property int sec: 0          // 0 paired, 1 nearby
    property int idx: 0
    readonly property var found: nearby.slice(0, nearbyShown)
    readonly property var keyList: sec === 0 ? paired : found
    readonly property var keyDev: keyed ? keyList[Math.min(idx, keyList.length - 1)] ?? null : null
    function keyMove(dx, dy) {
        const P = paired.length, N = found.length;
        if (dx) {
            const n = sec === 0 ? P : N;
            idx = Math.max(0, Math.min(n - 1, idx + dx));
        } else if (dy > 0) {
            const n = sec === 0 ? P : N;
            if (idx + 3 < n)
                idx += 3;
            else if (sec === 0 && N) {
                sec = 1;
                idx = Math.min(idx % 3, N - 1);
            }
        } else if (dy < 0) {
            if (idx - 3 >= 0)
                idx -= 3;
            else if (sec === 1 && P) {
                sec = 0;
                idx = Math.min(Math.floor((P - 1) / 3) * 3 + idx % 3, P - 1);
            }
        }
        Sound.play("tick");
    }
    function key(e) {
        const d = keyDev;
        switch (e.key) {
        case Qt.Key_H:
        case Qt.Key_Left:
            keyMove(-1, 0);
            break;
        case Qt.Key_L:
        case Qt.Key_Right:
            keyMove(1, 0);
            break;
        case Qt.Key_J:
        case Qt.Key_Down:
            keyMove(0, 1);
            break;
        case Qt.Key_K:
        case Qt.Key_Up:
            keyMove(0, -1);
            break;
        case Qt.Key_Return:
        case Qt.Key_Enter:
        case Qt.Key_Space:
            if (!d || d.pairing || d.state === BluetoothDeviceState.Connecting || d.state === BluetoothDeviceState.Disconnecting)
                return;
            if (sec === 0)
                d.connected ? d.disconnect() : d.connect();
            else {
                root.status = "Pairing with " + d.name + "…";
                root.statusBad = false;
                root.pairingDevice = d;
                d.pair();
            }
            Sound.play("click");
            break;
        case Qt.Key_X:
            if (!d || sec !== 0)
                return;
            d.forget();
            idx = Math.max(0, idx - 1);
            Sound.play("click");
            break;
        case Qt.Key_O:
            if (!adapter)
                return;
            adapter.enabled = !enabled;
            if (adapter.enabled)
                scanAfterOn.restart();
            Sound.play("click");
            break;
        default:
            return;
        }
        e.accepted = true;
    }
    function kindOf(d) {
        return ({ [0xf02cb]: "HEADSET", [0xf04c3]: "SPEAKER", [0xf037d]: "MOUSE", [0xf030c]: "KEYBOARD", [0xf011c]: "PHONE",
                  [0xf0379]: "COMPUTER", [0xf0eb5]: "CONTROLLER" })[iconFor(d)] ?? "DEVICE";
    }
    function iconFor(d) {
        const i = d.icon ?? "";
        if (/headset|headphone|earbud/.test(i)) return 0xf02cb;
        if (/audio|speaker/.test(i)) return 0xf04c3;
        if (/mouse/.test(i)) return 0xf037d;
        if (/keyboard/.test(i)) return 0xf030c;
        if (/phone/.test(i)) return 0xf011c;
        if (/computer/.test(i)) return 0xf0379;
        if (/gaming|joystick/.test(i)) return 0xf0eb5;
        return 0xf00af;
    }

    // pairing is async: trust + connect when it lands; gives up after 30 s
    property var pairingDevice: null
    Timer {
        interval: 30000
        running: root.pairingDevice !== null
        onTriggered: {
            root.pairingDevice.cancelPair();
            root.status = "Pairing with " + root.pairingDevice.name + " timed out";
            root.statusBad = true;
            root.pairingDevice = null;
        }
    }
    Connections {
        target: root.pairingDevice
        function onPairedChanged() {
            if (root.pairingDevice?.paired) {
                root.pairingDevice.trusted = true;
                root.pairingDevice.connect();
                root.status = "Paired with " + root.pairingDevice.name;
                root.statusBad = false;
                root.pairingDevice = null;
            }
        }
        function onPairingChanged() {
            if (root.pairingDevice && !root.pairingDevice.pairing && !root.pairingDevice.paired) {
                root.status = "Could not pair with " + root.pairingDevice.name;
                root.statusBad = true;
                root.pairingDevice = null;
            }
        }
    }

    onOpenChanged: {
        status = "";
        if (adapter && enabled)
            adapter.discovering = open;
        if (open) {
            sec = paired.length ? 0 : 1;
            idx = 0;
        }
    }

    DropPanel {
        id: btPanel
        onKeyPressed: e => root.key(e)
        shards: true
        title: Theme.ice ? "Chrome" : "Bluetooth"
        open: root.open
        anchorItem: root.parent
        // 3 slots + gaps + insets, so nothing clips
        panelWidth: 3 * 112 + 2 * 10 + 48
        panelHeight: Math.min(content.implicitHeight + 28, 600)
        onCloseRequested: root.open = false
        hoverOpen: false

        Flickable {
            anchors.fill: parent
            anchors.margins: 16
            anchors.topMargin: 12
            contentHeight: content.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: content
                width: parent.width
                spacing: 10

                PanelHeading {
                    text: "Adapter"
                    tag: root.enabled ? "ON" : "OFF"
                    tagOn: root.enabled
                    onTagClicked: {
                        if (!root.adapter)
                            return;
                        root.adapter.enabled = !root.enabled;
                        if (root.adapter.enabled)
                            scanAfterOn.restart();
                    }
                }
                Timer {
                    id: scanAfterOn
                    interval: 800
                    onTriggered: if (root.open && root.enabled) root.adapter.discovering = true
                }

                BarText {
                    Layout.fillWidth: true
                    text: root.status
                    visible: root.status.length > 0
                    color: root.statusBad ? Theme.bad : Theme.fg
                    font.pixelSize: Theme.fontSize - 2
                    wrapMode: Text.Wrap
                }

                EmptySlot {
                    text: root.adapter ? "BLUETOOTH IS OFF" : "NO BLUETOOTH ADAPTER"
                    visible: !root.enabled
                }

                SlotLabel {
                    visible: root.enabled && !Theme.icons
                    text: "Inventory  " + root.paired.filter(d => d.connected).length + "/" + root.paired.length
                }
                SummaryBar {
                    visible: Theme.icons && root.enabled
                    label: "INVENTORY"
                    value: root.paired.filter(d => d.connected).length + "/" + root.paired.length
                }
                Grid {
                    visible: root.enabled && root.paired.length > 0
                    Layout.margins: 5
                    columns: 3
                    spacing: 10
                    Repeater {
                        // ScriptModel: the list churns while scanning; a plain array rebuilds every slot
                        model: ScriptModel {
                            values: root.enabled ? root.paired : []
                        }
                        Slot {
                            required property var modelData
                            required property int index
                            section: 0
                            slotIndex: index
                            device: modelData
                            onActivated: device.connected ? device.disconnect() : device.connect()
                        }
                    }
                }

                SummaryBar {
                    visible: Theme.icons && root.enabled
                    label: (root.adapter?.discovering ?? false) ? "NEARBY  ·  SCANNING" : "NEARBY"
                    value: String(root.nearby.length)
                }
                SlotLabel {
                    visible: root.enabled && !Theme.icons
                    text: "Nearby  ·  " + root.nearby.length + ((root.adapter?.discovering ?? false) ? "  ·  Scanning" : "")
                }
                // not clipped: the hover square reaches 4 px past the slots
                Item {
                    id: scanArea
                    visible: root.enabled
                    readonly property bool scanning: (root.adapter?.discovering ?? false) && root.open
                    property real beamY: -40
                    Layout.fillWidth: true
                    Layout.margins: 5
                    implicitHeight: nearbyGrid.implicitHeight + 1

                    Grid {
                        id: nearbyGrid
                        columns: 3
                        spacing: 10
                        Repeater {
                            // at least one row, placeholders for empties
                            model: Math.max(3, Math.min(root.nearbyShown, Math.ceil(root.nearby.length / 3) * 3))
                            Slot {
                                required property int index
                                section: 1
                                slotIndex: index
                                readonly property var dev: root.nearby[index] ?? null
                                device: dev
                                dashed: true
                                onActivated: {
                                    if (!dev)
                                        return;
                                    root.status = "Pairing with " + dev.name + "…";
                                    root.statusBad = false;
                                    root.pairingDevice = dev;
                                    dev.pair();
                                }
                            }
                        }
                    }
                    NumberAnimation on beamY {
                        running: scanArea.scanning
                        loops: Animation.Infinite
                        from: -40
                        to: nearbyGrid.implicitHeight + 20
                        duration: 2400
                        onRunningChanged: if (!running) scanArea.beamY = -40
                    }
                    Item {
                        visible: scanArea.scanning
                        width: parent.width
                        height: nearbyGrid.implicitHeight
                        clip: true
                        Rectangle {
                            y: scanArea.beamY - height + 2
                            width: parent.width
                            height: 36
                            gradient: Gradient {
                                GradientStop { position: 0; color: "transparent" }
                                GradientStop { position: 1; color: Qt.alpha(Theme.icons ? Theme.soft : Theme.cyan, Theme.icons ? 0.14 : 0.22) }   // covert: light grey
                            }
                        }
                        Rectangle {
                            y: scanArea.beamY
                            width: parent.width
                            height: 2
                            color: Theme.icons ? Theme.fg : Theme.cyan
                        }
                    }
                }

                // covert: the description pane
                Rectangle {
                    visible: Theme.icons && root.enabled
                    Layout.fillWidth: true
                    Layout.topMargin: 4
                    implicitHeight: detail.implicitHeight + 24
                    color: Qt.alpha(Theme.chip, 0.9)
                    border.width: 1
                    border.color: Qt.alpha(Theme.fg, 0.12)
                    readonly property var d: root.focusDev
                    readonly property bool near: !!d && !d.paired && !d.bonded
                    readonly property bool busy: !!d && (d.pairing || d.state === BluetoothDeviceState.Connecting || d.state === BluetoothDeviceState.Disconnecting)
                    readonly property real battery: d?.batteryAvailable ? d.battery * (d.battery <= 1 ? 1 : 0.01) : -1
                    Column {
                        id: detail
                        x: 14
                        y: 12
                        width: parent.width - 28
                        spacing: 6
                        Text {
                            width: parent.width
                            elide: Text.ElideRight
                            text: parent.parent.d?.name ?? "NO DEVICE SELECTED"
                            color: parent.parent.d ? Theme.fg : Theme.muted
                            font.family: Theme.font
                            font.pixelSize: 14
                            font.weight: Font.DemiBold
                        }
                        Row {
                            visible: !!parent.parent.d
                            spacing: 8
                            Text {
                                text: parent.parent.parent.d ? root.kindOf(parent.parent.parent.d) : ""
                                color: Theme.muted
                                font.family: Theme.font
                                font.pixelSize: 10
                                font.letterSpacing: 1.5
                            }
                            Text {
                                readonly property var p: parent.parent.parent
                                text: p.busy ? "CONNECTING…" : p.d?.connected ? "CONNECTED" : p.near ? "IN RANGE" : "PAIRED"
                                color: p.busy ? Theme.caution : p.d?.connected ? Theme.good : p.near ? Theme.cyan : Theme.muted
                                font.family: Theme.font
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                                font.letterSpacing: 1.5
                            }
                        }
                        Row {
                            readonly property var p: parent.parent
                            visible: p.battery >= 0
                            spacing: 10
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "BATTERY"
                                color: Theme.muted
                                font.family: Theme.font
                                font.pixelSize: 10
                                font.letterSpacing: 1.5
                            }
                            Item {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 180
                                height: 2
                                Rectangle { anchors.fill: parent; color: Theme.lift }
                                Rectangle {
                                    width: parent.width * Math.max(0, Math.min(1, parent.parent.p.battery))
                                    height: 2
                                    color: parent.parent.p.battery <= 0.15 ? Theme.bad : parent.parent.p.battery <= 0.4 ? Theme.caution : Theme.soft
                                }
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: Math.round(parent.p.battery * 100) + "%"
                                color: Theme.fg
                                font.family: Theme.font
                                font.pixelSize: 11
                            }
                        }
                        Text {
                            readonly property var p: parent.parent
                            visible: !!p.d
                            textFormat: Text.StyledText
                            text: "<font color='" + Theme.accent + "'>[CLICK]</font> "
                                + (p.near ? "PAIR" : p.d?.connected ? "DISCONNECT" : "CONNECT")
                                + (p.near ? "" : "&nbsp;&nbsp;&nbsp;<font color='" + Theme.accent + "'>[✕]</font> FORGET")
                            color: Theme.soft
                            font.family: Theme.font
                            font.pixelSize: 10
                            font.letterSpacing: 1
                        }
                    }
                }

                ActionText {
                    Layout.alignment: Qt.AlignRight
                    text: "Settings"
                    boxed: true
                    onClicked: {
                        root.open = false;
                        Quickshell.execDetached(["kitty", "sh", "-c", "command -v bluetui >/dev/null && exec bluetui; exec bluetoothctl"]);
                    }
                }
            }
        }
    }

    component SlotLabel: BarText {
        color: Theme.muted
        font.pixelSize: Theme.fontSize - 3
        font.letterSpacing: 2
        Layout.topMargin: 2
    }

    component Slot: Item {
        id: slot
        property var device: null
        property bool dashed: false
        property int section: 0
        property int slotIndex: -1
        readonly property bool worked: root.keyed && !!d && root.keyDev === d
        readonly property bool lit: hover.hovered || worked
        readonly property bool swept: dashed && scanArea.scanning && scanArea.beamY > y - 8 && scanArea.beamY < y + height + 8
        onDChanged: if (d && dashed) acquire.restart()
        SequentialAnimation {
            id: acquire
            NumberAnimation { target: slot; property: "opacity"; to: 0.15; duration: 40 }
            NumberAnimation { target: slot; property: "opacity"; to: 1; duration: 50 }
            NumberAnimation { target: slot; property: "opacity"; to: 0.3; duration: 40 }
            NumberAnimation { target: slot; property: "opacity"; to: 1; duration: 80 }
        }
        signal activated
        readonly property var d: device
        readonly property bool connected: d?.connected ?? false
        readonly property bool busy: !!d && (d.pairing || d.state === BluetoothDeviceState.Connecting || d.state === BluetoothDeviceState.Disconnecting)
        readonly property real battery: d?.batteryAvailable ? d.battery * (d.battery <= 1 ? 1 : 0.01) : -1

        width: 112
        height: 100

        // covert: inventory cell
        Rectangle {
            visible: Theme.icons && (!slot.dashed || !!slot.d)
            anchors.fill: parent
            color: slot.lit && !!slot.d ? Theme.lift : Qt.alpha(Theme.chip, 0.85)
            border.width: 1
            border.color: slot.lit && !!slot.d ? Theme.fg : Qt.alpha(Theme.fg, 0.12)
            Behavior on color {
                ColorAnimation { duration: 120 }
            }
            SequentialAnimation on opacity {
                running: slot.busy && Theme.icons
                loops: Animation.Infinite
                onRunningChanged: if (!running) parent.opacity = 1
                NumberAnimation { to: 0.4; duration: 300 }
                NumberAnimation { to: 1; duration: 300 }
            }
        }
        Rectangle {
            visible: Theme.icons && slot.connected
            x: 7
            y: 7
            width: 6
            height: 6
            color: Theme.accent
        }
        Text {
            visible: Theme.icons && slot.connected && slot.battery >= 0 && !slot.lit
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 6
            text: Math.round(slot.battery * 100) + "%"
            color: slot.battery <= 0.15 ? Theme.bad : slot.battery <= 0.4 ? Theme.caution : Theme.soft
            font.family: Theme.font
            font.pixelSize: 10
            font.features: { "tnum": 1 }
        }
        Rectangle {
            visible: Theme.icons && slot.connected && slot.battery >= 0
            x: 6
            y: slot.height - 5
            width: (slot.width - 12) * Math.max(0, Math.min(1, slot.battery))
            height: 2
            color: slot.battery <= 0.15 ? Theme.bad : slot.battery <= 0.4 ? Theme.caution : Theme.soft
        }

        Rectangle {
            anchors.fill: parent
            anchors.margins: -4
            color: "transparent"
            border.width: 2
            border.color: Theme.fg
            visible: slot.lit && !!slot.d && !Theme.icons
        }
        Rectangle {
            visible: !slot.dashed && !Theme.icons
            anchors.fill: parent
            color: "transparent"
            border.width: slot.connected ? 2 : 1
            border.color: slot.connected ? Theme.accent : Theme.border
            SequentialAnimation on opacity {
                running: slot.busy
                loops: Animation.Infinite
                onRunningChanged: if (!running) parent.opacity = 1
                NumberAnimation { to: 0.3; duration: 300 }
                NumberAnimation { to: 1; duration: 300 }
            }
        }
        Shape {
            visible: slot.dashed && !Theme.icons
            anchors.fill: parent
            ShapePath {
                strokeColor: slot.swept ? Theme.cyan : slot.d ? Theme.muted : Theme.dim
                strokeWidth: 1
                strokeStyle: ShapePath.DashLine
                dashPattern: [3, 3]
                fillColor: "transparent"
                startX: 0.5
                startY: 0.5
                PathLine { x: slot.width - 0.5; y: 0.5 }
                PathLine { x: slot.width - 0.5; y: slot.height - 0.5 }
                PathLine { x: 0.5; y: slot.height - 0.5 }
                PathLine { x: 0.5; y: 0.5 }
            }
        }

        Shape {
            visible: Theme.icons && slot.dashed && !slot.d
            anchors.fill: parent
            ShapePath {
                strokeColor: slot.swept ? Qt.alpha(Theme.fg, 0.55) : Qt.alpha(Theme.fg, 0.1)
                strokeWidth: 1
                fillColor: Qt.alpha(Theme.chip, 0.5)
                PathSvg { path: "M0.5 0.5H" + (slot.width - 0.5) + "V" + (slot.height - 0.5) + "H0.5Z" }
            }
            ShapePath {
                strokeColor: slot.swept ? Qt.alpha(Theme.fg, 0.45) : Qt.alpha(Theme.fg, 0.07)
                strokeWidth: 1
                fillColor: "transparent"
                PathSvg { path: "M0 0L" + slot.width + " " + slot.height + "M" + slot.width + " 0L0 " + slot.height }
            }
        }
        BarText {
            visible: slot.dashed && !slot.d && !Theme.icons
            anchors.centerIn: parent
            text: "· · ·"
            color: slot.swept ? Theme.cyan : Theme.dim
            font.pixelSize: Theme.fontSize + 2
            SequentialAnimation on opacity {
                running: scanArea.scanning
                loops: Animation.Infinite
                onRunningChanged: if (!running) parent.opacity = 1
                NumberAnimation { to: 0.3; duration: 700 }
                NumberAnimation { to: 1; duration: 700 }
            }
        }
        BarText {
            visible: !!slot.d
            anchors.horizontalCenter: parent.horizontalCenter
            y: 18
            text: slot.d ? Theme.glyph(root.iconFor(slot.d)) : ""
            font.pixelSize: 30
            color: slot.connected || slot.lit ? Theme.fg : Theme.muted
        }
        BarText {
            visible: !!slot.d
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 6
            width: parent.width - 8
            horizontalAlignment: Text.AlignHCenter
            text: slot.d?.name ?? ""
            color: slot.connected ? Theme.fg : Theme.muted
            font.pixelSize: Theme.fontSize - 3
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
        }
        // battery notches: yellow from 40%, red from 15%
        Row {
            visible: slot.connected && slot.battery >= 0 && !Theme.icons
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 6
            spacing: 1
            Repeater {
                model: 5
                Rectangle {
                    required property int index
                    width: 3
                    height: 7
                    color: index < Math.round(slot.battery * 5) ? (slot.battery <= 0.15 ? Theme.danger : slot.battery <= 0.4 ? Theme.warn : Theme.fg) : Theme.dim
                }
            }
        }
        ActionText {
            visible: slot.lit && !slot.dashed && !!slot.d
            anchors.left: Theme.icons ? undefined : parent.left
            anchors.right: Theme.icons ? parent.right : undefined
            anchors.top: parent.top
            anchors.margins: 4
            text: Theme.glyph(0xf0156)
            font.pixelSize: Theme.fontSize - 2
            onClicked: slot.d.forget()
        }

        HoverHandler {
            id: hover
            cursorShape: slot.d ? Qt.PointingHandCursor : Qt.ArrowCursor
            onHoveredChanged: {
                if (hovered && slot.d)
                    root.hovered = slot.d;
                else if (root.hovered === slot.d)
                    root.hovered = null;
            }
        }
        TapHandler {
            enabled: !!slot.d && !slot.busy
            onTapped: slot.activated()
        }
    }
}
