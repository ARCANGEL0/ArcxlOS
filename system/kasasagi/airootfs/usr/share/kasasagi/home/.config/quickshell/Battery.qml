import QtQuick
import Quickshell
import Quickshell.Services.UPower

// Bar battery readout: five level blocks + percent (covert: its own icon). Click: BatteryPanel.
// No battery (desktop, VM) shows a plug on cyan. Colours and thresholds are the properties below.
BarText {
    id: bat
    property bool onAccent: false
    readonly property var dev: UPower.displayDevice
    // UPower gives 0..1 or 0..100
    readonly property real pct: dev ? (dev.percentage <= 1 ? dev.percentage * 100 : dev.percentage) : 0
    readonly property bool charging: dev?.state === UPowerDeviceState.Charging
    readonly property bool full: dev?.state === UPowerDeviceState.FullyCharged
    readonly property bool present: dev?.isLaptopBattery ?? false

    property bool interactive: true

    readonly property color levelColor: pct > 70 ? Theme.cyan : pct >= 30 ? Theme.warn : Theme.danger

    HitArea {
        id: tipArea
        enabled: bat.interactive
        onClicked: panel.open = !panel.open
    }

    BatteryPanel {
        id: panel
        screen: bat.interactive ? (bat.QsWindow.window?.screen ?? null) : null
    }

    // `qs ipc call battery toggle` (Panels.qml): opens on the focused screen, closes elsewhere
    Connections {
        target: Panels
        function onBattery(action) {
            if (!bat.interactive)
                return;
            const here = bat.QsWindow.window?.screen?.name === Theme.focusedScreen?.name;
            panel.open = here && !panel.open;
        }
    }

    // Font Awesome battery, empty .. full
    readonly property var levels: [0xf244, 0xf243, 0xf242, 0xf241, 0xf240]

    readonly property int segments: 5
    readonly property int lit: full ? segments : Math.ceil(pct / 100 * segments)
    leftPadding: !present ? (Theme.quietFull ? 20 : 0) : Theme.quietFull ? 32 : segments * 7 + 6
    text: !present ? (Theme.quietFull ? "" : Theme.glyph(0xf06a5) + " AC") : (full ? "full"
        : (charging ? Theme.glyph(0xf0e7) + " " : "") + Math.round(pct) + "%")
    // text on a block: black on light fills, white on dark; covert: grey full, white charging, then by charge
    readonly property color covertColor: full ? Theme.muted : charging ? Theme.fg : pct <= 15 ? Theme.bad : pct < 30 ? Theme.caution : Theme.batteryOk
    color: !present ? (Theme.quietFull ? Theme.muted : onAccent ? Theme.bg : Theme.fg)
        : Theme.quietFull ? covertColor : onAccent ? (charging || full || pct >= 30 ? Theme.bg : Theme.fg) : levelColor

    // covert: a battery icon filled to the charge; a plug on mains
    Text {
        visible: Theme.quietFull && !bat.present
        anchors.verticalCenter: parent.verticalCenter
        text: String.fromCodePoint(0xf06a5)
        color: bat.color
        font.family: Theme.iconFont
        font.pixelSize: 16
    }
    Item {
        visible: Theme.quietFull && bat.present
        anchors.verticalCenter: parent.verticalCenter
        width: 26
        height: 12
        Rectangle {
            width: 23
            height: 12
            radius: 2.5
            color: "transparent"
            border.width: 1.5
            border.color: bat.color
        }
        Rectangle {
            x: 23.5
            y: 3.5
            width: 2
            height: 5
            radius: 1
            color: bat.color
        }
        Rectangle {
            x: 3
            y: 3
            height: 6
            width: Math.max(1.5, 17 * (bat.full ? 1 : Math.min(1, bat.pct / 100)))
            radius: 1
            color: bat.color
            Behavior on width {
                NumberAnimation { duration: 400; easing.type: Easing.OutCubic }
            }
        }
    }

    Row {
        visible: !Theme.quietFull && bat.present
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2
        Repeater {
            model: bat.segments
            delegate: Rectangle {
                required property int index
                width: 5
                height: 12
                color: bat.color
                opacity: index < bat.lit ? 1 : 0.25
            }
        }
    }

    // blinks below 15% while discharging
    SequentialAnimation on opacity {
        running: bat.present && !bat.charging && bat.pct <= 15
        loops: Animation.Infinite
        onRunningChanged: if (!running) bat.opacity = 1
        NumberAnimation { to: 0.3; duration: 600 }
        NumberAnimation { to: 1; duration: 600 }
    }

    // covert: hover tooltip
    HoverTip {
        suppress: panel.open
        target: tipArea
        text: !bat.present ? "Power · AC" : "Battery · " + Math.round(bat.pct) + "%" + (bat.charging ? " · CHARGING" : bat.full ? " · FULL" : "")
        hints: [["CLICK", bat.present ? "Battery and display" : "Power and display"]]
    }
}
