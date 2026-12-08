pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Weather from Open-Meteo (no key) for a place you set, never guessed from your IP. Only the place goes out,
// rounded to ~11 km; every 30 min; nothing asked with no place. The place, first found (both watched):
//   ~/.local/state/quickshell/place   "lat, lon [name]", e.g. "25.67, -100.31 Monterrey"
//   <music>/signal/.place            synced from the phone (KASASAGI launcher's WEATHER PLACE)
// Codes are WMO's: icon() and words() map them.
Singleton {
    id: root

    property bool ready: false
    property int temp: 0
    property int code: 0
    property bool day: true
    readonly property string desc: words(code, false)
    property string area: ""
    // exact here (night light and Sun use it); only the rounded one is sent
    property real lat: 0
    property real lon: 0
    property var days: []   // [{ date, max, min, code }]
    // "typed", "phone" or ""
    property string source: ""

    function icon(code, night) {
        if (code === 0 || code === 1) return night ? 0xf0594 : 0xf0599;      // clear
        if (code === 2) return night ? 0xf0f31 : 0xf0595;                    // partly cloudy
        if (code === 3) return 0xf0590;                                      // overcast
        if (code === 45 || code === 48) return 0xf0591;                      // fog
        if (code >= 95) return 0xf067e;                                      // thunder
        if ((code >= 71 && code <= 77) || code === 85 || code === 86) return 0xf0598;   // snow
        return 0xf0597;                                                      // drizzle and rain
    }
    // German for the lock screen
    function words(code, de) {
        const w = code === 0 ? ["CLEAR", "KLAR"]
            : code === 1 || code === 2 ? ["PARTLY CLOUDY", "HEITER"]
            : code === 3 ? ["OVERCAST", "BEWÖLKT"]
            : code === 45 || code === 48 ? ["FOG", "NEBEL"]
            : code >= 51 && code <= 57 ? ["DRIZZLE", "NIESEL"]
            : (code >= 61 && code <= 67) || (code >= 80 && code <= 82) ? ["RAIN", "REGEN"]
            : (code >= 71 && code <= 77) || code === 85 || code === 86 ? ["SNOW", "SCHNEE"]
            : code >= 95 ? ["THUNDERSTORM", "GEWITTER"] : ["", ""];
        return w[de ? 1 : 0];
    }

    readonly property bool night: !day

    function parse(text) {
        const m = (text ?? "").trim().match(/^(-?\d+(?:\.\d+)?)\s*[,\s]\s*(-?\d+(?:\.\d+)?)\s*(.*)$/);
        if (!m)
            return null;
        const la = Number(m[1]), lo = Number(m[2]);
        if (la < -90 || la > 90 || lo < -180 || lo > 180)
            return null;
        return { lat: la, lon: lo, name: m[3].trim() };
    }
    function resolve() {
        let p = null, src = "";
        try { p = parse(typed.text()); src = "typed"; } catch (e) {}
        if (!p) {
            try { p = parse(synced.text()); src = "phone"; } catch (e) {}
        }
        if (!p) {
            source = "";
            lat = 0;
            lon = 0;
            area = "";
            ready = false;
            return;
        }
        const moved = p.lat !== lat || p.lon !== lon;
        source = src;
        lat = p.lat;
        lon = p.lon;
        area = p.name.toUpperCase();
        if (moved || !ready)
            refresh();
    }

    FileView {
        id: typed
        path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/quickshell/place"
        watchChanges: true
        printErrors: false
        onLoaded: root.resolve()
        onLoadFailed: root.resolve()
        onFileChanged: reload()
    }
    FileView {
        id: synced
        path: UserDirs.music + "/signal/.place"
        watchChanges: true
        printErrors: false
        onLoaded: root.resolve()
        onLoadFailed: root.resolve()
        onFileChanged: reload()
    }

    Process {
        id: fetch
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const j = JSON.parse(text);
                    root.temp = Math.round(j.current.temperature_2m);
                    root.code = j.current.weather_code;
                    root.day = j.current.is_day === 1;
                    root.days = j.daily.time.map((d, i) => ({
                        date: d,
                        max: Math.round(j.daily.temperature_2m_max[i]),
                        min: Math.round(j.daily.temperature_2m_min[i]),
                        code: j.daily.weather_code[i]
                    }));
                    root.ready = true;
                } catch (e) {}
            }
        }
    }

    function refresh() {
        if (!source || fetch.running)
            return;
        const url = "https://api.open-meteo.com/v1/forecast?latitude=" + lat.toFixed(1) + "&longitude=" + lon.toFixed(1)
            + "&current=temperature_2m,weather_code,is_day&daily=weather_code,temperature_2m_max,temperature_2m_min"
            + "&timezone=auto&forecast_days=3";
        fetch.command = ["curl", "-sf", "--proto", "=https", "--max-time", "10", url];
        fetch.running = true;
    }

    Timer {
        interval: 30 * 60 * 1000
        running: root.source !== ""
        repeat: true
        onTriggered: root.refresh()
    }
    // booted offline: try again as the network changes (NmEvents), a few seconds after, until it loads
    Connections {
        target: NmEvents
        function onChanged() {
            if (!root.ready)
                online.restart();
        }
    }
    Timer {
        id: online
        interval: 5000
        onTriggered: root.refresh()
    }
    // Open-Meteo down or overloaded: every 2 min until it loads
    Timer {
        interval: 2 * 60 * 1000
        running: !root.ready && root.source !== ""
        repeat: true
        onTriggered: root.refresh()
    }
}
