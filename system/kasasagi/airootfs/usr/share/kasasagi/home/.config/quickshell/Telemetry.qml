import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// The monitoring window's content (opened from Status.qml): an instrument rack of CPU / MEM, temperature,
// network, SSH and the privacy watch (armed in paranoid mode). Data from Sys, Ssh, Privacy.
// Colours: cyan primary, white secondary, yellow thresholds, red alarms. Covert: stat rows instead.
Item {
    id: win
    readonly property int pad: 16
    readonly property int w: 400
    implicitWidth: w + 2 * pad
    implicitHeight: content.implicitHeight + 2 * pad

    function uptime(s) {
        const d = Math.floor(s / 86400), h = Math.floor(s % 86400 / 3600), m = Math.floor(s % 3600 / 60);
        return (d > 0 ? d + "D " : "") + String(h).padStart(2, "0") + "H " + String(m).padStart(2, "0") + "M";
    }
    function age(s) {
        const h = Math.floor(s / 3600), m = Math.floor(s % 3600 / 60);
        return h > 0 ? h + "h" + String(m).padStart(2, "0") : m + "m" + String(s % 60).padStart(2, "0");
    }

    // Privacy.shardName is never cleared: the tile lights for a minute after a new USB device
    property bool usbRecent: false
    Connections {
        target: Privacy
        function onShardNameChanged() {
            win.usbRecent = Privacy.shardName !== "";
            usbFade.restart();
        }
    }
    Timer {
        id: usbFade
        interval: 60000
        onTriggered: win.usbRecent = false
    }

    readonly property real netPeak: Math.max(262144, ...Sys.downHistory, ...Sys.upHistory)

    // covert: vertical section rails at the left
    readonly property int rail: Theme.icons ? 28 : 0
    FileView {
        id: kernel
        path: "/proc/sys/kernel/osrelease"
        blockLoading: true
        printErrors: false
    }
    Rail { label: "SYSTEMS"; fromY: cpuRow.y; toY: (tempRow.visible ? tempRow : memRow).y + (tempRow.visible ? tempRow : memRow).height }
    Rail { label: "NETWORK"; fromY: downRow.y; toY: upRow.y + upRow.height }
    Rail { label: "LINKS"; fromY: sshTiles.y; toY: iceHead.y - iceHead.Layout.topMargin - content.spacing }
    Rail { label: "ICE"; fromY: iceHead.y; toY: iceTiles.y + iceTiles.height }

    ColumnLayout {
        id: content
        x: win.pad + win.rail
        y: win.pad
        width: win.w - win.rail
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            BarText {
                Layout.fillWidth: true
                text: Sys.host
                color: Theme.fg
                font.pixelSize: Theme.fontSize - 1
                font.letterSpacing: 1
            }
            BarText {
                visible: !Theme.icons   // covert: in the footer line
                text: Sys.uptime > 0 ? "UP " + win.uptime(Sys.uptime) : ""
                color: Theme.muted
                font.pixelSize: Theme.fontSize - 3
                font.letterSpacing: 1
            }
        }

        // ---------------------------------------------------------- CPU / MEM
        PanelHeading {
            visible: !Theme.icons
            Layout.topMargin: 6
            text: "CPU / Memory"
        }
        StatRow { id: cpuRow; Layout.topMargin: Theme.icons ? 6 : 0; icon: 0xf0ee0; label: "CPU"; value: Math.round(Sys.cpu * 100) + "%"; level: Sys.cpu; warnAt: 0.6; critAt: 0.8 }
        StatRow { id: memRow; icon: 0xf035b; label: "MEMORY"; value: Math.round(Sys.mem * 100) + "%"; level: Sys.mem; warnAt: 0.6; critAt: 0.8 }
        Legend {
            visible: !Theme.icons
            items: [[Theme.cyan, "CPU", Math.round(Sys.cpu * 100) + "%"], [Theme.fg, "MEM", Math.round(Sys.mem * 100) + "%"]]
            note: "48 S"
        }
        Recorder {
            visible: !Theme.icons
            Layout.fillWidth: true
            Layout.preferredHeight: 96
            series: [Sys.cpuHistory, Sys.memHistory]
            pens: [Theme.cyan, Theme.fg]
            limit: 0.8
        }

        // ---------------------------------------------------------- temperature
        PanelHeading {
            visible: Sys.temp > 0 && !Theme.icons
            Layout.topMargin: 10
            text: "Temperature"
        }
        // 30-100 °C: orange from 60, red from 80
        StatRow {
            id: tempRow
            visible: Sys.temp > 0 && Theme.icons
            icon: 0xf050f; label: "CORE TEMP"; value: Math.round(Sys.temp) + "°C"
            level: (Sys.temp - 30) / 70; warnAt: 30 / 70; critAt: 50 / 70
        }
        Legend {
            visible: Sys.temp > 0 && !Theme.icons
            items: [[Sys.critical ? Theme.danger : Sys.hot ? Theme.warn : Theme.cyan, "CPU", Math.round(Sys.temp) + "°C"]]
            note: "WARN 60  ·  CRIT 80"
        }
        ThermoScale {
            visible: Sys.temp > 0 && !Theme.icons
            Layout.fillWidth: true
            Layout.preferredHeight: 30
            value: Sys.temp
        }

        // ---------------------------------------------------------- network
        PanelHeading {
            visible: !Theme.icons
            Layout.topMargin: 10
            text: "Network"
        }
        StatRow { id: downRow; Layout.topMargin: Theme.icons ? 14 : 0; icon: 0xf01da; label: "DOWNLINK"; value: Sys.rate(Sys.down); level: Sys.down / win.netPeak }
        StatRow { id: upRow; icon: 0xf0552; label: "UPLINK"; value: Sys.rate(Sys.up); level: Sys.up / win.netPeak }
        Legend {
            visible: !Theme.icons
            items: [[Theme.cyan, "DOWN", Sys.rate(Sys.down)], [Theme.fg, "UP", Sys.rate(Sys.up)]]
            note: "SCALE " + Sys.rate(win.netPeak)
        }
        Recorder {
            visible: !Theme.icons
            Layout.fillWidth: true
            Layout.preferredHeight: 76
            series: [Sys.downHistory.map(v => v / win.netPeak), Sys.upHistory.map(v => v / win.netPeak)]
            pens: [Theme.cyan, Theme.fg]
        }

        // ---------------------------------------------------------- SSH
        PanelHeading {
            visible: !Theme.icons
            Layout.topMargin: 10
            text: "SSH"
        }
        Row {
            id: sshTiles
            Layout.fillWidth: true
            Layout.topMargin: Theme.icons ? 14 : 0
            spacing: 6
            readonly property real tw: (win.w - win.rail - 2 * spacing) / 3
            // watched only in paranoid mode (Ssh.qml)
            Tile { width: parent.tw; label: "IN"; alarm: Ssh.incoming.length > 0; count: Ssh.incoming.length; blink: true; armed: Paranoid.on }
            // your own outgoing session: info, not an alarm
            Tile { width: parent.tw; label: "OUT"; active: Ssh.outgoing.length > 0; count: Ssh.outgoing.length; armed: Paranoid.on }
            Tile { width: parent.tw; label: "AUTH FAIL"; alarm: Ssh.failed > 0; count: Ssh.failed; armed: Paranoid.on }
        }
        Repeater {
            model: Ssh.incoming
            LogLine {
                required property var modelData
                tag: "IN"
                hot: true
                text: (modelData.user ? modelData.user + "@" : "") + modelData.ip
                when: modelData.since
            }
        }
        Repeater {
            model: Ssh.outgoing
            LogLine {
                required property var modelData
                tag: "OUT"
                text: modelData.target
                when: win.age(modelData.age)
            }
        }
        Repeater {
            model: Ssh.past
            LogLine {
                required property var modelData
                tag: "LAST"
                dim: true
                text: modelData.ip
                when: modelData.when.replace(/^\w{3} /, "") + " · " + modelData.took
            }
        }

        // ---------------------------------------------------------- the privacy watch (paranoid mode)
        PanelHeading {
            id: iceHead
            Layout.topMargin: Theme.icons ? 14 : 10
            text: Theme.icons ? "" : "ICE"
            tag: Paranoid.on ? "ARMED" : "OFF"
            tagOn: Paranoid.on
            onTagClicked: {
                Paranoid.on = !Paranoid.on;
            }
        }
        Row {
            id: iceTiles
            Layout.fillWidth: true
            spacing: 6
            readonly property real tw: (win.w - win.rail - 3 * spacing) / 4
            Tile { width: parent.tw; label: "MIC"; alarm: Privacy.mic; armed: Paranoid.on; warning: true }
            Tile { width: parent.tw; label: "CAM"; alarm: Privacy.cam; armed: Paranoid.on; warning: true }
            Tile { width: parent.tw; label: "USB"; alarm: win.usbRecent; armed: Paranoid.on; warning: true }
            Tile { width: parent.tw; label: "NET"; armed: Paranoid.on; warning: true }
        }
        // covert: footer stat line
        Row {
            visible: Theme.icons
            Layout.topMargin: 12
            spacing: 18
            Repeater {
                model: [["UPTIME", Sys.uptime > 0 ? win.uptime(Sys.uptime).toLowerCase().replace(/ /g, " ") : "—"],
                        ["KERNEL", kernel.text().trim() || "—"],
                        ["LOAD", Math.round(Sys.cpuLoad * 100) + "%"]]
                Text {
                    required property var modelData
                    textFormat: Text.StyledText
                    text: modelData[0] + "&nbsp;&nbsp;<font color='" + Theme.accent + "'>" + modelData[1] + "</font>"
                    color: Theme.fg
                    font.family: Theme.font
                    font.pixelSize: 11
                    font.letterSpacing: 1
                }
            }
        }
    }

    component Legend: RowLayout {
        id: lg
        property var items: []
        property string note: ""
        Layout.fillWidth: true
        spacing: 16
        Repeater {
            model: lg.items
            Row {
                required property var modelData
                spacing: 6
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 8
                    height: 8
                    color: modelData[0]
                }
                BarText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData[1]
                    color: Theme.muted
                    font.pixelSize: Theme.fontSize - 3
                    font.letterSpacing: 1
                }
                BarText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData[2]
                    color: Theme.fg
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize - 1
                }
            }
        }
        Item {
            Layout.fillWidth: true
        }
        BarText {
            text: lg.note
            color: Theme.border
            font.pixelSize: Theme.fontSize - 4
            font.letterSpacing: 1
        }
    }

    // chart recorder: series 0..1, oldest first; optional dashed limit line
    component Recorder: Item {
        id: rec
        property var series: []
        property var pens: []
        property real limit: -1
        readonly property real plotW: width - 9

        Canvas {
            id: paper
            width: rec.plotW
            height: rec.height
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            Connections {
                target: rec
                function onSeriesChanged() { paper.requestPaint(); }
            }
            onPaint: {
                const ctx = getContext("2d");
                const w = width, h = height;
                ctx.reset();
                ctx.fillStyle = "#0e0e0e";
                ctx.fillRect(0, 0, w, h);
                ctx.lineWidth = 1;
                for (let i = 0, x = 0.5; x < w; x += 10, i++) {
                    ctx.strokeStyle = i % 5 === 0 ? "rgba(255,255,255,0.12)" : "rgba(255,255,255,0.045)";
                    ctx.beginPath(); ctx.moveTo(x, 0); ctx.lineTo(x, h); ctx.stroke();
                }
                for (let i = 0, y = h - 0.5; y > 0; y -= 10, i++) {
                    ctx.strokeStyle = i % 5 === 0 ? "rgba(255,255,255,0.12)" : "rgba(255,255,255,0.045)";
                    ctx.beginPath(); ctx.moveTo(0, y); ctx.lineTo(w, y); ctx.stroke();
                }
                if (rec.limit > 0) {
                    const ly = Math.round(h - 2 - rec.limit * (h - 4)) + 0.5;
                    ctx.strokeStyle = String(Theme.warn);
                    ctx.globalAlpha = 0.55;
                    for (let x = 0; x < w; x += 8) {
                        ctx.beginPath(); ctx.moveTo(x, ly); ctx.lineTo(Math.min(w, x + 4), ly); ctx.stroke();
                    }
                    ctx.globalAlpha = 1;
                }
                // back to front so the primary pen is on top
                for (let s = rec.series.length - 1; s >= 0; s--) {
                    const pts = rec.series[s] ?? [];
                    if (pts.length < 2)
                        continue;
                    ctx.strokeStyle = String(rec.pens[s] ?? Theme.fg);
                    ctx.lineWidth = s === 0 ? 2 : 1.25;
                    ctx.beginPath();
                    for (let i = 0; i < pts.length; i++) {
                        const x = i / (pts.length - 1) * (w - 2) + 1;
                        const y = h - 2 - Math.max(0, Math.min(1, pts[i])) * (h - 4);
                        if (i === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y);
                    }
                    ctx.stroke();
                }
            }
        }
        Rectangle {
            anchors.fill: paper
            color: "transparent"
            border.width: 1
            border.color: Theme.border
        }
        Repeater {
            model: rec.series.length
            Canvas {
                required property int index
                readonly property var pts: rec.series[index] ?? []
                readonly property real v: Math.max(0, Math.min(1, pts[pts.length - 1] ?? 0))
                x: rec.plotW + 2
                y: Math.round(rec.height - 2 - v * (rec.height - 4)) - 5
                width: 7
                height: 10
                Behavior on y {
                    NumberAnimation { duration: 400; easing.type: Easing.OutCubic }
                }
                onPaint: {
                    const ctx = getContext("2d");
                    ctx.reset();
                    ctx.fillStyle = String(rec.pens[index] ?? Theme.fg);
                    ctx.beginPath(); ctx.moveTo(0, 5); ctx.lineTo(7, 0); ctx.lineTo(7, 10); ctx.closePath(); ctx.fill();
                }
            }
        }
    }

    component ThermoScale: Item {
        id: th
        property real value: 0
        readonly property real lo: 30
        readonly property real hi: 100
        function xOf(t) {
            return Math.round((Math.max(lo, Math.min(hi, t)) - lo) / (hi - lo) * (width - 1));
        }

        Rectangle {
            y: 15
            width: th.width
            height: 1
            color: Theme.border
        }
        Rectangle {
            x: th.xOf(60)
            y: 14
            width: th.xOf(80) - x
            height: 3
            color: Theme.warn
        }
        Rectangle {
            x: th.xOf(80)
            y: 14
            width: th.width - x
            height: 3
            color: Theme.danger
        }
        Repeater {
            model: 15
            Item {
                required property int index
                readonly property real t: th.lo + index * 5
                x: th.xOf(t)
                Rectangle {
                    y: index % 2 === 0 ? 6 : 9
                    width: 1
                    height: index % 2 === 0 ? 10 : 7
                    color: index % 2 === 0 ? Theme.muted : Theme.border
                }
                BarText {
                    visible: index % 2 === 0
                    x: index === 0 ? 0 : index === 14 ? -width : -width / 2
                    y: 19
                    text: parent.t
                    color: Theme.border
                    font.pixelSize: Theme.fontSize - 5
                }
            }
        }
        Rectangle {
            x: th.xOf(th.value) - 1
            y: 2
            width: 3
            height: 16
            color: th.value >= 80 ? Theme.danger : th.value >= 60 ? Theme.warn : Theme.cyan
            Behavior on x {
                NumberAnimation { duration: 600; easing.type: Easing.OutCubic }
            }
        }
    }

    // annunciator tile: quiet dark, armed white outline, active cyan, alarm filled (yellow privacy, red SSH)
    component Tile: Rectangle {
        id: tile
        property string label: ""
        property bool alarm: false
        property bool armed: false
        property bool active: false
        property bool warning: false
        property bool blink: false
        property int count: 0

        readonly property color hue: warning ? Theme.caution : Theme.bad
        height: Theme.icons ? 40 : 34
        color: Theme.icons ? (alarm ? Qt.alpha(hue, 0.16) : Qt.alpha(Theme.chip, 0.85)) : alarm ? (warning ? Theme.warn : Theme.danger) : Theme.dim
        border.width: 1
        border.color: Theme.icons ? (alarm ? hue : active ? Theme.cyan : Qt.alpha(Theme.fg, 0.12))
            : alarm ? color : active ? Theme.cyan : armed ? Theme.fg : Theme.dim
        Rectangle {
            visible: Theme.icons && tile.armed && !tile.alarm
            x: 6
            y: 6
            width: 5
            height: 5
            color: Theme.accent
        }

        BarText {
            anchors.centerIn: parent
            text: tile.label + ((tile.alarm || tile.active) && tile.count > 1 ? " ×" + tile.count : "")
            color: Theme.icons ? (tile.alarm ? tile.hue : tile.active || tile.armed ? Theme.fg : Theme.muted)
                : tile.alarm ? (tile.warning ? Theme.bg : Theme.fg) : tile.active || tile.armed ? Theme.fg : Theme.muted
            font.pixelSize: Theme.fontSize - 3
            font.letterSpacing: 1
        }
        SequentialAnimation on opacity {
            running: tile.alarm && tile.blink
            loops: Animation.Infinite
            onRunningChanged: if (!running) tile.opacity = 1
            NumberAnimation { to: 0.35; duration: 450 }
            NumberAnimation { to: 1; duration: 450 }
        }
    }

    component Rail: Rectangle {
        property string label: ""
        property real fromY: 0
        property real toY: 0
        visible: Theme.icons && toY > fromY
        x: win.pad
        y: content.y + fromY
        width: 18
        height: toY - fromY
        color: Qt.alpha(Theme.fg, 0.05)
        Text {
            anchors.centerIn: parent
            rotation: -90
            text: parent.label
            color: Theme.muted
            font.family: Theme.font
            font.pixelSize: 9
            font.letterSpacing: 2
        }
    }

    // covert: icon, name, ten cells to the level, value
    component StatRow: RowLayout {
        id: stat
        property int icon: 0
        property string label: ""
        property string value: ""
        property real level: 0
        property real warnAt: 2
        property real critAt: 2
        visible: Theme.icons
        Layout.fillWidth: true
        spacing: 10
        Text {
            Layout.preferredWidth: 18
            text: Theme.glyph(stat.icon)
            color: Theme.muted
            font.family: Theme.iconFont
            font.pixelSize: 15
        }
        Text {
            Layout.preferredWidth: 84
            text: stat.label
            color: Theme.soft
            font.family: Theme.font
            font.pixelSize: 11
            font.letterSpacing: 1.5
        }
        Item {
            Layout.fillWidth: true
            implicitHeight: 10
            Row {
                anchors.fill: parent
                spacing: 3
                Repeater {
                    model: 10
                    Rectangle {
                        required property int index
                        readonly property real at: (index + 1) / 10
                        readonly property bool lit: index < Math.round(Math.max(0, Math.min(1, stat.level)) * 10)
                        width: (parent.width - 27) / 10
                        height: 10
                        color: !lit ? Qt.alpha(Theme.fg, 0.08) : at > stat.critAt ? Theme.bad : at > stat.warnAt ? Theme.caution : Theme.soft
                        Behavior on color {
                            ColorAnimation { duration: 140 }
                        }
                    }
                }
            }
        }
        Text {
            Layout.preferredWidth: 70
            horizontalAlignment: Text.AlignRight
            text: stat.value
            color: Theme.fg
            font.family: Theme.font
            font.pixelSize: 12
            font.features: { "tnum": 1 }
        }
    }

    component LogLine: RowLayout {
        property string tag: ""
        property string text: ""
        property string when: ""
        property bool hot: false
        property bool dim: false
        Layout.fillWidth: true
        spacing: 10
        BarText {
            Layout.preferredWidth: 34
            text: parent.tag
            color: parent.hot ? Theme.accent : parent.dim ? Theme.border : Theme.cyan
            font.pixelSize: Theme.fontSize - 3
            font.letterSpacing: 1
        }
        BarText {
            Layout.fillWidth: true
            text: parent.text
            color: parent.dim ? Theme.muted : Theme.fg
            font.family: Theme.font
            font.capitalization: Font.MixedCase
            font.pixelSize: Theme.fontSize - 2
            elide: Text.ElideRight
        }
        BarText {
            text: parent.when
            color: Theme.border
            font.family: Theme.font
            font.pixelSize: Theme.fontSize - 3
        }
    }
}
