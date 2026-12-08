pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Day or night at the weather's place, from the sun's height; 07:00-19:00 without one.
// `qs ipc call sun night|day|auto` forces it.
Singleton {
    id: root

    property string forced: "auto"
    property bool night: false

    function elevation(now, lat, lon) {
        const rad = Math.PI / 180;
        const start = Date.UTC(now.getUTCFullYear(), 0, 0);
        const day = Math.floor((now.getTime() - start) / 86400000);
        const hours = now.getUTCHours() + now.getUTCMinutes() / 60;
        const g = 2 * Math.PI / 365 * (day - 1 + (hours - 12) / 24);
        const eq = 229.18 * (0.000075 + 0.001868 * Math.cos(g) - 0.032077 * Math.sin(g) - 0.014615 * Math.cos(2 * g) - 0.040849 * Math.sin(2 * g));
        const decl = 0.006918 - 0.399912 * Math.cos(g) + 0.070257 * Math.sin(g) - 0.006758 * Math.cos(2 * g) + 0.000907 * Math.sin(2 * g) - 0.002697 * Math.cos(3 * g) + 0.00148 * Math.sin(3 * g);
        const tst = hours * 60 + eq + 4 * lon;
        const ha = (tst / 4 - 180) * rad;
        const sinEl = Math.sin(lat * rad) * Math.sin(decl) + Math.cos(lat * rad) * Math.cos(decl) * Math.cos(ha);
        return Math.asin(Math.max(-1, Math.min(1, sinEl))) / rad;
    }

    function update() {
        if (forced !== "auto") {
            night = forced === "night";
            return;
        }
        const now = new Date();
        if (Weather.lat === 0 && Weather.lon === 0)
            night = now.getHours() < 7 || now.getHours() >= 19;
        else
            night = elevation(now, Weather.lat, Weather.lon) < -0.833;
    }

    onForcedChanged: update()
    Connections {
        target: Weather
        function onLatChanged() { root.update(); }
        function onLonChanged() { root.update(); }
    }
    Timer {
        interval: 60000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.update()
    }

    IpcHandler {
        target: "sun"
        function night(): void { root.forced = "night"; }
        function day(): void { root.forced = "day"; }
        function auto(): void { root.forced = "auto"; }
    }
}
