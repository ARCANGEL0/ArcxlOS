import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Network panel: a board of lamps (wired, WireGuard, Tailscale, OpenVPN, Wi-Fi; click to switch), a readout
// for the hovered lamp, tunnel / exit node / OpenVPN selectors, and the Wi-Fi list (password inline for new
// secured ones). nmcli underneath; VPN logic is in Vpn.qml, Ovpn.qml, Tailscale.qml.
// Keys: H / L lamps, Enter flips; J into the list, Enter connects; R rescans, S settings.
Item {
    id: root
    property bool open: false
    property var screen: null
    signal changed

    property bool wifiOn: true
    property string device: ""
    property string ip: ""
    property string ethDev: ""
    // the interface itself (cable or not) and whether NM may bring it up
    property string ethIface: ""
    property bool ethEnabled: true
    property string ethName: ""
    property string ethIp: ""
    property var networks: []      // { ssid, signal, secure, inUse, saved }
    property var pending: []       // latest scan, applied to `networks` while no password field is open
    property string expanded: ""   // network whose password field is open
    onExpandedChanged: {
        if (expanded === "")
            networks = pending;
    }
    property string busy: ""       // network being connected to
    property bool busyWasSaved: false
    property string status: ""
    property bool statusBad: false

    // shown in the readout, not the list
    readonly property var current: networks.find(n => n.inUse) ?? null

    // nmcli -t separates with ':' and escapes ':' and '\' with a backslash
    function splitNm(line) {
        const out = [];
        let cur = "";
        for (let i = 0; i < line.length; i++) {
            const c = line[i];
            if (c === "\\" && i + 1 < line.length)
                cur += line[++i];
            else if (c === ":") {
                out.push(cur);
                cur = "";
            } else
                cur += c;
        }
        out.push(cur);
        return out;
    }

    function reload() {
        fetch.running = true;
    }

    function rescan() {
        Quickshell.execDetached(["nmcli", "device", "wifi", "rescan"]);
        rescanDone.restart();
    }

    function setStatus(text, bad) {
        status = text;
        statusBad = bad;
    }

    function connectTo(net, password) {
        busy = net.ssid;
        busyWasSaved = net.saved;
        setStatus("Connecting to " + net.ssid + "…", false);
        if (net.saved)
            connector.command = ["nmcli", "connection", "up", "id", net.ssid];
        else if (net.secure)
            connector.command = ["nmcli", "device", "wifi", "connect", net.ssid, "password", password];
        else
            connector.command = ["nmcli", "device", "wifi", "connect", net.ssid];
        connector.running = true;
    }

    function afterAction() {
        reload();
        root.changed();
    }

    onOpenChanged: {
        if (open) {
            expanded = "";
            status = "";
            reload();
            rescan();
            zone = "lamp";
            lampAt = Math.max(0, lamps.findIndex(l => l.key === mainLink));
            rowAt = 0;
        }
    }

    Process {
        id: fetch
        command: ["sh", "-c", `
            echo "radio:$(nmcli radio wifi)"
            d=$(nmcli -t -f DEVICE,TYPE device | awk -F: '$2 == "wifi" { print $1; exit }')
            echo "dev:$d"
            [ -n "$d" ] && echo "ip:$(nmcli -g IP4.ADDRESS device show "$d" | head -1)"
            e=$(nmcli -t -f DEVICE,TYPE,STATE,CONNECTION device | awk -F: '$2 == "ethernet" && $3 == "connected" { print $1 ":" $4; exit }')
            echo "eth:$e"
            ei=$(nmcli -t -f DEVICE,TYPE device | awk -F: '$2 == "ethernet" { print $1; exit }')
            [ -n "$ei" ] && echo "ethif:$ei:$(nmcli -g GENERAL.AUTOCONNECT device show "$ei")"
            [ -n "$e" ] && echo "ethip:$(nmcli -g IP4.ADDRESS device show "\${e%%:*}" | head -1)"
            nmcli -t -f NAME,TYPE connection show | awk -F: '$NF == "802-11-wireless"' | sed 's/^/saved:/'
            nmcli -t -f IN-USE,SIGNAL,SECURITY,SSID device wifi list --rescan no | sed 's/^/net:/'
        `]
        stdout: StdioCollector {
            onStreamFinished: {
                const saved = new Set();
                root.ethDev = "";
                root.ethName = "";
                root.ethIp = "";
                const nets = new Map();
                for (const line of text.split("\n")) {
                    if (line.startsWith("radio:"))
                        root.wifiOn = line.slice(6).trim() === "enabled";
                    else if (line.startsWith("dev:"))
                        root.device = line.slice(4).trim();
                    else if (line.startsWith("ip:"))
                        root.ip = line.slice(3).trim().split("/")[0];
                    else if (line.startsWith("eth:") && line.length > 4) {
                        const e = line.slice(4);
                        root.ethDev = e.split(":")[0];
                        root.ethName = e.slice(root.ethDev.length + 1);
                    } else if (line.startsWith("ethif:")) {
                        const f = line.slice(6).split(":");
                        root.ethIface = f[0];
                        root.ethEnabled = (f[1] ?? "yes").trim() !== "no";
                    } else if (line.startsWith("ethip:"))
                        root.ethIp = line.slice(6).trim().split("/")[0];
                    else if (line.startsWith("saved:"))
                        saved.add(root.splitNm(line.slice(6))[0]);
                    else if (line.startsWith("net:")) {
                        const f = root.splitNm(line.slice(4));   // in-use, signal, security, ssid
                        const ssid = f[3];
                        if (!ssid)
                            continue;
                        const n = { ssid: ssid, signal: Number(f[1]), secure: f[2] !== "" && f[2] !== "--", inUse: f[0] === "*" };
                        const prev = nets.get(ssid);
                        // one row per SSID: the connected AP, else the strongest
                        if (!prev || n.inUse || (!prev.inUse && n.signal > prev.signal))
                            nets.set(ssid, n);
                    }
                }
                // a new list rebuilds every row and wipes a half-typed password: hold it until the field closes
                root.pending = [...nets.values()]
                    .map(n => Object.assign(n, { saved: saved.has(n.ssid) }))
                    .sort((a, b) => (b.inUse - a.inUse) || (b.signal - a.signal));
                if (root.expanded === "")
                    root.networks = root.pending;
            }
        }
    }

    Timer {
        id: rescanDone
        interval: 3500
        onTriggered: {
            root.reload();
            if (root.status === "Scanning…")
                root.status = "";
        }
    }

    // `qs ipc call network toggle` (Panels.qml): opens on the focused screen, closes elsewhere
    Connections {
        target: Panels
        function onNetwork(action) {
            const here = root.QsWindow.window?.screen?.name === Theme.focusedScreen?.name;
            root.open = here && !root.open;
        }
    }

    // refresh while open
    Timer {
        interval: 6000
        running: root.open
        repeat: true
        onTriggered: root.reload()
    }

    Process {
        id: connector
        stdout: StdioCollector { id: connectOut }
        stderr: StdioCollector { id: connectErr }
        onExited: code => {
            const ssid = root.busy;
            root.busy = "";
            if (code === 0) {
                root.setStatus("Connected to " + ssid, false);
                root.expanded = "";
            } else {
                // a failed first attempt (wrong password) leaves a broken profile; drop it
                if (!root.busyWasSaved)
                    Quickshell.execDetached(["nmcli", "connection", "delete", "id", ssid]);
                resultText.restart();
            }
            root.afterAction();
        }
    }

    // stderr completes a moment after the exit signal
    Timer {
        id: resultText
        interval: 150
        onTriggered: {
            const msg = (connectErr.text || connectOut.text).trim().split("\n").pop() ?? "";
            root.setStatus(msg.replace(/^Error:\s*/, "") || "Could not connect", true);
        }
    }

    Timer {
        id: settle
        interval: 1200
        onTriggered: root.afterAction()
    }

    property string hoverLamp: ""

    readonly property bool keyed: netPanel.viaKeys
    property string zone: "lamp"
    property int lampAt: 0
    property int rowAt: 0
    readonly property string keyLamp: keyed && zone === "lamp" ? lamps[Math.min(lampAt, lamps.length - 1)]?.key ?? "" : ""
    readonly property string keyRow: keyed && zone === "wifi" && wifiOn ? networks[Math.min(rowAt, networks.length - 1)]?.ssid ?? "" : ""
    function key(e) {
        const rows = wifiOn ? networks.length : 0;
        switch (e.key) {
        case Qt.Key_H:
        case Qt.Key_Left:
        case Qt.Key_L:
        case Qt.Key_Right:
            if (zone !== "lamp")
                return;
            lampAt = Math.max(0, Math.min(lamps.length - 1, lampAt + (e.key === Qt.Key_H || e.key === Qt.Key_Left ? -1 : 1)));
            Sound.play("tick");
            break;
        case Qt.Key_J:
        case Qt.Key_Down:
            if (zone === "lamp") {
                if (!rows)
                    return;
                zone = "wifi";
                rowAt = 0;
            } else
                rowAt = Math.min(rows - 1, rowAt + 1);
            Sound.play("tick");
            break;
        case Qt.Key_K:
        case Qt.Key_Up:
            if (zone !== "wifi")
                return;
            if (rowAt > 0)
                rowAt--;
            else {
                zone = "lamp";
                netFlick.contentY = 0;
            }
            Sound.play("tick");
            break;
        case Qt.Key_Return:
        case Qt.Key_Enter:
        case Qt.Key_Space:
            if (zone === "lamp") {
                if (keyLamp)
                    flip(keyLamp);
            } else {
                const net = networks.find(n => n.ssid === keyRow);
                if (!net || busy === net.ssid)
                    return;
                if (net.inUse) {
                    Quickshell.execDetached(["nmcli", "device", "disconnect", device]);
                    setStatus("Disconnected", false);
                    settle.restart();
                } else if (net.saved || !net.secure)
                    connectTo(net, "");
                else
                    expanded = net.ssid;
            }
            Sound.play("click");
            break;
        case Qt.Key_R:
            setStatus("Scanning…", false);
            rescan();
            Sound.play("click");
            break;
        case Qt.Key_S:
            open = false;
            Quickshell.execDetached(["kitty", "nmtui"]);
            break;
        default:
            return;
        }
        e.accepted = true;
    }

    function readout(key) {
        if (key === "eth")
            return !ethEnabled ? ["ETH", "OFF", "", ""] : ethDev ? ["ETH", ethName, ethIp || "NO ADDRESS", ""] : ["ETH", "NO CABLE", "", ""];
        if (key === "ts")
            return ["TAILSCALE", Tailscale.running ? (Tailscale.exitNode ? "EXIT " + Tailscale.exitNode.name : "TAILNET") : "OFF", Tailscale.running ? Tailscale.ip : "", Tailscale.running ? Tailscale.online + " ONLINE" : ""];
        if (key === "wifi")
            return ["WI-FI", !wifiOn ? "OFF" : current ? current.ssid : "NOT LINKED", current ? ip : "", current ? current.signal + "%" : ""];
        if (key === "wg")
            return ["WIREGUARD", Vpn.selected, Vpn.activeTunnel ? "UP" : "DOWN", Vpn.tunnels.length > 1 ? Vpn.tunnels.length + " TUNNEL" : ""];
        if (key === "ovpn")
            return ["OPENVPN", ovpnSelected || "NO CONNECTION", Ovpn.connecting ? "…" : Ovpn.active ? Ovpn.address || "UP" : "DOWN",
                Ovpn.connections.length > 1 ? Ovpn.connections.length + " CONNECTIONS" : ""];
        return ["", "", "", ""];
    }
    // the one up, else the last picked, else the first
    property string ovpnPicked: ""
    readonly property string ovpnSelected: Ovpn.active?.name ?? (Ovpn.connections.some(c => c.name === ovpnPicked) ? ovpnPicked : Ovpn.connections[0]?.name ?? "")
    readonly property string mainLink: ethDev ? "eth" : current ? "wifi" : Tailscale.running ? "ts" : "wifi"
    readonly property var lamps: [
        { key: "eth", label: "ETH", on: ethDev !== "", busy: false },
        ...(Vpn.tunnels.length ? [{ key: "wg", label: "WG", on: Vpn.activeTunnel !== null, busy: Vpn.connecting }] : []),
        ...(Tailscale.installed ? [{ key: "ts", label: "TAIL", on: Tailscale.running, busy: Tailscale.connecting }] : []),
        ...(Ovpn.installed || Ovpn.connections.length || Ovpn.files.length ? [{ key: "ovpn", label: "OVPN", on: Ovpn.active !== null, busy: Ovpn.connecting }] : []),
        { key: "wifi", label: "WI-FI", on: wifiOn && current !== null, busy: busy !== "" }
    ]
    function flip(key) {
        // covert: switch sound (WireGuard plays its own in Vpn.toggle)
        if (key !== "wg")
            Sound.cue(lamps.find(l => l.key === key)?.on ? "off" : "on");
        if (key === "eth") {
            if (!ethIface)
                return;
            // off keeps NM from bringing it back; on waits for a cable
            ethEnabled = !ethEnabled;
            Quickshell.execDetached(["sh", "-c", ethEnabled
                ? "nmcli device set \"$1\" autoconnect yes; nmcli device connect \"$1\" >/dev/null 2>&1"
                : "nmcli device set \"$1\" autoconnect no; nmcli device disconnect \"$1\" >/dev/null 2>&1", "sh", ethIface]);
            setStatus(ethEnabled ? "Ethernet on" : "Ethernet off", false);
            settle.restart();
        } else if (key === "ts") {
            if (!Tailscale.connecting)
                Tailscale.toggle();
        } else if (key === "wifi") {
            wifiOn = !wifiOn;
            Quickshell.execDetached(["nmcli", "radio", "wifi", wifiOn ? "on" : "off"]);
            setStatus(wifiOn ? "Turning Wi-Fi on…" : "Wi-Fi off", false);
            settle.restart();
        } else if (key === "wg") {
            Vpn.toggle();
        } else if (key === "ovpn") {
            if (Ovpn.active)
                Ovpn.setUp(Ovpn.active.name, false);
            else if (ovpnSelected)
                Ovpn.setUp(ovpnSelected, true);
        }
    }

    DropPanel {
        id: netPanel
        onKeyPressed: e => root.key(e)
        title: "Network"
        open: root.open
        anchorItem: root.parent
        // covert: slimmer
        panelWidth: Theme.icons ? 368 : 470
        panelHeight: Math.min(content.implicitHeight + 28, 620)
        onCloseRequested: root.open = false
        hoverOpen: false

        Flickable {
            id: netFlick
            anchors.fill: parent
            anchors.margins: 16
            anchors.topMargin: 12
            // 6 px wider each side so the key box has room before the clip
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            contentHeight: content.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            // keep the keyed row in view
            function reveal(item) {
                const y = item.mapToItem(content, 0, 0).y;
                if (y - 8 < contentY)
                    contentY = Math.max(0, y - 8);
                else if (y + item.height + 8 > contentY + height)
                    contentY = Math.min(Math.max(0, contentHeight - height), y + item.height + 8 - height);
            }

            ColumnLayout {
                id: content
                x: 6
                width: parent.width - 12
                spacing: 10

                // covert: the lamps as quick slots
                Item {
                    visible: Theme.icons
                    Layout.topMargin: 4
                    Layout.bottomMargin: 4
                    implicitWidth: root.lamps.length * 63 + 1
                    implicitHeight: 64
                    Repeater {
                        model: ScriptModel {
                            values: root.lamps.map(l => l.key)
                        }
                        Lamp {
                            required property string modelData
                            required property int index
                            readonly property var info: root.lamps.find(l => l.key === modelData) ?? ({})
                            x: index * 63
                            key: modelData
                            label: info.label ?? ""
                            on: info.on ?? false
                            busy: info.busy ?? false
                        }
                    }
                }
                Flow {
                    visible: !Theme.icons
                    Layout.fillWidth: true
                    Layout.margins: 5
                    spacing: 10
                    Repeater {
                        // ScriptModel here and below: polls hand over fresh arrays, and a plain model rebuilds every delegate
                        model: ScriptModel {
                            values: root.lamps.map(l => l.key)
                        }
                        Lamp {
                            required property string modelData
                            readonly property var info: root.lamps.find(l => l.key === modelData) ?? ({})
                            key: modelData
                            label: info.label ?? ""
                            on: info.on ?? false
                            busy: info.busy ?? false
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 30
                    color: Theme.dim
                    readonly property var r: root.readout(root.hoverLamp || root.keyLamp || root.mainLink)
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 10
                        BarText {
                            text: parent.parent.r[0]
                            color: Theme.accent
                            font.pixelSize: Theme.fontSize - 3
                            font.letterSpacing: 1
                        }
                        BarText {
                            Layout.fillWidth: true
                            text: parent.parent.r[1]
                            color: Theme.fg
                            font.pixelSize: Theme.fontSize - 1
                            elide: Text.ElideRight
                        }
                        BarText {
                            text: parent.parent.r[2]
                            visible: text.length > 0
                            color: Theme.muted
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSize - 2
                        }
                        BarText {
                            text: parent.parent.r[3]
                            visible: text.length > 0
                            color: Theme.border
                            font.pixelSize: Theme.fontSize - 3
                        }
                    }
                }

                // filled up, outlined chosen but down
                Flow {
                    Layout.fillWidth: true
                    visible: Vpn.tunnels.length > 1
                    spacing: 4
                    BarText {
                        text: "TUNNEL"
                        color: Theme.muted
                        font.pixelSize: Theme.fontSize - 3
                        font.letterSpacing: 1
                        height: 18
                        rightPadding: 4
                    }
                    Repeater {
                        model: ScriptModel {
                            values: Vpn.tunnels.map(t => t.name)
                        }
                        StateTag {
                            required property string modelData
                            readonly property bool up: Vpn.tunnels.find(t => t.name === modelData)?.active ?? false
                            text: modelData
                            on: up
                            marked: !up && modelData === Vpn.selected
                            clickable: !Vpn.connecting
                            onClicked: Vpn.select(modelData)
                        }
                    }
                }

                // shown with more than one connection or an .ovpn file to import: filled up, outlined the one the OVPN lamp
                // drives, + imports the file
                Flow {
                    Layout.fillWidth: true
                    visible: Ovpn.connections.length > 1 || (Ovpn.installed && Ovpn.files.length > 0)
                    spacing: 4
                    BarText {
                        text: "OVPN"
                        color: Theme.muted
                        font.pixelSize: Theme.fontSize - 3
                        font.letterSpacing: 1
                        height: 18
                        rightPadding: 4
                    }
                    Repeater {
                        model: ScriptModel {
                            values: Ovpn.connections.map(c => c.name)
                        }
                        StateTag {
                            required property string modelData
                            readonly property bool up: Ovpn.connections.find(c => c.name === modelData)?.active ?? false
                            text: modelData
                            on: up
                            marked: !up && modelData === root.ovpnSelected
                            clickable: !Ovpn.connecting
                            onClicked: {
                                root.ovpnPicked = modelData;
                                Ovpn.toggle(modelData);
                            }
                        }
                    }
                    Repeater {
                        model: ScriptModel {
                            values: Ovpn.installed ? Ovpn.files : []
                        }
                        StateTag {
                            required property string modelData
                            text: "+ " + modelData.split("/").pop().replace(/\.ovpn$/i, "")
                            opacity: 0.7
                            clickable: !Ovpn.connecting
                            onClicked: Ovpn.importFile(modelData)
                        }
                    }
                }

                Flow {
                    Layout.fillWidth: true
                    visible: Tailscale.running && Tailscale.exitNodes.length > 0
                    spacing: 4
                    BarText {
                        text: "EXIT"
                        color: Theme.muted
                        font.pixelSize: Theme.fontSize - 3
                        font.letterSpacing: 1
                        height: 18
                        rightPadding: 4
                    }
                    Repeater {
                        model: ScriptModel {
                            values: Tailscale.running ? Tailscale.exitNodes.map(n => n.id) : []
                        }
                        StateTag {
                            required property string modelData
                            readonly property var node: Tailscale.exitNodes.find(n => n.id === modelData) ?? ({})
                            text: node.name ?? ""
                            on: node.active ?? false
                            opacity: node.online ? 1 : 0.4
                            clickable: !!node.online && !Tailscale.connecting
                            onClicked: Tailscale.setExit(node)
                        }
                    }
                }

                BarText {
                    Layout.fillWidth: true
                    text: root.status
                    visible: root.status.length > 0
                    color: root.statusBad ? Theme.bad : Theme.fg
                    font.pixelSize: Theme.fontSize - 2
                    wrapMode: Text.Wrap
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 2
                    visible: root.wifiOn
                    BarText {
                        Layout.fillWidth: true
                        text: "Survey  " + root.networks.length
                        color: Theme.muted
                        font.pixelSize: Theme.fontSize - 3
                        font.letterSpacing: 2
                    }
                    ActionText {
                        text: "Rescan"
                        onClicked: {
                            root.setStatus("Scanning…", false);
                            root.rescan();
                        }
                    }
                }

                Repeater {
                    model: ScriptModel {
                        values: root.wifiOn ? root.networks.map(n => n.ssid) : []
                    }

                    delegate: Item {
                        id: row
                        required property string modelData
                        // the latest scan's data (the row survives rescans)
                        readonly property var net: root.networks.find(n => n.ssid === modelData) ?? ({ ssid: modelData, signal: 0, secure: false, inUse: false, saved: false })
                        readonly property bool expanded: root.expanded === modelData
                        readonly property bool connecting: root.busy === modelData
                        readonly property bool inUse: net.inUse
                        readonly property bool hot: hover.hovered || root.keyRow === modelData
                        readonly property bool keyOn: root.keyRow === modelData
                        onKeyOnChanged: if (keyOn)
                            netFlick.reveal(row)

                        Layout.fillWidth: true
                        implicitHeight: col.implicitHeight + 8
                        // covert: the hovered row inverted, with the ▷
                        readonly property bool lit: Theme.icons && row.hot && !row.expanded
                        readonly property color ink: lit ? Theme.selectFg : Theme.fg

                        HoverHandler {
                            id: hover
                        }
                        // a box, not brackets: on a row this wide the highlight alone gets lost
                        Rectangle {
                            visible: row.keyOn && !Theme.icons
                            x: -6
                            y: -3
                            width: parent.width + 12
                            height: (row.expanded ? parent.height - 2 : 26) + 8
                            color: "transparent"
                            border.width: Theme.icons ? 1 : 2
                            border.color: Theme.icons ? Theme.fg : Theme.select
                            z: 5
                        }
                        Rectangle {
                            visible: row.lit
                            x: -6
                            y: 1
                            width: parent.width + 12
                            height: 26
                            color: Theme.select
                        }
                        Text {
                            visible: row.lit
                            x: -22
                            y: 1
                            height: 26
                            verticalAlignment: Text.AlignVCenter
                            text: Theme.glyph(0xf040a)
                            color: Theme.soft
                            font.family: Theme.iconFont
                            font.pixelSize: 14
                        }

                        ColumnLayout {
                            id: col
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.topMargin: 4
                            spacing: 6

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                BarText {
                                    Layout.preferredWidth: 120
                                    text: row.net.ssid
                                    color: row.lit ? row.ink : row.inUse || row.hot ? Theme.fg : Theme.muted
                                    font.capitalization: Font.MixedCase
                                    font.family: Theme.font
                                    font.pixelSize: Theme.fontSize - 1
                                    elide: Text.ElideRight
                                }
                                // length is the signal
                                Item {
                                    Layout.fillWidth: true
                                    implicitHeight: 10
                                    Rectangle {
                                        width: parent.width
                                        height: parent.height
                                        color: row.lit ? Qt.alpha(Theme.selectFg, 0.15) : Theme.dim
                                    }
                                    Rectangle {
                                        width: Math.max(2, parent.width * row.net.signal / 100)
                                        height: parent.height
                                        // in use: accent; under 30%: yellow
                                        color: row.inUse ? Theme.accent : row.net.signal < 30 ? Theme.warn : row.lit ? row.ink : row.hot ? Theme.fg : Theme.muted
                                        SequentialAnimation on opacity {
                                            running: row.connecting
                                            loops: Animation.Infinite
                                            onRunningChanged: if (!running) parent.opacity = 1
                                            NumberAnimation { to: 0.25; duration: 250 }
                                            NumberAnimation { to: 1; duration: 250 }
                                        }
                                    }
                                }
                                BarText {
                                    Layout.preferredWidth: 30
                                    horizontalAlignment: Text.AlignRight
                                    text: row.net.signal
                                    color: row.lit ? row.ink : Theme.border
                                    font.family: Theme.font
                                    font.pixelSize: Theme.fontSize - 3
                                }
                                BarText {
                                    Layout.preferredWidth: 12
                                    text: row.net.secure ? Theme.glyph(0xf033e) : ""
                                    color: row.lit ? row.ink : Theme.border
                                    font.pixelSize: Theme.fontSize - 3
                                }
                                StateTag {
                                    visible: row.net.saved && !row.inUse
                                    text: "SAVED"
                                }
                                ActionText {
                                    visible: row.inUse
                                    text: "Disconnect"
                                    ink: row.lit ? row.ink : "transparent"
                                    onClicked: {
                                        Quickshell.execDetached(["nmcli", "device", "disconnect", root.device]);
                                        root.setStatus("Disconnected", false);
                                        settle.restart();
                                    }
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                visible: row.expanded
                                spacing: 6

                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: 26
                                    color: Theme.bg
                                    border.width: 1
                                    border.color: password.activeFocus ? Theme.accent : Theme.border

                                    TextInput {
                                        id: password
                                        anchors.fill: parent
                                        anchors.leftMargin: 8
                                        anchors.rightMargin: 8
                                        verticalAlignment: TextInput.AlignVCenter
                                        echoMode: TextInput.Password
                                        color: Theme.fg
                                        font.family: Theme.font
                                        font.pixelSize: Theme.fontSize
                                        clip: true
                                        focus: row.expanded
                                        onAccepted: if (text.length) root.connectTo(row.net, text)
                                        Keys.onEscapePressed: root.expanded = ""
                                        // keys type straight into the field while it's open
                                        Connections {
                                            target: row
                                            function onExpandedChanged() {
                                                if (row.expanded)
                                                    password.forceActiveFocus();
                                                else if (password.activeFocus)
                                                    netPanel.takeKeys();
                                            }
                                        }

                                        BarText {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: "Password"
                                            color: Theme.muted
                                            visible: password.text.length === 0
                                        }
                                    }
                                }
                                ActionText {
                                    Layout.leftMargin: 6
                                    text: "Connect"
                                    onClicked: if (password.text.length) root.connectTo(row.net, password.text)
                                }
                            }
                        }

                        TapHandler {
                            enabled: !row.inUse && !row.expanded && !row.connecting
                            onTapped: {
                                if (row.net.saved || !row.net.secure)
                                    root.connectTo(row.net, "");
                                else
                                    root.expanded = row.net.ssid;
                            }
                        }
                    }
                }

                ActionText {
                    Layout.alignment: Qt.AlignRight
                    Layout.topMargin: 2
                    text: "Settings"
                    boxed: true
                    onClicked: {
                        root.open = false;
                        Quickshell.execDetached(["kitty", "nmtui"]);
                    }
                }
            }
        }
    }

    component Lamp: Item {
        id: lamp
        property string key: ""
        property string label: ""
        property bool on: false
        property bool busy: false
        readonly property bool switchable: key !== "eth" || root.ethIface !== ""
        readonly property bool hot: hover.hovered || root.keyLamp === key
        readonly property color ink: Theme.icons ? (on ? Theme.accent : Qt.alpha(Theme.accent, lamp.hot ? 0.8 : 0.35))
            : on ? Theme.accent : lamp.hot ? Theme.fg : Theme.muted

        // covert: a quick slot, the icon carries the state
        width: Theme.icons ? 64 : 76
        height: Theme.icons ? 64 : 62

        Rectangle {
            anchors.fill: parent
            anchors.margins: -4
            color: "transparent"
            border.width: 2
            border.color: Theme.fg
            visible: lamp.hot && !Theme.icons
        }
        Rectangle {
            anchors.fill: parent
            color: Theme.icons ? Qt.alpha(Theme.chipDeep, 0.88) : "transparent"
            border.width: 1
            border.color: Theme.icons ? (lamp.hot ? Theme.fg : Qt.alpha(Theme.fg, 0.13)) : lamp.on ? Theme.accent : Theme.border
            Behavior on color {
                enabled: Theme.icons
                ColorAnimation { duration: 140 }
            }
        }
        Rectangle {
            id: led
            visible: !Theme.icons || lamp.busy
            x: parent.width - 11
            y: Theme.icons ? parent.height - 11 : 5
            width: Theme.icons ? 5 : 6
            height: Theme.icons ? 5 : 6
            color: lamp.busy ? (Theme.icons ? Theme.caution : Theme.warn) : lamp.on ? Theme.accent : Theme.dim
            SequentialAnimation on opacity {
                running: lamp.busy
                loops: Animation.Infinite
                onRunningChanged: if (!running) led.opacity = 1
                NumberAnimation { to: 0.2; duration: 220 }
                NumberAnimation { to: 1; duration: 220 }
            }
        }

        Shape {
            visible: Theme.icons && lamp.on
            anchors.centerIn: parent
            width: 56
            height: 56
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: "transparent"
                fillGradient: RadialGradient {
                    centerX: 28; centerY: 28; centerRadius: 28
                    focalX: 28; focalY: 28
                    GradientStop { position: 0; color: Qt.alpha(Theme.accent, 0.32) }
                    GradientStop { position: 1; color: "transparent" }
                }
                PathSvg { path: "M0 28A28 28 0 1 0 56 28A28 28 0 1 0 0 28" }
            }
        }
        Item {
            id: icon
            anchors.horizontalCenter: parent.horizontalCenter
            y: Theme.icons ? (parent.height - height) / 2 : 9
            width: 26
            height: 26
            scale: Theme.icons ? 1.35 : 1

            BarText {
                visible: lamp.key === "eth" || lamp.key === "wifi"
                anchors.centerIn: parent
                text: Theme.glyph(lamp.key === "eth" ? 0xf0200
                    : !root.wifiOn ? 0xf05aa
                    : [0xf092f, 0xf091f, 0xf0922, 0xf0925, 0xf0928][Math.min(4, Math.floor((root.current?.signal ?? 0) / 20))])
                font.family: Theme.iconFont
                font.pixelSize: 24
                color: lamp.ink
            }
            BarText {
                visible: lamp.key === "ovpn"
                anchors.centerIn: parent
                text: Theme.glyph(0xf0582)
                font.family: Theme.iconFont
                font.pixelSize: 24
                color: lamp.ink
            }
            Image {
                visible: lamp.key === "wg"
                anchors.centerIn: parent
                width: 22
                height: 22
                sourceSize: Qt.size(60, 60)
                opacity: Theme.icons ? lamp.ink.a : 1
                // covert: tinted to the lamp's ink; the files are Replika red, bartmoss yellow, grey off
                source: Theme.icons && wgSvg.loaded
                    ? "data:image/svg+xml;utf8," + encodeURIComponent(wgSvg.text().replace(/fill="#[0-9a-fA-F]{6}"/, 'fill="' + Qt.rgba(lamp.ink.r, lamp.ink.g, lamp.ink.b, 1) + '"'))
                    : Qt.resolvedUrl(lamp.on ? (Theme.ice ? "icons/wireguard-ice.svg" : "icons/wireguard-red.svg") : "icons/wireguard-muted.svg")
                FileView {
                    id: wgSvg
                    path: Qt.resolvedUrl("icons/wireguard-muted.svg").toString().replace("file://", "")
                    blockLoading: true
                    printErrors: false
                }
            }
            // Tailscale's 3x3 dots, the middle row and bottom centre lit while up
            Grid {
                visible: lamp.key === "ts"
                anchors.centerIn: parent
                columns: 3
                spacing: 3
                Repeater {
                    model: 9
                    Rectangle {
                        required property int index
                        width: 5
                        height: 5
                        color: lamp.on && (index >= 3 && index <= 5 || index === 7) ? Theme.accent
                            : lamp.on ? Qt.alpha(Theme.accent, 0.3) : lamp.ink
                    }
                }
            }

            SequentialAnimation on opacity {
                running: lamp.busy
                loops: Animation.Infinite
                onRunningChanged: if (!running) icon.opacity = 1
                NumberAnimation { to: 0.2; duration: 220 }
                NumberAnimation { to: 1; duration: 220 }
            }
        }

        BarText {
            visible: !Theme.icons   // covert: no labels, like the HUD (the readout names the hovered slot)
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Theme.icons ? 5 : 6
            width: parent.width - 8
            horizontalAlignment: Text.AlignHCenter
            text: lamp.label
            color: lamp.on ? Theme.fg : Theme.muted
            font.pixelSize: Theme.icons ? 8 : Theme.fontSize - 3
            font.letterSpacing: 1
            elide: Text.ElideRight
        }

        HoverHandler {
            id: hover
            cursorShape: lamp.switchable ? Qt.PointingHandCursor : Qt.ArrowCursor
            onHoveredChanged: {
                if (hovered)
                    root.hoverLamp = lamp.key;
                else if (root.hoverLamp === lamp.key)
                    root.hoverLamp = "";
            }
        }
        TapHandler {
            enabled: lamp.switchable && !lamp.busy
            onTapped: {
                Sound.play("click");
                root.flip(lamp.key);
            }
        }
    }
}
