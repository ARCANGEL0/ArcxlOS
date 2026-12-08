import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.UPower

// Battery panel: health as an ECG box (capacity health: NOMINAL / DEGRADED / CRITICAL, coloured by charge),
// the power profile as a rotary knob, LUCID / DEEP DIVE / COVERT as breakers, DisplayControls at the bottom.
// No battery: the same box tracks CPU load and temperature. Covert: counters and selector tiles instead.
Item {
    id: root
    property bool open: false
    property var screen: null

    readonly property var dev: UPower.displayDevice
    readonly property real pct: dev ? (dev.percentage <= 1 ? dev.percentage * 100 : dev.percentage) : 0
    readonly property bool charging: dev?.state === UPowerDeviceState.Charging
    readonly property bool full: dev?.state === UPowerDeviceState.FullyCharged

    readonly property var modes: [
        { profile: PowerProfile.PowerSaver, kanji: "節", label: "LOW" },
        { profile: PowerProfile.Balanced, kanji: "均", label: "STD" },
        { profile: PowerProfile.Performance, kanji: "全", label: "MAX" }
    ]
    readonly property int modeIndex: PowerProfiles.profile === PowerProfile.PowerSaver ? 0
        : PowerProfiles.profile === PowerProfile.Performance ? 2 : 1

    // from capacity health, not charge
    readonly property string status: health <= 0 ? "NOMINAL" : health < 60 ? "CRITICAL" : health < 80 ? "DEGRADED" : "NOMINAL"
    readonly property bool low: pct < 30
    readonly property color statusColor: pct > 70 ? Theme.cyan : pct >= 30 ? Theme.warn : Theme.danger
    readonly property var battery: UPower.devices.values.find(d => d.isLaptopBattery) ?? null
    readonly property real health: battery?.healthSupported ? battery.healthPercentage : 0

    // H / L, not past the ends
    function stepMode(d) {
        const max = PowerProfiles.hasPerformanceProfile ? 3 : 2;
        const i = Math.max(0, Math.min(max - 1, modeIndex + d));
        if (i === modeIndex)
            return;
        Sound.play("knob");
        PowerProfiles.profile = modes[i].profile;
    }

    function duration(seconds) {
        if (!seconds || seconds <= 0)
            return "";
        // round first, so 2 h 59.6 min reads 3 h 0 min
        const total = Math.round(seconds / 60);
        const h = Math.floor(total / 60);
        const m = total % 60;
        return h > 0 ? h + " h " + m + " min" : m + " min";
    }

    // short form for covert's counters and the uptime
    function grid(seconds) {
        const m = Math.floor((seconds || 0) / 60), h = Math.floor(m / 60), d = Math.floor(h / 24);
        return d ? d + "D " + h % 24 + "H" : h ? h + "H " + m % 60 + "M" : m + "M";
    }
    function short(seconds) {
        if (!seconds || seconds <= 0)
            return "";
        // round first
        const total = Math.round(seconds / 60);
        const h = Math.floor(total / 60);
        const m = total % 60;
        return h > 0 ? h + "h " + m + "m" : m + "m";
    }

    readonly property string detail: full ? "Fully charged"
        : charging ? (duration(dev?.timeToFull) ? duration(dev.timeToFull) + " until full" : "Charging")
        : duration(dev?.timeToEmpty) ? duration(dev.timeToEmpty) + " left" : "On battery"

    DropPanel {
        title: root.battery ? "Battery" : "Power"
        open: root.open
        anchorItem: root.parent
        // covert: wider, for the title beside the tabs
        panelWidth: Theme.icons ? 368 : 340
        panelHeight: content.implicitHeight + 28
        onCloseRequested: root.open = false
        hoverOpen: false

        Item {
            id: panel
            anchors.fill: parent

            ColumnLayout {
                id: content
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 16
                spacing: 10

                Item {
                    id: vitals
                    visible: !Theme.icons && root.battery !== null
                    Layout.fillWidth: true
                    implicitHeight: 136
                    readonly property real cut: 14
                    readonly property color ink: root.low ? Theme.fg : Theme.bg

                    SequentialAnimation on opacity {
                        running: root.pct <= 15 && !root.charging && root.open
                        loops: Animation.Infinite
                        onRunningChanged: if (!running) vitals.opacity = 1
                        NumberAnimation { to: 0.55; duration: 500 }
                        NumberAnimation { to: 1; duration: 500 }
                    }

                    ChamferFrame {
                        id: healthFrame
                        anchors.fill: parent
                        cut: vitals.cut
                        cutRight: true
                        strokeWidth: 3
                        stroke: Theme.fg
                        fill: root.statusColor
                    }

                    Canvas {
                        id: ecg
                        anchors.fill: parent
                        anchors.margins: 3
                        property real phase: 0
                        // px between beats: faster as it wears
                        readonly property real beat: root.status === "CRITICAL" ? 46 : root.status === "DEGRADED" ? 70 : 104
                        onPhaseChanged: requestPaint()
                        onPaint: {
                            const ctx = getContext("2d");
                            const w = width, h = height, mid = h * 0.66, c = vitals.cut - 2;  // the beat between the top and bottom text
                            ctx.reset();
                            ctx.beginPath();
                            ctx.moveTo(0, 0); ctx.lineTo(w, 0); ctx.lineTo(w, h - c); ctx.lineTo(w - c, h); ctx.lineTo(0, h);
                            ctx.closePath();
                            ctx.clip();
                            ctx.strokeStyle = "rgba(0,0,0,0.14)";
                            ctx.lineWidth = 1;
                            for (let x = 0; x < w; x += 12) { ctx.beginPath(); ctx.moveTo(x + 0.5, 0); ctx.lineTo(x + 0.5, h); ctx.stroke(); }
                            for (let y = 0; y < h; y += 12) { ctx.beginPath(); ctx.moveTo(0, y + 0.5); ctx.lineTo(w, y + 0.5); ctx.stroke(); }
                            // white, except black on yellow
                            ctx.strokeStyle = root.pct > 70 || root.low ? "#ffffff" : String(Theme.bg);
                            ctx.lineWidth = 2;
                            ctx.beginPath();
                            for (let x = 0; x <= w; x += 2) {
                                const t = ((x + phase) % beat + beat) % beat;
                                let y = mid;
                                if (t > 8 && t < 14) y = mid - 4;
                                else if (t >= 18 && t < 21) y = mid + 6;
                                else if (t >= 21 && t < 25) y = mid - 34;
                                else if (t >= 25 && t < 28) y = mid + 10;
                                else if (t >= 36 && t < 44) y = mid - 6;
                                if (x === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y);
                            }
                            ctx.stroke();
                        }
                        Timer {
                            running: root.open
                            interval: 50
                            repeat: true
                            onTriggered: ecg.phase += 3
                        }
                    }
                    Column {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.leftMargin: 10
                        anchors.topMargin: 6
                        spacing: -2
                        BarText {
                            text: Math.round(root.pct) + "%"
                            color: vitals.ink
                            font.family: Theme.pixelFont
                            font.pixelSize: 26
                            font.letterSpacing: 1
                        }
                        BarText {
                            text: root.full ? "ON MAINS"
                                : ((root.charging ? root.short(root.dev?.timeToFull) : root.short(root.dev?.timeToEmpty)).toUpperCase()
                                   + (root.charging ? " TO FULL" : " LEFT")).trim()
                            color: vitals.ink
                            font.pixelSize: Theme.fontSize - 2
                            font.letterSpacing: 1
                        }
                    }
                    BarText {
                        visible: Math.abs(root.dev?.changeRate ?? 0) > 0.05
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.rightMargin: vitals.cut + 6
                        anchors.bottomMargin: 6
                        text: (root.charging ? "+" : "−") + Math.abs(root.dev?.changeRate ?? 0).toFixed(1) + " W"
                        color: vitals.ink
                        font.pixelSize: Theme.fontSize
                        font.letterSpacing: 1
                    }
                    // clear of the cut corner
                    BarText {
                        anchors.left: parent.left
                        anchors.bottom: parent.bottom
                        anchors.leftMargin: 10
                        anchors.bottomMargin: 6
                        text: Theme.english ? "✚ BATTERY" : "✚ 電池"
                        color: root.low ? Theme.fg : Theme.bg
                        font.family: Theme.english ? Theme.font : "Noto Sans CJK JP"
                        font.weight: Font.Bold
                        font.pixelSize: Theme.english ? Theme.fontSize : Theme.fontSize + 4
                    }
                    Column {
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.rightMargin: 10
                        anchors.topMargin: 6
                        spacing: -2
                        BarText {
                            anchors.right: parent.right
                            text: root.status
                            color: root.low ? Theme.fg : Theme.bg
                            font.family: Theme.pixelFont
                            font.pixelSize: 26
                            font.letterSpacing: 1
                        }
                        BarText {
                            anchors.right: parent.right
                            text: root.health > 0 ? Math.round(root.health) + "% CAPACITY" : "NO HEALTH DATA"
                            color: root.low ? Theme.fg : Theme.bg
                            font.pixelSize: Theme.fontSize - 2
                            font.letterSpacing: 1
                        }
                    }
                }

                // no battery: the box follows the machine (beat from CPU load, spike from temperature, uptime counting up)
                Item {
                    id: mains
                    visible: !Theme.icons && root.battery === null
                    Layout.fillWidth: true
                    implicitHeight: 136
                    readonly property real cut: 14
                    property real beat: 104 - 58 * Math.max(0, Math.min(1, Sys.cpuLoad))
                    Behavior on beat {
                        NumberAnimation { duration: 1500; easing.type: Easing.InOutSine }
                    }
                    readonly property real lift: 0.8 + 0.45 * Math.max(0, Math.min(1, (Sys.temp - 40) / 50))

                    ChamferFrame {
                        anchors.fill: parent
                        cut: mains.cut
                        cutRight: true
                        strokeWidth: 3
                        stroke: Theme.fg
                        fill: Theme.cyan
                    }
                    Canvas {
                        id: sine
                        anchors.fill: parent
                        anchors.margins: 3
                        property real phase: 0
                        onPhaseChanged: requestPaint()
                        onPaint: {
                            const ctx = getContext("2d");
                            const w = width, h = height, mid = h * 0.66, c = mains.cut - 2, beat = mains.beat, k = mains.lift;
                            ctx.reset();
                            ctx.beginPath();
                            ctx.moveTo(0, 0); ctx.lineTo(w, 0); ctx.lineTo(w, h - c); ctx.lineTo(w - c, h); ctx.lineTo(0, h);
                            ctx.closePath();
                            ctx.clip();
                            ctx.strokeStyle = "rgba(0,0,0,0.14)";
                            ctx.lineWidth = 1;
                            for (let x = 0; x < w; x += 12) { ctx.beginPath(); ctx.moveTo(x + 0.5, 0); ctx.lineTo(x + 0.5, h); ctx.stroke(); }
                            for (let y = 0; y < h; y += 12) { ctx.beginPath(); ctx.moveTo(0, y + 0.5); ctx.lineTo(w, y + 0.5); ctx.stroke(); }
                            ctx.strokeStyle = "#ffffff";
                            ctx.lineWidth = 2;
                            ctx.beginPath();
                            for (let x = 0; x <= w; x += 2) {
                                const t = ((x + phase) % beat + beat) % beat;
                                let y = mid;
                                if (t > 8 && t < 14) y = mid - 4;
                                else if (t >= 18 && t < 21) y = mid + 6;
                                else if (t >= 21 && t < 25) y = mid - 34 * k;
                                else if (t >= 25 && t < 28) y = mid + 10;
                                else if (t >= 36 && t < 44) y = mid - 6;
                                if (x === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y);
                            }
                            ctx.stroke();
                        }
                        Timer {
                            running: root.open && mains.visible
                            interval: 50
                            repeat: true
                            onTriggered: sine.phase += 3
                        }
                    }
                    Column {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.leftMargin: 10
                        anchors.topMargin: 6
                        spacing: -2
                        BarText {
                            text: root.grid(Sys.uptime)
                            color: Theme.bg
                            font.family: Theme.pixelFont
                            font.pixelSize: 26
                            font.letterSpacing: 1
                        }
                        BarText {
                            text: "ON GRID"
                            color: Theme.bg
                            font.pixelSize: Theme.fontSize - 2
                            font.letterSpacing: 1
                        }
                    }
                    Column {
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.rightMargin: 10
                        anchors.topMargin: 6
                        spacing: -2
                        BarText {
                            anchors.right: parent.right
                            text: "TETHERED"
                            color: Theme.bg
                            font.family: Theme.pixelFont
                            font.pixelSize: 26
                            font.letterSpacing: 1
                        }
                        BarText {
                            anchors.right: parent.right
                            text: Sys.temp > 0 ? "CPU " + Math.round(Sys.temp) + "°C" : "NO SENSOR"
                            color: Theme.bg
                            font.pixelSize: Theme.fontSize - 2
                            font.letterSpacing: 1
                        }
                    }
                    BarText {
                        anchors.left: parent.left
                        anchors.bottom: parent.bottom
                        anchors.leftMargin: 10
                        anchors.bottomMargin: 6
                        text: Theme.english ? "✚ WIRED" : "✚ 有線"
                        color: Theme.bg
                        font.family: Theme.english ? Theme.font : "Noto Sans CJK JP"
                        font.weight: Font.Bold
                        font.pixelSize: Theme.english ? Theme.fontSize : Theme.fontSize + 4
                    }
                    BarText {
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.rightMargin: mains.cut + 6
                        anchors.bottomMargin: 6
                        text: "LOAD " + Math.round(Sys.cpuLoad * 100) + "%"
                        color: Theme.bg
                        font.pixelSize: Theme.fontSize
                        font.letterSpacing: 1
                    }
                }

                // covert: three counters (charge, health, time / source)
                RowLayout {
                    visible: Theme.icons
                    Layout.fillWidth: true
                    Layout.topMargin: 12
                    Layout.bottomMargin: 6
                    spacing: 18
                    Repeater {
                        model: root.battery === null ? [
                            { label: "ON GRID", value: root.grid(Sys.uptime), icon: 0xf06a5, tone: Theme.fg },
                            { label: "CPU TEMP", value: Sys.temp > 0 ? Math.round(Sys.temp) + "°C" : "—", icon: 0xf050f,
                              tone: Sys.critical ? Theme.bad : Sys.hot ? Theme.caution : Theme.fg },
                            { label: "CPU LOAD", value: Math.round(Sys.cpuLoad * 100) + "%", icon: 0xf061a, tone: Theme.fg }
                        ] : [
                            { label: "CHARGE", value: Math.round(root.pct) + "%",
                              icon: root.charging ? 0xf0084 : root.pct >= 95 ? 0xf0079 : root.pct < 5 ? 0xf008e : 0xf007a + Math.min(8, Math.floor(root.pct / 10) - 1 < 0 ? 0 : Math.floor(root.pct / 10) - 1),
                              tone: root.full || root.charging ? Theme.fg : root.pct <= 15 ? Theme.bad : root.pct < 30 ? Theme.caution : Theme.batteryOk },
                            { label: "CELL HEALTH", value: root.health > 0 ? Math.round(root.health) + "%" : "—", icon: 0xf05f6,
                              tone: root.status === "CRITICAL" ? Theme.bad : root.status === "DEGRADED" ? Theme.caution : Theme.fg },
                            { label: root.full ? "WALL POWER" : root.charging ? "UNTIL FULL" : "RUNTIME LEFT",
                              value: root.full ? "AC" : (root.charging ? root.short(root.dev?.timeToFull) : root.short(root.dev?.timeToEmpty)) || "—",
                              icon: root.full ? 0xf06a5 : root.charging ? 0xf051f : 0xf0150,
                              tone: Theme.fg }
                        ]
                        ColumnLayout {
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            spacing: 6
                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: modelData.value
                                color: modelData.tone
                                font.family: Theme.font
                                font.pixelSize: 30
                                font.weight: Font.Light
                            }
                            Row {
                                Layout.alignment: Qt.AlignHCenter
                                spacing: 6
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: Theme.glyph(modelData.icon)
                                    color: Theme.muted
                                    font.family: Theme.iconFont
                                    font.pixelSize: 13
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modelData.label
                                    color: Theme.muted
                                    font.family: Theme.font
                                    font.pixelSize: 10
                                    font.letterSpacing: 2
                                }
                            }
                        }
                    }
                }
                // covert: the charge as a health bar
                Item {
                    visible: Theme.icons && root.battery !== null
                    Layout.fillWidth: true
                    Layout.bottomMargin: 6
                    implicitHeight: 18
                    readonly property color tone: root.pct <= 15 ? Theme.bad : root.pct < 30 ? Theme.caution : Theme.good
                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: plus.left
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        height: 6
                        color: Qt.alpha(Theme.fg, 0.12)
                        Rectangle {
                            width: parent.width * Math.max(0, Math.min(1, root.pct / 100))
                            height: parent.height
                            color: parent.parent.tone
                            Behavior on width {
                                NumberAnimation { duration: 400; easing.type: Easing.OutCubic }
                            }
                        }
                    }
                    Text {
                        id: plus
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: "+"
                        color: root.charging ? Theme.good : Theme.muted
                        font.family: Theme.font
                        font.pixelSize: 20
                        font.weight: Font.DemiBold
                    }
                }
                Text {
                    visible: Theme.icons && root.battery !== null && Math.abs(root.dev?.changeRate ?? 0) > 0.05
                    Layout.bottomMargin: 8
                    text: (root.charging ? "+" : "−") + Math.abs(root.dev?.changeRate ?? 0).toFixed(1) + " W  " + (root.charging ? "CHARGING" : "DRAW")
                    color: Theme.muted
                    font.family: Theme.font
                    font.pixelSize: 11
                    font.letterSpacing: 1
                }

                PanelHeading {
                    visible: !Theme.icons
                    Layout.topMargin: 8
                    text: "Power"
                }
                // covert: summary bar, profile tiles, OFF | ON cells
                SummaryBar {
                    Layout.topMargin: 8
                    label: "POWER PROFILE"
                    value: ["POWER SAVER", "BALANCED", "PERFORMANCE"][root.modeIndex]
                }
                Row {
                    visible: Theme.icons
                    Layout.fillWidth: true
                    spacing: 4
                    Repeater {
                        model: root.modes
                        Rectangle {
                            id: ptile
                            required property var modelData
                            required property int index
                            readonly property bool chosen: index === root.modeIndex
                            readonly property bool usable: index !== 2 || PowerProfiles.hasPerformanceProfile
                            width: (parent.width - 8) / 3
                            height: 58
                            opacity: usable ? 1 : 0.4
                            color: chosen ? Theme.select : ptHover.hovered ? Theme.lift : Qt.alpha(Theme.chip, 0.85)
                            border.width: chosen ? 0 : 1
                            border.color: ptHover.hovered ? Theme.fg : Qt.alpha(Theme.fg, 0.1)
                            Behavior on color {
                                ColorAnimation { duration: 140 }
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: 9
                                text: Theme.glyph([0xf032a, 0xf05d1, 0xf0241][ptile.index])
                                font.family: Theme.iconFont
                                font.pixelSize: 20
                                color: ptile.chosen ? Theme.selectFg : Theme.muted
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: 8
                                text: ["POWER SAVER", "BALANCED", "PERFORMANCE"][ptile.index]
                                font.family: Theme.font
                                font.pixelSize: 9
                                font.letterSpacing: 1.5
                                font.weight: ptile.chosen ? Font.DemiBold : Font.Normal
                                color: ptile.chosen ? Theme.selectFg : Theme.soft
                            }
                            HoverHandler {
                                id: ptHover
                                cursorShape: ptile.usable ? Qt.PointingHandCursor : Qt.ArrowCursor
                            }
                            TapHandler {
                                enabled: ptile.usable && !ptile.chosen
                                onTapped: PowerProfiles.profile = ptile.modelData.profile
                            }
                            NavSpot {
                                activate: () => {
                                    if (ptile.usable)
                                        PowerProfiles.profile = ptile.modelData.profile;
                                }
                                adjust: d => root.stepMode(d)
                            }
                        }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: Theme.icons ? 4 : 0
                    spacing: 18

                    Selector {
                        visible: !Theme.icons
                        Layout.alignment: Qt.AlignTop
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 8
                        Breaker {
                            label: "LUCID"
                            note: Lucid.on ? "SCREEN STAYS ON" : "SCREEN MAY SLEEP"
                            on: Lucid.on
                            onFlip: Lucid.on = !Lucid.on
                        }
                        Breaker {
                            label: "DEEP DIVE"
                            note: ServerMode.on ? "NEVER SLEEPS, LID SHUT" : "SYSTEM MAY SLEEP"
                            on: ServerMode.on
                            onFlip: ServerMode.on = !ServerMode.on
                        }
                        Breaker {
                            label: "COVERT"
                            note: Covert.on ? "I NEVER ASKED FOR THIS" : "MAGPIE INTERFACE"
                            on: Covert.on
                            // covert plays its own sound
                            cue: false
                            onFlip: Covert.on = !Covert.on
                        }
                    }
                }

                DisplayControls {
                    Layout.fillWidth: true
                    open: root.open
                }
            }
        }
    }

    component Selector: Item {
        id: sel
        implicitWidth: 120
        implicitHeight: 96
        readonly property var angles: [-50, 0, 50]
        readonly property real cx: width / 2
        readonly property real cy: 60

        Repeater {
            model: root.modes
            Item {
                required property var modelData
                required property int index
                readonly property real a: sel.angles[index] * Math.PI / 180
                readonly property bool chosen: index === root.modeIndex
                readonly property bool usable: index !== 2 || PowerProfiles.hasPerformanceProfile
                Rectangle {
                    x: sel.cx + Math.sin(parent.a) * 30 - 1
                    y: sel.cy - Math.cos(parent.a) * 30 - 4
                    width: 2
                    height: 8
                    rotation: sel.angles[index]
                    color: parent.chosen ? Theme.fg : Theme.border
                }
                BarText {
                    x: sel.cx + Math.sin(parent.a) * 48 - width / 2
                    y: sel.cy - Math.cos(parent.a) * 48 - height / 2
                    text: modelData.label
                    color: parent.chosen ? Theme.fg : parent.usable ? Theme.muted : Theme.dim
                    font.pixelSize: Theme.fontSize - 3
                    font.letterSpacing: 1
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -6
                        enabled: parent.parent.usable
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            Sound.play("knob");
                            PowerProfiles.profile = modelData.profile;
                        }
                    }
                }
            }
        }
        Rectangle {
            x: sel.cx - 22
            y: sel.cy - 22
            width: 44
            height: 44
            radius: 22
            color: Theme.dim
            border.width: 2
            border.color: Theme.border
            rotation: sel.angles[root.modeIndex]
            Behavior on rotation {
                NumberAnimation { duration: 260; easing.type: Easing.OutBack; easing.overshoot: 1.6 }
            }
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 4
                width: 4
                height: 16
                color: Theme.accent
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    Sound.play("knob");
                    const max = PowerProfiles.hasPerformanceProfile ? 3 : 2;
                    PowerProfiles.profile = root.modes[(root.modeIndex + 1) % max].profile;
                }
            }
        }
        // H / L turn it, Enter steps
        NavSpot {
            activate: () => {
                Sound.play("knob");
                const max = PowerProfiles.hasPerformanceProfile ? 3 : 2;
                PowerProfiles.profile = root.modes[(root.modeIndex + 1) % max].profile;
            }
            adjust: d => root.stepMode(d)
        }
    }

    component Breaker: RowLayout {
        id: br
        property string label: ""
        property string note: ""
        property bool on: false
        signal flip
        property bool cue: true
        onFlip: if (cue)
            Sound.cue(on ? "off" : "on")
        Layout.fillWidth: true
        spacing: 8
        // keys: Enter flips, L on, H off. A zero-width slot with the NavSpot stretched over the row
        Item {
            id: brSlot
            Layout.preferredWidth: 0
            Layout.fillHeight: true
            Layout.rightMargin: -br.spacing
            NavSpot {
                id: brSpot
                solid: true
                anchors.fill: undefined
                x: -brSlot.x
                y: -brSlot.y
                width: br.width
                height: br.height
                activate: () => br.flip()
                adjust: d => {
                    if ((d > 0) !== br.on)
                        br.flip();
                }
            }
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            BarText {
                text: br.label
                color: brSpot.boxed ? Theme.selectFg : br.on ? Theme.fg : Theme.muted
                font.pixelSize: Theme.fontSize - 1
                font.letterSpacing: 1
            }
            BarText {
                Layout.fillWidth: true
                text: br.note
                color: brSpot.boxed ? Qt.alpha(Theme.selectFg, 0.65) : Theme.border
                font.pixelSize: Theme.fontSize - 5
                font.letterSpacing: 1
                elide: Text.ElideRight
            }
        }
        StateTag {
            visible: !Theme.icons
            text: br.on ? "ON" : "OFF"
            on: br.on
            clickable: true
            onClicked: {
                Sound.play("latch");
                br.flip();
            }
        }
        Row {
            visible: Theme.icons
            spacing: 2
            Repeater {
                model: [false, true]
                Rectangle {
                    required property bool modelData
                    readonly property bool active: modelData === br.on
                    width: 40
                    height: 22
                    color: active ? Theme.select : cellHover.hovered ? Theme.lift : Qt.alpha(Theme.chip, 0.85)
                    border.width: active ? 0 : 1
                    border.color: cellHover.hovered ? Theme.fg : Qt.alpha(Theme.fg, 0.1)
                    Text {
                        anchors.centerIn: parent
                        text: modelData ? "ON" : "OFF"
                        font.family: Theme.font
                        font.pixelSize: 10
                        font.letterSpacing: 1
                        font.weight: parent.active ? Font.DemiBold : Font.Normal
                        color: parent.active ? Theme.selectFg : Theme.muted
                    }
                    HoverHandler {
                        id: cellHover
                        cursorShape: parent.active ? Qt.ArrowCursor : Qt.PointingHandCursor
                    }
                    TapHandler {
                        enabled: !parent.active
                        onTapped: br.flip()
                    }
                }
            }
        }
    }
}
