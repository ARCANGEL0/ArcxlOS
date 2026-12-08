import QtQuick
import Quickshell
import Quickshell.Services.UPower

// Battery sounds, once per event (the bar item exists per screen, so this lives on its own): charger in / out,
// full, critical (below 15%, again at 5%, with a notification).
Scope {
    id: root

    readonly property var dev: UPower.displayDevice
    readonly property real pct: dev ? (dev.percentage <= 1 ? dev.percentage * 100 : dev.percentage) : 100
    readonly property bool onBattery: dev?.state === UPowerDeviceState.Discharging
    readonly property bool plugged: dev?.state === UPowerDeviceState.Charging || dev?.state === UPowerDeviceState.FullyCharged || dev?.state === UPowerDeviceState.PendingCharge
    readonly property bool full: dev?.state === UPowerDeviceState.FullyCharged

    // skip the first readings
    property bool ready: false
    Timer {
        interval: 3000
        running: true
        onTriggered: root.ready = true
    }

    onPluggedChanged: if (ready && dev?.isPresent)
        Sound.play(plugged ? "plug" : "unplug")
    onFullChanged: if (ready && full)
        Sound.play("full")

    property int warned: 100
    onPctChanged: {
        if (!onBattery || !ready) {
            if (!onBattery)
                warned = 100;
            return;
        }
        const level = pct <= 5 ? 5 : pct <= 15 ? 15 : 100;
        if (level < warned) {
            warned = level;
            Sound.play("lowbat");
            // critical at 5%, so it stays until dismissed
            Quickshell.execDetached(level === 5
                ? ["notify-send", "-a", "WHISTLER", "-u", "critical", Theme.ice ? "POWER CRITICAL" : "BATTERY CRITICAL", Math.round(pct) + "% left. Plug the charger in now."]
                : ["notify-send", "-a", "WHISTLER", "-u", "normal", Theme.ice ? "POWER LOW" : "LOW BATTERY", Math.round(pct) + "% left. Plug the charger in."]);
        }
    }
    onOnBatteryChanged: if (!onBattery) warned = 100
}
