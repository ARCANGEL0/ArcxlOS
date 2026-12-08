pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Preferences from the battery panel (DisplayControls), saved in ~/.local/state/quickshell/settings.json.
// Night light: off / auto (sunset to sunrise, Sun.qml) / on, and its warmth; runs hyprsunset while warm.
Singleton {
    id: root

    property string nightMode: "off"     // "off" | "auto" | "on"
    property int nightTemp: 4500         // kelvin at night (6500 = neutral; 4500 is gammastep's default)
    property bool loaded: false

    FileView {
        id: file
        path: Quickshell.env("HOME") + "/.local/state/quickshell/settings.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const j = JSON.parse(text());
                root.nightMode = ["off", "auto", "on"].includes(j.nightMode) ? j.nightMode : "off";
                root.nightTemp = Math.max(2500, Math.min(6000, j.nightTemp ?? 4500));
            } catch (e) {}
            root.loaded = true;
        }
        onLoadFailed: root.loaded = true
    }

    function save() {
        file.setText(JSON.stringify({ nightMode: nightMode, nightTemp: nightTemp }, null, 2) + "\n");
    }
    function setNightMode(m) {
        nightMode = m;
        save();
    }
    function setNightTemp(k) {
        nightTemp = Math.round(k / 100) * 100;
        saveLater.restart();
    }
    // ---------------------------------------------------------------- night light
    // auto needs the weather's place (Weather.qml)
    readonly property bool hasLocation: Weather.lat !== 0 || Weather.lon !== 0
    readonly property var nightCommand: ["hyprsunset", "-t", String(nightTemp)]
    // 19:00-07:00 without a place
    readonly property bool nightWanted: loaded && (nightMode === "on" || (nightMode === "auto" && Sun.night))

    // restarting hyprsunset for a new temperature, debounced while dragging
    property bool restarting: false
    onNightCommandChanged: if (gamma.running) {
        restarting = true;
        restartLater.restart();
    }
    Timer {
        id: restartLater
        interval: 400
        onTriggered: root.restarting = false
    }
    Timer {
        id: saveLater
        interval: 600
        onTriggered: root.save()
    }

    Process {
        id: gamma
        running: root.nightWanted && !root.restarting
        // --pdeathsig: dies with the shell, even on SIGKILL
        command: ["setpriv", "--pdeathsig", "TERM", ...root.nightCommand]
    }

    IpcHandler {
        target: "nightlight"
        function off(): void {
            root.setNightMode("off");
        }
        function auto(): void {
            root.setNightMode("auto");
        }
        function on(): void {
            root.setNightMode("on");
        }
        function toggle(): void {
            root.setNightMode(root.nightMode === "off" ? "auto" : "off");
        }
    }
}
