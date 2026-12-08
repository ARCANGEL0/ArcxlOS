pragma Singleton

import QtQuick
import QtQml
import Quickshell
import Quickshell.Io

// The SIGNAL radio's state and controls. Playback lives in radiod.py (signal-radio.service, so music survives
// shell restarts); this talks to its socket (protocol in radiod.py). Stations: signal-stations.json (written
// by tools/sync-signal.mjs); music: <music folder>/signal/<station id>/.
Singleton {
    id: root

    property var signalData: []
    property var _enabled: null
    FileView {
        path: Qt.resolvedUrl("signal-stations.json")
        blockLoading: true
        onLoaded: {
            try {
                root.signalData = JSON.parse(text());
            } catch (e) {
                console.warn("signal-stations.json:", e);
            }
        }
    }
    FileView {
        path: Qt.resolvedUrl("signal-stations-enabled.json")
        blockLoading: true
        onLoaded: {
            try {
                root._enabled = JSON.parse(text());
            } catch (e) {
                console.warn("signal-stations-enabled.json:", e);
            }
        }
    }

    readonly property var stations: _enabled ? signalData.filter(s => _enabled.includes(s.id)) : signalData

    // stations with "glitch": true flicker their name; label() handles it
    property int glitchTick: 0
    Timer {
        interval: 90
        repeat: true
        running: root.stations.some(s => s.glitch)
        onTriggered: root.glitchTick++
    }
    function label(s) {
        const name = s?.name ?? "";
        if (!s?.glitch)
            return name;
        const t = glitchTick;
        const h = x => {
            const v = Math.sin(x * 12.9898) * 43758.5453;
            return v - Math.floor(v);
        };
        const burst = Math.floor(t / 22);
        if (t % 22 >= 1 + Math.floor(h(burst) * 4) || h(burst + 0.5) < 0.25)
            return name;
        const glyphs = "▓▒░█#%/\\<>";
        const out = name.split("");
        for (let i = 0; i < 1 + Math.floor(h(t * 1.7) * 2); i++) {
            const j = Math.floor(h(t * 3.1 + i) * out.length);
            if (out[j] !== " ")
                out[j] = glyphs[Math.floor(h(t * 5.3 + i) * glyphs.length)];
        }
        return out.join("");
    }

    property string stationId: ""
    property string title: ""
    property string artist: ""
    property int volume: 100
    property bool muted: false
    property string egg: ""
    property string flash: ""
    property bool announcing: false
    // a host line, not the station ID
    property bool hostSpeaking: false
    property bool tuning: false
    // from tools/announcers.json
    property string say: ""

    // radiod reads them from disk (.lrc, else tags; tools/lyrics.py fetches ahead). kind: timed, plain,
    // instrumental, none, "". lines: [[seconds, text]]
    property string lyricsKind: ""
    property var lyricLines: []
    property double lyricsT0: 0
    property real lyricsDur: 0
    // C on the panel: spectrum, transcript, cover; kept between openings
    property bool showLyrics: false
    property bool showCover: false
    property string cover: ""
    property real songPos: 0
    Timer {
        interval: 50
        repeat: true
        // the tape's clock too; held while paused
        running: (root.showLyrics && root.on || root.tape !== null && !root.tape.paused) && root.lyricsT0 > 0
        onTriggered: root.songPos = Date.now() / 1000 - root.lyricsT0
    }
    // the night haunt clip is playing (see below)
    property bool haunted: false
    property string noise: ""
    // the transcript typed out as it's spoken (haunt-transcript.json)
    property string feed: ""
    // the haunt as the panels' own lines (see readItems): oldest first, the last one live
    property var feedItems: []
    property double hauntStart: 0
    property var transcript: []
    onHauntedChanged: {
        if (haunted)
            hauntStart = Date.now();
        else {
            feed = "";
            feedItems = [];
        }
    }
    FileView {
        path: Quickshell.env("HOME") + "/.config/quickshell/haunt-transcript.json"
        printErrors: false
        onLoaded: {
            try {
                root.transcript = JSON.parse(text()).events;
            } catch (e) {}
        }
    }
    // the haunt `ms` in as a live feed, "" outside it. WindowTitle uses it too
    function readFeed(ms, width, glyphs = Theme.noise) {
        const ev = transcript;
        if (!ev.length || ms < ev[0][0] || ms > ev[ev.length - 1][0] + 4000)
            return "";
        let out = "", digits = 0, fresh = false;
        for (const e of ev) {
            if (e[0] > ms)
                break;
            const w = e[1];
            if (w.length === 1) {
                if (digits === 0 && out.length)
                    out += "  ";
                else if (digits > 0 && digits % 5 === 0)
                    out += " ";
                out += w;
                digits++;
                fresh = ms - e[0] < 90;
            } else {
                if (out.length)
                    out += "  ";
                const n = Math.min(w.length, Math.floor((ms - e[0]) / 55) + 1);
                out += w.slice(0, n);
                fresh = n < w.length || ms - e[0] < 90;
                digits = 0;
            }
        }
        if (fresh && out.length)
            out = out.slice(0, -1) + glyphs[Math.floor(Math.random() * glyphs.length)];
        const shown = out.length > width ? out.slice(-width) : out;
        return shown + (Math.floor(ms / 260) % 2 ? "█" : " ");
    }

    // the haunt `ms` in as printed lines, [] outside it: a word, or a group of five digits, per line (at most `count`).
    // The last line is live: typed in place as it is spoken, padded to its full width so it never shifts, with a few
    // characters glitched on every call; the earlier ones are whole
    function readItems(ms, count = 5, glyphs = Theme.noise) {
        const ev = transcript;
        if (!ev.length || ms < ev[0][0] || ms > ev[ev.length - 1][0] + 4000)
            return [];
        const items = [];
        let digits = 0;
        for (const e of ev) {
            if (e[0] > ms)
                break;
            const w = e[1];
            if (w.length > 1) {
                items.push({ text: w, total: w.length, at: e[0], word: true });
                digits = 0;
            } else {
                if (digits % 5 === 0)
                    items.push({ text: "", total: 5, at: e[0], word: false });
                const it = items[items.length - 1];
                it.text += w;
                it.at = e[0];
                digits++;
            }
        }
        const live = items[items.length - 1];
        let text = live.text, fresh = ms - live.at < 90;
        if (live.word) {
            const n = Math.min(text.length, Math.floor((ms - live.at) / 55) + 1);
            text = text.slice(0, n);
            fresh = n < live.total || fresh;
        }
        let glitched = "";
        for (let i = 0; i < text.length; i++)
            glitched += (fresh && i === text.length - 1) || Math.random() < 0.06 ? glyphs[Math.floor(Math.random() * glyphs.length)] : text[i];
        const out = items.slice(-count).map(it => it.text);
        out[out.length - 1] = glitched + "\u00a0".repeat(live.total - text.length);
        return out;
    }

    // -1 off
    readonly property int current: stationId ? stations.findIndex(s => s.id === stationId) : -1
    readonly property bool on: current >= 0
    onOnChanged: if (!on && !tape) Sound.play("radio-off")
    readonly property string nowPlaying: title ? (artist ? title + " — " + artist : title) : ""

    // THE TAPE: an album played whole (T on the panel). `tape`: { key, artist, album, year, at, count, no, paused }
    // or null; `albums`: the catalogue, fetched when the lists open
    property var tape: null
    property var albums: []
    property bool tapeView: false
    readonly property bool playing: on || (tape !== null && !tape.paused)
    readonly property var artists: {
        const out = [];
        for (const a of albums) {
            const last = out[out.length - 1];
            if (last && last.name === a.artist)
                last.albums.push(a);
            else
                out.push({ name: a.artist, albums: [a] });
        }
        return out;
    }
    function loadAlbums() { send("albums"); }
    function tapePlay(key, at) { send("tape " + at + " " + key); }
    function tapePause() { send("tape-pause"); }
    function tapeStep(d) { send("tape-step " + d); }

    // the two bands; each lists every station, lowest frequency first
    property string band: "ym"
    readonly property var bands: ["ym", "zm"]
    readonly property var presets: stations.map((s, i) => ({ i, band: s.band, freq: s.freq })).filter(p => p.band === band).sort((a, b) => a.freq - b.freq).map(p => p.i)
    onCurrentChanged: if (current >= 0 && stations[current].band) band = stations[current].band

    // the band meter's scale: the span the band's stations fill, rounded out to whole steps (about six at most),
    // so a station added later never falls off the ends. { lo, hi, step }
    readonly property var meter: {
        const f = stations.filter(s => s.band === band && s.freq).map(s => s.freq);
        if (!f.length)
            return { lo: 0, hi: 1, step: 1 };
        const min = Math.min(...f), max = Math.max(...f);
        const step = [50, 100, 200, 250, 500].find(s => Math.ceil(max / s) - Math.floor(min / s) <= 6) ?? 1000;
        const lo = Math.floor(min / step) * step;
        return { lo, hi: Math.max(Math.ceil(max / step) * step, lo + step), step };
    }
    // [label, 0..1 along the scale] for each major tick
    readonly property var meterLabels: {
        const n = Math.round((meter.hi - meter.lo) / meter.step);
        return Array.from({ length: n + 1 }, (_, i) => [String(meter.lo + i * meter.step), i / n]);
    }
    // where a frequency sits on the scale, 0..1 (clamped)
    function meterPos(freq) {
        return Math.max(0, Math.min(1, (freq - meter.lo) / (meter.hi - meter.lo)));
    }

    property string lastId: ""
    onStationIdChanged: if (stationId) lastId = stationId

    function power() {
        if (on)
            send("off");
        else if (lastId)
            send("tune " + lastId);
        else if (presets.length)
            toggle(presets[0]);
    }

    function nextBand() {
        band = bands[(bands.indexOf(band) + 1) % bands.length];
        if (presets.length)
            toggle(presets[0]);
    }

    onEggChanged: {
        flash = "";
        if (egg)
            flashDelay.restart();
    }
    Timer {
        id: flashDelay
        interval: 2500
        onTriggered: {
            root.flash = "MIDNIGHT SUN";
            flashHold.restart();
        }
    }
    Timer {
        id: flashHold
        interval: 2600
        onTriggered: root.flash = ""
    }

    // haunt easter egg: paranoid on, 00:00-04:00, radio on, focused workspace empty 5 min; once a night.
    // `qs ipc call haunt trigger` forces it.
    property int hour: new Date().getHours()
    readonly property bool emptyFocus: Object.values(Compositor.workspaces).some(w => w.focused && w.windows === 0)
    readonly property bool hauntReady: Paranoid.on && on && !haunted && hour < 4 && emptyFocus && !Theme.ice && Theme.glitch
    // <music folder>/signal/.haunt/haunt.*; none, no haunt
    property string hauntedOn: ""

    function haunt() {
        if (!on || haunted)
            return;
        send("haunt");
        hauntedOn = Qt.formatDate(new Date(), "yyyy-MM-dd");
    }

    Timer {
        interval: 30000
        running: true
        repeat: true
        onTriggered: root.hour = new Date().getHours()
    }
    Timer {
        interval: 300000
        running: root.hauntReady && root.hauntedOn !== Qt.formatDate(new Date(), "yyyy-MM-dd")
        onTriggered: if (root.hauntReady) root.haunt()
    }
    Timer {
        interval: 70
        running: root.haunted
        repeat: true
        onTriggered: {
            const g = "▒░▓█/\\#%01";
            let s = "";
            for (let i = 0; i < 24; i++)
                s += g[Math.floor(Math.random() * g.length)];
            root.noise = s;
            root.feedItems = root.readItems(Date.now() - root.hauntStart);
            root.feed = root.feedItems.length ? root.feedItems[root.feedItems.length - 1] : "";
        }
    }
    IpcHandler {
        target: "haunt"
        function trigger(): void {
            root.haunt();
        }
    }

    // bartmoss easter egg: Johnny takes over the title for 45 s (WindowTitle). `qs ipc call rebel trigger`.
    property bool rebel: false
    property string rebelOn: ""
    // "The Rebel Path" on air in bartmoss, between midnight and 4: once a night
    readonly property bool rebelTrack: Theme.ice && on && hour < 4 && /rebel path/i.test(title)
    onRebelTrackChanged: {
        const today = Qt.formatDate(new Date(), "yyyy-MM-dd");
        if (rebelTrack && rebelOn !== today) {
            rebelOn = today;
            startRebel();
        } else if (!rebelTrack) {
            rebel = false;
        }
    }
    function startRebel() {
        rebel = true;
        rebelHold.restart();
        Sound.play("blackice");
    }
    Timer {
        id: rebelHold
        interval: 45000
        onTriggered: root.rebel = false
    }
    IpcHandler {
        target: "rebel"
        function trigger(): void {
            root.startRebel();
        }
    }

    function send(line) {
        if (!daemon.connected)
            return;
        daemon.write(line + "\n");
        daemon.flush();
    }

    function toggle(i) {
        send(current === i ? "off" : "tune " + stations[i].id);
    }

    function setVolume(v) {
        volume = Math.max(0, Math.min(100, Math.round(v)));
        send("volume " + volume);
    }

    function toggleMute() {
        send("mute");
    }

    function configure() {
        send("voice " + (Sound.enabled ? "on" : "off"));
        send("sfx " + (Sound.enabled && !Sound.quiet ? Sound.volume : 0));
    }

    Connections {
        target: Sound
        function onEnabledChanged() { root.configure(); }
        function onQuietChanged() { root.configure(); }
        function onVolumeChanged() { root.configure(); }
    }

    // radiod's socket; keeps retrying while it's down
    Socket {
        id: daemon
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/signal-radio.sock"
        connected: true
        parser: SplitParser {
            onRead: line => {
                let m;
                try {
                    m = JSON.parse(line);
                } catch (e) {
                    return;
                }
                if (m.type === "ready") {
                    root.configure();
                } else if (m.type === "state") {
                    // the tape first, so the radio going off for it isn't taken as a switch-off
                    root.tape = m.tape ?? null;
                    root.stationId = m.station ?? "";
                    root.title = m.title;
                    root.artist = m.artist;
                    root.volume = m.volume;
                    root.muted = m.muted;
                    root.egg = m.egg ?? "";
                    root.announcing = m.announcing;
                    root.hostSpeaking = m.liner ?? false;
                    root.tuning = m.tuning;
                    root.haunted = m.haunt ?? false;
                    root.say = m.say ?? "";
                } else if (m.type === "cover") {
                    root.cover = m.path ?? "";
                } else if (m.type === "albums") {
                    root.albums = m.albums ?? [];
                } else if (m.type === "lyrics") {
                    root.lyricsKind = m.kind ?? "";
                    root.lyricLines = m.lines ?? [];
                    root.lyricsT0 = m.t0 ?? 0;
                    root.lyricsDur = m.dur ?? 0;
                    root.songPos = root.lyricsT0 > 0 ? Date.now() / 1000 - root.lyricsT0 : 0;
                }
            }
        }
        onConnectionStateChanged: if (!connected) {
            root.stationId = "";
            reconnect.start();
        }
        onError: reconnect.start()
    }

    Timer {
        id: reconnect
        interval: 2000
        onTriggered: if (!daemon.connected) daemon.connected = true
    }
}
