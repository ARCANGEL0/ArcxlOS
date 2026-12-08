import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import Quickshell.Wayland

// Audio panel (click the volume): a mixing desk with a strip per output, input and playing app (fader,
// mute, device and jacks), and NOW PLAYING under it. Covert: settings-style sliders instead (SliderCell).
// Keys: Tab picks a strip, J / K volume, H / L device, M mute, P play/pause, , / . tracks.
Item {
    id: root
    property bool open: false
    property var screen: null

    // to 150%: PipeWire boosts past 100%
    readonly property real maxVolume: 1.5
    // Quickshell's setter stops at 100%, so wpctl on the node
    function setVolume(node, v) {
        v = Math.max(0, Math.min(maxVolume, v));
        if (v <= 1)
            node.audio.volume = v;
        else
            Quickshell.execDetached(["wpctl", "set-volume", "-l", String(maxVolume), String(node.id), v.toFixed(3)]);
    }

    readonly property var player: Mpris.players.values.find(p => p.isPlaying) ?? Mpris.players.values[0] ?? null
    // MPRIS doesn't push position while playing: poll while open
    Timer {
        running: root.open && (root.player?.isPlaying ?? false)
        interval: 500
        repeat: true
        onTriggered: root.player?.positionChanged()
    }
    function time(s) {
        if (!s || s < 0 || !isFinite(s))
            return "0:00";
        s = Math.floor(s);
        const m = Math.floor(s / 60);
        return (m >= 60 ? Math.floor(m / 60) + ":" + String(m % 60).padStart(2, "0") : m) + ":" + String(s % 60).padStart(2, "0");
    }

    readonly property var nodes: [...Pipewire.nodes.values].filter(n => n.audio)
    readonly property var sinks: nodes.filter(n => !n.isStream && n.isSink)
    readonly property var sources: nodes.filter(n => !n.isStream && !n.isSink && !(n.name ?? "").endsWith(".monitor"))
    // playback streams only, minus the shell's own sounds (pw-play) and the radio's mpv (signal-radio)
    readonly property var streams: nodes.filter(n => n.isStream && n.properties?.["media.class"] === "Stream/Output/Audio"
        && n.properties?.["application.process.binary"] !== "pw-play" && n.properties?.["application.name"] !== "pw-play"
        && n.properties?.["application.name"] !== "signal-radio")
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource

    PwObjectTracker {
        objects: root.nodes
    }

    // "Built-in Audio Analog Stereo" -> "Built-in Audio"
    function label(n) {
        const d = n?.description || n?.nickname || n?.name || "Unknown";
        return d.replace(/\s+(Analog|Digital|Pro)\s+(Stereo|Mono|Surround[\s\d.]*|Input|Output)$/i, "") || d;
    }
    function appName(n) {
        return n?.properties?.["application.name"] || n?.properties?.["media.name"] || n?.description || n?.name || "App";
    }
    // picking a Bluetooth mic switches the headset's profile, which recreates its nodes and briefly drops the
    // default back to built-in; so the pick also goes through pactl and is re-applied for a few seconds
    property var want: ({ sink: "", source: "" })
    property int wantTries: 0
    function pick(kind, n) {
        if (!n)
            return;
        if (kind === "sink")
            Pipewire.preferredDefaultAudioSink = n;
        else
            Pipewire.preferredDefaultAudioSource = n;
        if (n.name)
            Quickshell.execDetached(["pactl", kind === "sink" ? "set-default-sink" : "set-default-source", n.name]);
        const w = Object.assign({}, want);
        w[kind] = n.name ?? "";
        want = w;
        wantTries = 0;
        settle.restart();
    }
    Timer {
        id: settle
        interval: 700
        repeat: true
        onTriggered: {
            let pending = false;
            for (const kind of ["sink", "source"]) {
                const name = root.want[kind];
                if (!name)
                    continue;
                const now = kind === "sink" ? root.sink : root.source;
                if (now?.name === name) {
                    const w = Object.assign({}, root.want);
                    w[kind] = "";
                    root.want = w;
                    continue;
                }
                pending = true;
                const n = (kind === "sink" ? root.sinks : root.sources).find(x => x.name === name);
                if (n) {
                    if (kind === "sink")
                        Pipewire.preferredDefaultAudioSink = n;
                    else
                        Pipewire.preferredDefaultAudioSource = n;
                }
                Quickshell.execDetached(["pactl", kind === "sink" ? "set-default-sink" : "set-default-source", name]);
            }
            if (!pending || ++root.wantTries >= 8)
                stop();
        }
    }

    // d -1: the one before
    function next(list, current, d = 1) {
        if (list.length < 2)
            return null;
        return list[(list.indexOf(current) + d + list.length) % list.length];
    }

    property int slot: 0
    readonly property int slots: 2 + Math.min(10, streams.length)
    readonly property int cur: Math.min(slot, slots - 1)
    readonly property bool keyed: mixer.viaKeys
    onOpenChanged: {
        if (open)
            slot = 0;
        // the OUT meter reads cava: keep it running while open
        CavaLevels.watchers += open ? 1 : -1;
    }
    Component.onDestruction: if (open)
        CavaLevels.watchers--
    function slotNode(i) {
        return i === 0 ? sink : i === 1 ? source : streams[i - 2] ?? null;
    }
    function key(e) {
        const n = slotNode(cur);
        switch (e.key) {
        case Qt.Key_Tab:
        case Qt.Key_Backtab:
            slot = (cur + ((e.key === Qt.Key_Backtab || e.modifiers & Qt.ShiftModifier) ? -1 : 1) + slots) % slots;
            Sound.play("tick");
            break;
        case Qt.Key_J:
        case Qt.Key_Down:
        case Qt.Key_K:
        case Qt.Key_Up:
            if (n?.audio)
                setVolume(n, n.audio.volume + (e.key === Qt.Key_K || e.key === Qt.Key_Up ? 0.05 : -0.05));
            break;
        case Qt.Key_H:
        case Qt.Key_Left:
        case Qt.Key_L:
        case Qt.Key_Right: {
            const d = e.key === Qt.Key_L || e.key === Qt.Key_Right ? 1 : -1;
            const to = cur === 0 ? next(sinks, sink, d) : cur === 1 ? next(sources, source, d) : null;
            if (!to)
                return;
            pick(cur === 0 ? "sink" : "source", to);
            Sound.play("tick");
            break;
        }
        case Qt.Key_M:
            if (n?.audio)
                n.audio.muted = !n.audio.muted;
            Sound.play("click");
            break;
        case Qt.Key_P:
        case Qt.Key_Space:
            if (player?.canTogglePlaying)
                player.togglePlaying();
            break;
        case Qt.Key_Comma:
            if (player?.canGoPrevious)
                player.previous();
            break;
        case Qt.Key_Period:
            if (player?.canGoNext)
                player.next();
            break;
        default:
            return;
        }
        e.accepted = true;
    }

    DropPanel {
        id: mixer
        title: "Mixer"
        onKeyPressed: e => root.key(e)
        open: root.open
        anchorItem: root.parent
        panelWidth: Theme.icons ? 368 : Math.max(desk.implicitWidth, 320) + 32
        // covert's boxed button needs 14 more
        panelHeight: (Theme.icons ? cdesk.implicitHeight : desk.implicitHeight) + 46 + (Theme.icons ? 14 : 0) + (nowPlaying.visible ? nowPlaying.implicitHeight + 10 : 0)
        onCloseRequested: root.open = false
        hoverOpen: false

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 16
            anchors.topMargin: 12
            spacing: 10

            // covert: the sliders
            ColumnLayout {
                id: cdesk
                visible: Theme.icons
                Layout.fillWidth: true
                spacing: 3

                SliderCell {
                    slot: 0
                    title: "Out"
                    node: root.sink
                    kind: "sink"
                    device: root.sink ? root.label(root.sink) : "NO OUTPUT"
                    onPickNext: root.pick("sink", root.next(root.sinks, root.sink))
                }
                SliderCell {
                    slot: 1
                    title: "In"
                    node: root.source
                    kind: "source"
                    device: root.source ? root.label(root.source) : "NO INPUT"
                    onPickNext: root.pick("source", root.next(root.sources, root.source))
                }
                BarText {
                    visible: root.streams.length > 0
                    Layout.topMargin: 8
                    Layout.bottomMargin: 2
                    text: "Applications"
                    color: Theme.muted
                    font.pixelSize: Theme.fontSize - 3
                    font.letterSpacing: 2
                }
                Repeater {
                    model: ScriptModel {
                        values: Theme.icons ? root.streams.slice(0, 10) : []
                    }
                    SliderCell {
                        required property var modelData
                        required property int index
                        slot: 2 + index
                        title: root.appName(modelData)
                        node: modelData
                        device: modelData.properties?.["media.name"] ?? ""
                    }
                }
            }

            Row {
                id: desk
                visible: !Theme.icons
                Layout.alignment: Qt.AlignHCenter
                spacing: 8

                Strip {
                    slot: 0
                    title: "OUT"
                    node: root.sink
                    kind: "sink"
                    device: root.sink ? root.label(root.sink) : "NO OUTPUT"
                    meter: true
                    onPickNext: root.pick("sink", root.next(root.sinks, root.sink))
                }
                Strip {
                    slot: 1
                    title: "IN"
                    node: root.source
                    kind: "source"
                    device: root.source ? root.label(root.source) : "NO INPUT"
                    onPickNext: root.pick("source", root.next(root.sources, root.source))
                }

                Item {
                    visible: root.streams.length > 0
                    width: 10
                    height: 300
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 1
                        height: parent.height
                        color: Theme.border
                    }
                }

                Repeater {
                    // ScriptModel: the node list changes with every sound; a plain array rebuilds the strips mid-drag
                    model: ScriptModel {
                        values: Theme.icons ? [] : root.streams.slice(0, 10)
                    }
                    Strip {
                        required property var modelData
                        required property int index
                        slot: 2 + index
                        title: root.appName(modelData)
                        node: modelData
                        device: modelData.properties?.["media.name"] ?? ""
                    }
                }
            }

            // NOW PLAYING
            ColumnLayout {
                id: nowPlaying
                readonly property var p: root.player
                readonly property bool seekable: (p?.lengthSupported ?? false) && (p?.length ?? 0) > 0
                readonly property real progress: seekable && p ? Math.max(0, Math.min(1, p.position / p.length)) : 0
                visible: !!p
                Layout.fillWidth: true
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Rectangle {
                        implicitWidth: npLabel.implicitWidth + 12
                        implicitHeight: 16
                        color: Theme.fg
                        BarText {
                            id: npLabel
                            anchors.centerIn: parent
                            text: "NOW PLAYING"
                            color: Theme.bg
                            font.pixelSize: Theme.fontSize - 4
                            font.letterSpacing: 1
                        }
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 1
                        color: Theme.border
                    }
                    BarText {
                        text: (nowPlaying.p?.identity ?? "").toUpperCase()
                        color: Theme.muted
                        font.pixelSize: Theme.fontSize - 4
                        font.letterSpacing: 1
                    }
                }

                BarText {
                    Layout.fillWidth: true
                    text: nowPlaying.p?.trackTitle || "Unknown title"
                    color: Theme.fg
                    font.capitalization: Font.MixedCase
                    font.pixelSize: Theme.fontSize
                    font.bold: true
                    elide: Text.ElideRight
                }
                BarText {
                    Layout.fillWidth: true
                    visible: text.length > 0
                    text: nowPlaying.p ? [nowPlaying.p.trackArtist, nowPlaying.p.trackAlbum].filter(s => s).join("  ·  ") : ""
                    color: Theme.muted
                    font.capitalization: Font.MixedCase
                    font.pixelSize: Theme.fontSize - 2
                    elide: Text.ElideRight
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    TransportKey {
                        glyph: 0xf04ae
                        enabled: nowPlaying.p?.canGoPrevious ?? false
                        onPressed: nowPlaying.p.previous()
                    }
                    TransportKey {
                        glyph: (nowPlaying.p?.isPlaying ?? false) ? 0xf03e4 : 0xf040a
                        lit: nowPlaying.p?.isPlaying ?? false
                        enabled: nowPlaying.p?.canTogglePlaying ?? false
                        onPressed: nowPlaying.p.togglePlaying()
                    }
                    TransportKey {
                        glyph: 0xf04ad
                        enabled: nowPlaying.p?.canGoNext ?? false
                        onPressed: nowPlaying.p.next()
                    }
                    // click to seek
                    Item {
                        Layout.fillWidth: true
                        Layout.leftMargin: 6
                        implicitHeight: 26
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width
                            height: 4
                            color: Theme.dim
                        }
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width * nowPlaying.progress
                            height: 4
                            color: Theme.cyan
                        }
                        MouseArea {
                            anchors.fill: parent
                            enabled: nowPlaying.seekable && (nowPlaying.p?.canSeek ?? false)
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: e => {
                                nowPlaying.p.seek(Math.max(0, Math.min(1, e.x / width)) * nowPlaying.p.length - nowPlaying.p.position);
                                nowPlaying.p.positionChanged();
                            }
                        }
                    }
                    BarText {
                        text: root.time(nowPlaying.p?.position) + " / " + (nowPlaying.seekable && nowPlaying.p ? root.time(nowPlaying.p.length) : "--:--")
                        color: Theme.cyan
                        font.pixelSize: Theme.fontSize - 2
                        font.letterSpacing: 1
                    }
                }
            }

            ActionText {
                Layout.alignment: Qt.AlignRight
                text: "Pavucontrol"
                boxed: true
                onClicked: {
                    root.open = false;
                    Quickshell.execDetached(["pavucontrol"]);
                }
            }
        }
    }

    component Strip: Item {
        id: strip
        property int slot: -1
        readonly property bool worked: root.keyed && root.cur === slot
        property string title: ""
        property var node: null
        // "sink" / "source": a device strip; "" for an app
        property string kind: ""
        property string device: ""
        property bool meter: false
        signal pickNext

        readonly property real level: node?.audio?.volume ?? 0
        readonly property bool muted: node?.audio?.muted ?? false
        function setLevel(v) {
            if (node?.audio)
                root.setVolume(node, v);
        }

        width: 92
        height: 300

        Rectangle {
            anchors.fill: parent
            color: "transparent"
            border.width: strip.worked ? 2 : 1
            border.color: strip.worked ? Theme.fg : Theme.border
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 6
            spacing: 6

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 16
                color: strip.kind ? Theme.fg : Theme.border
                BarText {
                    anchors.centerIn: parent
                    width: Math.min(implicitWidth, parent.width - 6)
                    elide: Text.ElideRight
                    text: strip.title
                    color: strip.kind ? Theme.bg : Theme.fg
                    font.pixelSize: Theme.fontSize - 4
                    font.letterSpacing: 1
                }
            }

            // yellow while boosted
            Rectangle {
                readonly property color tone: strip.muted ? Theme.border : strip.level > 1.005 ? Theme.boost : Theme.level
                Layout.fillWidth: true
                implicitHeight: 28
                color: "transparent"
                border.width: 2
                border.color: tone
                Text {
                    anchors.centerIn: parent
                    text: String(Math.round(strip.level * 100)).padStart(3, "0")
                    color: parent.tone
                    font.family: "IBM Plex Sans Condensed"
                    font.weight: Font.Medium
                    font.pixelSize: 22
                }
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                Fader {
                    id: fader
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    x: strip.meter ? 2 : (parent.width - width) / 2
                    width: 40
                    value: strip.level
                    dim: strip.muted
                    onMoved: v => strip.setLevel(v)
                }
                LevelMeter {
                    visible: strip.meter
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.topMargin: 7
                    anchors.bottomMargin: 7
                    anchors.right: parent.right
                    anchors.rightMargin: 2
                    width: 12
                    active: strip.meter && root.open && !strip.muted
                }
            }

            StateTag {
                Layout.fillWidth: true
                text: strip.muted ? "MUTE" : "LIVE"
                on: !strip.muted
                clickable: true
                onClicked: if (strip.node?.audio) strip.node.audio.muted = !strip.muted
            }

            // same height on every strip so the LIVE buttons line up
            BarText {
                Layout.fillWidth: true
                Layout.preferredHeight: 26
                text: strip.device
                color: (devHover.hovered || strip.worked) && strip.kind ? Theme.level : Theme.muted
                font.pixelSize: Theme.fontSize - 5
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignTop
                HoverHandler {
                    id: devHover
                    cursorShape: strip.kind ? Qt.PointingHandCursor : Qt.ArrowCursor
                }
                TapHandler {
                    enabled: strip.kind !== ""
                    onTapped: strip.pickNext()
                }
            }
            Jacks {
                Layout.fillWidth: true
                Layout.preferredHeight: 40
                live: !Theme.icons
                enabled: strip.kind !== ""
                kind: strip.kind || "sink"
            }
        }

        WheelHandler {
            onWheel: e => strip.setLevel(strip.level + (e.angleDelta.y > 0 ? 0.05 : -0.05))
        }
    }

    // covert: one channel as a cell
    component SliderCell: Item {
        id: cell
        property int slot: -1
        readonly property bool worked: root.keyed && root.cur === slot
        property string title: ""
        property var node: null
        // "sink" / "source": a device; "" for an app
        property string kind: ""
        property string device: ""
        signal pickNext

        readonly property real level: node?.audio?.volume ?? 0
        readonly property bool muted: node?.audio?.muted ?? false
        function setLevel(v) {
            if (node?.audio)
                root.setVolume(node, v);
        }

        Layout.fillWidth: true
        implicitHeight: cellCol.implicitHeight + 18

        HoverHandler {
            id: cellHover
        }
        Rectangle {
            anchors.fill: parent
            readonly property bool lit: cellHover.hovered || cell.worked
            color: lit ? Theme.lift : Qt.alpha(Theme.chip, 0.85)
            border.width: 1
            border.color: lit ? Theme.fg : Qt.alpha(Theme.fg, 0.12)
            Behavior on color {
                ColorAnimation { duration: 120 }
            }
        }

        ColumnLayout {
            id: cellCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            anchors.topMargin: 9
            spacing: 7

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                // click: mute
                BarText {
                    text: Theme.glyph(cell.kind === "source" ? (cell.muted ? 0xf036d : 0xf036c) : (cell.muted ? 0xf0581 : 0xf057e))
                    font.family: Theme.iconFont
                    font.pixelSize: Theme.fontSize + 1
                    color: cell.muted ? Theme.levelMuted : muteHover.hovered ? Theme.fg : Theme.soft
                    HoverHandler {
                        id: muteHover
                        cursorShape: Qt.PointingHandCursor
                    }
                    TapHandler {
                        onTapped: if (cell.node?.audio) cell.node.audio.muted = !cell.muted
                    }
                }
                BarText {
                    Layout.fillWidth: true
                    text: cell.title
                    font.pixelSize: Theme.fontSize - 1
                    font.letterSpacing: 1
                    elide: Text.ElideRight
                }
                BarText {
                    text: cell.muted ? "MUTE" : String(Math.round(cell.level * 100))
                    color: cell.muted ? Theme.levelMuted : cell.level > 1.005 ? Theme.boost : Theme.level
                    font.pixelSize: Theme.fontSize - 1
                    font.letterSpacing: 1
                }
            }

            SegBar {
                Layout.fillWidth: true
                implicitHeight: 8
                value: cell.level
                dim: cell.muted
                onMoved: v => cell.setLevel(v)
            }

            RowLayout {
                Layout.fillWidth: true
                visible: cell.device.length > 0
                spacing: 8
                BarText {
                    Layout.fillWidth: true
                    text: cell.device
                    color: (devHover.hovered || cell.worked) && cell.kind ? Theme.fg : Theme.muted
                    font.capitalization: cell.kind ? Font.AllUppercase : Font.MixedCase
                    font.pixelSize: Theme.fontSize - 3
                    font.letterSpacing: cell.kind ? 1 : 0
                    elide: Text.ElideRight
                    HoverHandler {
                        id: devHover
                        cursorShape: cell.kind ? Qt.PointingHandCursor : Qt.ArrowCursor
                    }
                    TapHandler {
                        enabled: cell.kind !== ""
                        onTapped: cell.pickNext()
                    }
                }
                Jacks {
                    visible: cell.kind !== ""
                    Layout.preferredWidth: 120
                    layoutDirection: Qt.RightToLeft
                    live: Theme.icons
                    enabled: cell.kind !== ""
                    kind: cell.kind || "sink"
                }
            }
        }

        WheelHandler {
            onWheel: e => cell.setLevel(cell.level + (e.angleDelta.y > 0 ? 0.05 : -0.05))
        }
    }

    // covert: segments to 150%, red past 100%, drag or click
    component SegBar: Item {
        id: sb
        property real value: 0
        property bool dim: false
        signal moved(real v)
        readonly property int segs: Math.round(root.maxVolume * 20)
        readonly property real step: width / segs
        readonly property int lit: Math.round(Math.max(0, Math.min(root.maxVolume, value)) / root.maxVolume * segs)

        Repeater {
            model: sb.segs
            Rectangle {
                required property int index
                readonly property bool boost: index >= 20
                x: Math.round(index * sb.step)
                width: Math.max(1, Math.round(sb.step) - 2)
                height: sb.height
                color: index < sb.lit ? (sb.dim ? Theme.outline : boost ? Theme.boost : Theme.level)
                    : boost ? Qt.alpha(Theme.boost, 0.14) : Qt.alpha(Theme.fg, 0.08)
            }
        }
        Rectangle {
            x: Math.round(20 * sb.step) - 2
            y: -3
            width: 1
            height: sb.height + 6
            color: Theme.outline
        }
        MouseArea {
            anchors.fill: parent
            anchors.topMargin: -5
            anchors.bottomMargin: -5
            cursorShape: Qt.SizeHorCursor
            function set(x) {
                sb.moved(Math.max(0, Math.min(1, x / sb.width)) * root.maxVolume);
            }
            onPressed: e => set(e.x)
            onPositionChanged: e => {
                if (pressed)
                    set(e.x);
            }
        }
    }

    // fader to 150%, the boost zone tinted yellow
    component Fader: Item {
        id: f
        property real value: 0
        property bool dim: false
        signal moved(real v)
        readonly property real pad: 7
        readonly property real travel: height - 2 * pad
        readonly property real max: root.maxVolume
        function yOf(v) {
            return f.pad + (1 - Math.max(0, Math.min(f.max, v)) / f.max) * f.travel;
        }
        readonly property real capY: yOf(value)
        readonly property real fullY: yOf(1)

        Repeater {
            model: Math.round(f.max * 10) + 1
            Rectangle {
                required property int index
                x: 0
                y: Math.round(f.yOf(index / 10))
                width: index % 5 === 0 ? 9 : 5
                height: 1
                color: index === 10 ? Theme.fg : index % 5 === 0 ? Theme.muted : Theme.border
            }
        }
        Rectangle {
            x: f.width / 2 + 3
            y: f.pad
            width: 2
            height: f.travel
            color: Theme.border
        }
        Rectangle {
            x: f.width / 2 + 1
            y: f.pad
            width: 6
            height: f.fullY - f.pad
            color: Qt.alpha(Theme.boost, 0.18)
        }
        Rectangle {
            x: f.width / 2 + 3
            y: Math.max(f.capY, f.fullY)
            width: 2
            height: f.pad + f.travel - y
            color: f.dim ? Theme.muted : Theme.level
        }
        Rectangle {
            visible: f.capY < f.fullY
            x: f.width / 2 + 3
            y: f.capY
            width: 2
            height: f.fullY - f.capY
            color: f.dim ? Theme.muted : Theme.boost
        }
        Rectangle {
            x: f.width / 2 + 4 - width / 2
            y: Math.round(f.capY - height / 2)
            width: 26
            height: 12
            color: f.dim ? Theme.muted : Theme.fg
            Rectangle {
                anchors.centerIn: parent
                width: parent.width - 6
                height: 2
                color: Theme.bg
            }
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.SizeVerCursor
            function set(y) {
                f.moved((1 - (y - f.pad) / f.travel) * f.max);
            }
            onPressed: e => set(e.y)
            onPositionChanged: e => {
                if (pressed)
                    set(e.y);
            }
        }
    }

    // level meter from cava's 12 bands
    component LevelMeter: Item {
        id: lm
        property bool active: false
        readonly property int blocks: 18
        readonly property real level: {
            const l = CavaLevels.levels;
            if (!active || !l.length)
                return 0;
            return Math.min(1, l.reduce((a, b) => a + b, 0) / l.length / 16 * 1.6);
        }
        readonly property int lit: Math.round(level * blocks)

        Repeater {
            model: lm.blocks
            Rectangle {
                required property int index
                readonly property int fromBottom: lm.blocks - 1 - index
                readonly property real step: lm.height / lm.blocks
                y: Math.round(index * step)
                width: lm.width
                height: Math.max(1, Math.round(step) - 2)
                color: fromBottom < lm.lit ? (fromBottom >= lm.blocks - 2 ? Theme.danger : fromBottom >= lm.blocks - 5 ? Theme.boost : Theme.fg) : Theme.dim
            }
        }
    }

    // jack tags from pactl: PipeWire's node API doesn't expose ports, and the codec has no jack detection
    component Jacks: Flow {
        id: jk
        required property string kind
        property var ports: []
        property string activePort: ""
        // only for the layout on screen
        property bool live: true
        spacing: 3

        onEnabledChanged: if (!enabled) ports = []

        function short(p) {
            const d = (p.description || p.name || "").toLowerCase();
            if (/headset/.test(d)) return "HS";
            if (/headphone/.test(d)) return "HP";
            if (/speaker/.test(d)) return "SPK";
            if (/internal|built/.test(d)) return "INT";
            if (/line/.test(d)) return "LINE";
            if (/hdmi|displayport/.test(d)) return "HDMI";
            if (/mic/.test(d)) return "MIC";
            return d.slice(0, 3).toUpperCase();
        }

        Process {
            id: readPorts
            command: ["sh", "-c", "pactl -f json list " + jk.kind + "s | jq -c --arg s \"$(pactl get-default-" + jk.kind + ")\" '.[] | select(.name == $s) | {active: .active_port, ports: [.ports[] | {name, description, availability}]}'"]
            stdout: StdioCollector {
                onStreamFinished: {
                    try {
                        const j = JSON.parse(text);
                        jk.ports = j.ports.filter(p => p.availability !== "not available");
                        jk.activePort = j.active ?? "";
                    } catch (e) {
                        jk.ports = [];
                    }
                }
            }
        }
        Connections {
            target: root
            function onOpenChanged() {
                if (root.open && jk.enabled && jk.live)
                    readPorts.running = true;
            }
            function onSinkChanged() {
                if (root.open && jk.enabled && jk.live)
                    readPorts.running = true;
            }
            function onSourceChanged() {
                if (root.open && jk.enabled && jk.live)
                    readPorts.running = true;
            }
        }
        Timer {
            id: portRefresh
            interval: 400
            onTriggered: readPorts.running = true
        }

        Repeater {
            model: jk.ports.length > 1 ? jk.ports : []
            StateTag {
                required property var modelData
                text: jk.short(modelData)
                on: modelData.name === jk.activePort
                clickable: true
                onClicked: {
                    Quickshell.execDetached(["sh", "-c", "pactl set-" + jk.kind + "-port \"$(pactl get-default-" + jk.kind + ")\" " + modelData.name]);
                    jk.activePort = modelData.name;
                    portRefresh.restart();
                }
            }
        }
    }

    component TransportKey: Rectangle {
        id: tk
        property int glyph: 0
        property bool lit: false
        signal pressed
        implicitWidth: 34
        implicitHeight: 26
        opacity: enabled ? 1 : 0.35
        color: lit ? Theme.fg : "transparent"
        border.width: 1
        border.color: tkArea.containsMouse && enabled ? Theme.fg : Theme.border
        BarText {
            anchors.centerIn: parent
            text: Theme.glyph(tk.glyph)
            color: tk.lit ? Theme.bg : Theme.fg
            font.family: Theme.iconFont
            font.pixelSize: 16
        }
        MouseArea {
            id: tkArea
            anchors.fill: parent
            enabled: tk.enabled
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                Sound.play("click");
                tk.pressed();
            }
        }
    }
}
