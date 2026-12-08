pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The backdrop's survey sheet: real elevation around a glaciated range (survey/*.json, built by
// tools/survey.py), a different one each day in survey/index.json's order.
// `qs ipc call survey next|prev|today`; `snow <0..1|off>` (bin/snow).
Singleton {
    id: root

    readonly property string dir: Quickshell.env("HOME") + "/.config/quickshell/survey/"
    property var ids: []
    // local days since the epoch: changes at midnight
    property int day: 0
    property int shift: 0
    readonly property string currentId: ids.length ? ids[((day + shift) % ids.length + ids.length) % ids.length] : ""
    // heights as an Int16Array (row by row, w x h, metres); null until loaded
    property var sheet: null

    function today(): int {
        const d = new Date();
        return Math.floor((d.getTime() - d.getTimezoneOffset() * 60000) / 86400000);
    }
    Component.onCompleted: day = today()
    Timer {
        interval: 600000
        running: true
        repeat: true
        onTriggered: root.day = root.today()
    }

    function unbase64(t: string): var {
        const abc = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
        const map = {};
        for (let i = 0; i < 64; i++)
            map[abc[i]] = i;
        const n = t.replace(/=+$/, "").length;
        const out = new Uint8Array(Math.floor(n * 3 / 4));
        let o = 0;
        for (let i = 0; i < n; i += 4) {
            const a = map[t[i]], b = map[t[i + 1]], c = map[t[i + 2]] ?? 0, d = map[t[i + 3]] ?? 0;
            const v = (a << 18) | (b << 12) | (c << 6) | d;
            out[o++] = v >> 16 & 255;
            if (o < out.length)
                out[o++] = v >> 8 & 255;
            if (o < out.length)
                out[o++] = v & 255;
        }
        return out;
    }

    FileView {
        path: root.dir + "index.json"
        printErrors: false
        onLoaded: {
            try {
                root.ids = JSON.parse(text());
            } catch (e) {}
        }
    }
    FileView {
        path: root.currentId ? root.dir + root.currentId + ".json" : ""
        printErrors: false
        onLoaded: {
            try {
                const s = JSON.parse(text());
                const raw = root.unbase64(s.heights);
                const z = new Int16Array(raw.length >> 1);
                for (let i = 0; i < z.length; i++) {
                    const v = raw[2 * i] | (raw[2 * i + 1] << 8);
                    z[i] = v > 32767 ? v - 65536 : v;
                }
                s.z = z;
                delete s.heights;
                root.sheet = s;
            } catch (e) {
                console.warn("survey:", e);
            }
        }
    }

    // ---------------------------------------------------------------- the site's live weather
    // Open-Meteo every 20 min, only the site's coordinates sent. Feeds snow (0..1), rain (0..1), cloud (0..1),
    // wind (km/h, + is east = right on the render), haze (0..1) and the title block. Offline: clear, still air.
    property var wx: null
    // by hand, over the live weather until cleared; -1 none
    property real snowOverride: -1
    readonly property real snow: {
        if (snowOverride >= 0)
            return snowOverride;
        if (!wx)
            return 0;
        const c = wx.code;
        let s = { 71: 0.35, 73: 0.6, 75: 0.9, 77: 0.3, 85: 0.5, 86: 0.85 }[c] ?? 0;
        // snowfall in cm/h counts too (snow under another code)
        s = Math.max(s, Math.min(1, wx.snowfall > 0 ? 0.25 + wx.snowfall * 0.6 : 0));
        // wind on falling snow makes a storm
        if (s > 0 && wx.wind > 35)
            s = Math.min(1, s + 0.15);
        return s;
    }
    // rain as measured (mm/h), drizzle by its code; none while it snows (snow takes the sky)
    readonly property real rain: {
        if (!wx || snow > 0)
            return 0;
        const mm = wx.rain;
        const coded = wx.code >= 51 && wx.code <= 67 || wx.code >= 80 && wx.code <= 82 || wx.code >= 95;
        return mm > 0 ? Math.min(1, 0.2 + mm * 0.25) : coded ? 0.2 : 0;
    }
    // the sky's cover as measured, 0 clear .. 1 overcast
    readonly property real cloud: wx ? Math.max(0, Math.min(1, wx.cloud / 100)) : 0
    readonly property real wind: wx ? -Math.sin(wx.dir * Math.PI / 180) * wx.wind : 0
    readonly property real haze: {
        if (!wx)
            return 0;
        let h = wx.vis < 500 ? 0.85 : wx.vis < 2000 ? 0.6 : wx.vis < 8000 ? 0.3 : 0;
        if (wx.code === 45 || wx.code === 48)
            h = Math.max(h, 0.5);
        if (snow > 0.8 && wx.wind > 35)
            h = Math.max(h, 0.7);
        if (snowOverride >= 0.8)
            h = Math.max(h, (snowOverride - 0.6) * 1.5);
        return h;
    }
    // from the last three days' snowfall: 0 dry (rock shows) .. 1 buried; 0 until data arrives
    property real liveFresh: 0
    property real freshOverride: -1
    readonly property real fresh: freshOverride >= 0 ? freshOverride : liveFresh
    // cm over the last three days; -1 unknown
    property real snowRecent: -1
    readonly property bool storm: snow > 0.8 && !!wx && wx.wind > 35
    readonly property string weather: {
        if (!wx)
            return "--";
        const c = wx.code;
        return storm ? "SCHNEESTURM"
            : c === 75 || c === 86 ? "STARKER SCHNEEFALL" : c === 73 ? "SCHNEEFALL" : c === 71 || c === 77 ? "LEICHTER SCHNEE"
            : c === 85 ? "SCHNEESCHAUER" : c === 45 || c === 48 ? "NEBEL" : c >= 95 ? "GEWITTER"
            : c >= 51 && c <= 67 || c >= 80 && c <= 82 ? "REGEN" : c === 3 ? "BEDECKT" : c === 1 || c === 2 ? "WOLKIG" : "KLAR";
    }
    readonly property string temperature: {
        if (!wx)
            return "--";
        const t = Math.round(wx.temp);
        return (t < 0 ? "−" + -t : t) + " °C";
    }
    readonly property string windSpeed: wx ? Math.round(wx.wind) + " KM/H" : "--"
    readonly property string freshSnow: snowRecent < 0 ? "--" : snowRecent < 0.5 ? "0 CM" : Math.round(snowRecent) + " CM"
    readonly property string conditions: weather + " · " + temperature + " · WIND " + windSpeed

    Process {
        id: wxFetch
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const j = JSON.parse(text);
                    const c = j.current;
                    // oldest first: three past days and today
                    const d = j.daily?.snowfall_sum ?? [];
                    if (d.length >= 4)
                        root.liveFresh = Math.min(1, ((d[1] ?? 0) * 0.5 + (d[2] ?? 0) + (d[3] ?? 0)) / 25);
                    if (d.length >= 4)
                        root.snowRecent = (d[1] ?? 0) + (d[2] ?? 0) + (d[3] ?? 0);
                    root.wx = { code: c.weather_code, temp: c.temperature_2m, snowfall: c.snowfall ?? 0,
                        wind: c.wind_speed_10m ?? 0, dir: c.wind_direction_10m ?? 0, vis: c.visibility ?? 50000,
                        rain: (c.rain ?? 0) + (c.showers ?? 0), cloud: c.cloud_cover ?? 0 };
                } catch (e) {}
            }
        }
    }
    function fetchWeather(): void {
        const s = sheet;
        if (!s || wxFetch.running)
            return;
        const lat = (s.north + s.south) / 2, lon = (s.west + s.east) / 2;
        wxFetch.command = ["curl", "-sf", "--proto", "=https", "--max-time", "10",
            "https://api.open-meteo.com/v1/forecast?latitude=" + lat.toFixed(2) + "&longitude=" + lon.toFixed(2)
            + "&current=temperature_2m,weather_code,snowfall,rain,showers,cloud_cover,wind_speed_10m,wind_direction_10m,visibility"
            + "&daily=snowfall_sum&past_days=3&forecast_days=1&timezone=auto"];
        wxFetch.running = true;
    }
    onSheetChanged: {
        wx = null;
        liveFresh = 0;
        fetchWeather();
        fetchSnowline();
    }

    // ---------------------------------------------------------------- the snowline, measured
    // tools/snowline.py: NASA's MODIS snow cover against the sheet's heights, every 20 min (new passes land daily),
    // its climatic figure when clouds hide it. Metres; null: no snow on the sheet. The shader lays snow above it
    property var liveSnowLine: null
    property string liveSnowSource: ""
    // by hand: metres, or NaN for none
    property real lineOverride: NaN
    readonly property var snowLine: isNaN(lineOverride) ? liveSnowLine : lineOverride
    readonly property string snowSource: isNaN(lineOverride) ? liveSnowSource : "by hand"
    Process {
        id: snowFetch
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const j = JSON.parse(text);
                    root.liveSnowLine = j.line;
                    root.liveSnowSource = j.source + (j.day ? " " + j.day : "");
                } catch (e) {}
            }
        }
    }
    function fetchSnowline(): void {
        if (!currentId || snowFetch.running)
            return;
        snowFetch.command = ["python3", Quickshell.env("HOME") + "/.config/quickshell/tools/snowline.py", currentId];
        snowFetch.running = true;
    }
    Timer {
        interval: 20 * 60 * 1000
        running: true
        repeat: true
        onTriggered: {
            root.fetchWeather();
            root.fetchSnowline();
        }
    }
    // booted offline: try again as the network changes (NmEvents), a few seconds after, while the weather is missing
    Connections {
        target: NmEvents
        function onChanged() {
            if (!root.wx)
                online.restart();
        }
    }
    Timer {
        id: online
        interval: 5000
        onTriggered: {
            root.fetchWeather();
            root.fetchSnowline();
        }
    }
    // Open-Meteo down or overloaded: every 2 min until the weather loads
    Timer {
        interval: 2 * 60 * 1000
        running: !root.wx && root.sheet !== null
        repeat: true
        onTriggered: root.fetchWeather()
    }

    IpcHandler {
        target: "survey"
        function next(): void {
            root.shift++;
        }
        function prev(): void {
            root.shift--;
        }
        function today(): void {
            root.shift = 0;
        }
        function current(): string {
            return root.currentId;
        }
        // the snowfall by hand; "off" or "live" returns all three (snowfall, line, fresh) to the live weather
        function snow(level: string): string {
            const v = Number(level);
            const live = /^(off|live)$/i.test(level);
            root.snowOverride = live || isNaN(v) ? -1 : Math.max(0, Math.min(1, v));
            if (live) {
                root.lineOverride = NaN;
                root.freshOverride = -1;
            }
            return root.snowOverride < 0 ? "snow: live (" + root.snow.toFixed(2) + ")" : "snow: " + root.snow.toFixed(2) + " (by hand)";
        }
        // the snowline by hand, in metres; "off" back to the measured one
        function snowline(metres: string): string {
            const v = Number(metres);
            root.lineOverride = /^(off|live)$/i.test(metres) || metres === "" || isNaN(v) ? NaN : Math.round(v);
            return "snowline: " + (root.snowLine === null ? "none" : root.snowLine + " m") + " (" + root.snowSource + ")";
        }
        // fresh snow by hand, 0 dry .. 1 buried; "off" back to the last days' snowfall
        function freshness(level: string): string {
            const v = Number(level);
            root.freshOverride = /^(off|live)$/i.test(level) || level === "" || isNaN(v) ? -1 : Math.max(0, Math.min(1, v));
            return "fresh: " + root.fresh.toFixed(2) + (root.freshOverride < 0 ? " (live)" : " (by hand)");
        }
        function weather(): string {
            return root.conditions + " · snowline " + (root.snowLine === null ? "none" : root.snowLine + " m") + " (" + root.snowSource + ")" + " · fresh " + root.fresh.toFixed(2) + " · snow " + root.snow.toFixed(2) + " · wind " + root.wind.toFixed(0) + " · haze " + root.haze.toFixed(2);
        }
    }
}
