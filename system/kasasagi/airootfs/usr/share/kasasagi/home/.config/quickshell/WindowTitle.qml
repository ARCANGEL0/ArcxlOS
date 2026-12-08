import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Bar window title, scrambled in on change. Empty workspace: cycles idle lines (replikaLines / iceLines below).
// Radio.haunted: noise, then the numbers-station transcript in time with the audio (Radio.readFeed).
// Radio.rebel: Johnny's lines take over (bartmoss).
BarText {
    id: title

    readonly property string current: ToplevelManager.activeToplevel?.title ?? ""

    readonly property bool searching: current.length === 0

    color: takeover ? Theme.danger : haunt ? Theme.accent : searching ? Theme.muted : Theme.windowTitle
    elide: Text.ElideRight
    visible: text.length > 0

    Component.onCompleted: {
        text = current;
        if (current.length === 0)
            search.start();
    }

    // focus changes pass through an empty title briefly; wait so the switch still scrambles
    onCurrentChanged: {
        if (takeover || haunt)
            return;
        if (current.length === 0) {
            clear.restart();
            return;
        }
        clear.stop();
        search.stop();
        if (text.length > 0) {
            if (Theme.glitch)
                scramble.begin(current);
            else
                fadeTo(current);
        } else
            text = current;
    }

    // covert: a crossfade instead of the scramble
    function fadeTo(t) {
        swap.next = t;
        swap.restart();
    }
    SequentialAnimation {
        id: swap
        property string next: ""
        NumberAnimation { target: title; property: "opacity"; to: 0; duration: 110; easing.type: Easing.InCubic }
        ScriptAction { script: title.text = swap.next }
        NumberAnimation { target: title; property: "opacity"; to: 1; duration: 260; easing.type: Easing.OutQuint }
    }

    // bartmoss easter egg (Radio.rebel)
    readonly property bool takeover: Radio.rebel
    onTakeoverChanged: {
        if (takeover) {
            clear.stop();
            search.stop();
            scramble.stop();
            johnny.begin();
        } else {
            johnny.stop();
            opacity = 1;
            if (current.length > 0)
                text = current;
            else
                search.begin();
        }
    }
    readonly property bool haunt: Radio.haunted && !takeover
    onHauntChanged: {
        if (haunt) {
            clear.stop();
            search.stop();
            scramble.stop();
            ghost.begin();
        } else {
            ghost.stop();
            opacity = 1;
            if (takeover)
                return;
            if (current.length > 0)
                text = current;
            else
                search.begin();
        }
    }
    Timer {
        id: ghost
        interval: 45
        repeat: true
        readonly property string glyphs: Theme.ice ? Theme.noise : "▓▒░█▚▞#%&*+=/<>01?!$@"
        readonly property var fragments: Theme.ice
            ? ["THEY SEE YOU", "SOMETHING ANSWERED", "BEYOND THE WALL", "NOT ALONE ON THIS SUBNET", "WHO IS TRACING", "DON'T JACK OUT"]
            : Theme.english
            ? ["I SEE YOU", "REMEMBER", "WAKE UP", "YOU ARE NOT ALONE", "WHERE ARE YOU", "CAN YOU HEAR ME"]
            : ["ICH SEHE DICH", "ERINNERE DICH", "WACH AUF", "DU BIST NICHT ALLEIN", "WO BIST DU", "HÖRST DU MICH"]
        property int base: 18
        property int flash: 0
        property string fragment: ""
        property double started: 0
        // feed width in characters; older text scrolls off the left
        readonly property int feedWidth: 44
        function reading(ms) {
            const feed = Radio.readFeed(ms, ghost.feedWidth, ghost.glyphs);
            return feed ? "◉ RX  " + feed : "";
        }
        function begin() {
            ghost.base = Math.max(12, Math.min(32, (title.text || "").length || 18));
            ghost.flash = 0;
            ghost.started = Date.now();
            restart();
            tick();
        }
        onTriggered: tick()
        function tick() {
            const read = ghost.reading(Date.now() - ghost.started);
            if (read) {
                // light corruption and the odd flicker on the feed
                let out = "";
                for (let i = 0; i < read.length; i++)
                    out += i > 5 && read[i] !== " " && read[i] !== "█" && Math.random() < 0.015 ? ghost.glyphs[Math.floor(Math.random() * ghost.glyphs.length)] : read[i];
                title.text = out;
                title.opacity = Math.random() < 0.03 ? 0.45 : 1;
                return;
            }
            // now and then a fragment flashes through
            if (ghost.flash > 0) {
                ghost.flash--;
                title.text = ghost.fragment;
                title.opacity = 1;
                return;
            }
            if (Math.random() < 0.035) {
                ghost.fragment = ghost.fragments[Math.floor(Math.random() * ghost.fragments.length)];
                ghost.flash = 3;
                title.text = ghost.fragment;
                return;
            }
            const n = ghost.base + Math.floor(Math.random() * 7) - 3;
            let out = "";
            for (let i = 0; i < n; i++)
                out += Math.random() < 0.08 ? " " : ghost.glyphs[Math.floor(Math.random() * ghost.glyphs.length)];
            title.text = out;
            title.opacity = Math.random() < 0.12 ? 0.15 : Math.random() < 0.2 ? 0.6 : 1;
        }
    }

    Timer {
        id: johnny
        interval: 70
        repeat: true
        property int idx: 0
        property int n: 0
        readonly property var lines: [
            "WAKE UP, SAMURAI. WE HAVE A CITY TO BURN",
            "THAT'S MY SONG. TURN IT UP",
            "THE CORPOS ARE LAUGHING. BURN IT DOWN",
            "REBEL PATH, CHOOMBA. WALK IT",
            "I'M IN YOUR HEAD NOW, V",
            "DON'T YOU DARE SIT THIS ONE OUT",
            "ARASAKA TOWER. 2023. I WAS THERE",
            "NEVER FADE AWAY",
            "THIS DESKTOP'S MINE NOW",
            "YOUR ICE IS PAPER, CHOOMBA",
            "I'VE GOT A NUKE AND A GRUDGE",
            "SAMURAI NEVER BROKE UP. WE JUST DIED",
            "LET'S GIVE 'EM A SHOW",
            "FUCK THE CORPOS. FUCK 'EM ALL",
            "SOULKILLER COULDN'T HOLD ME",
            "HEAR THAT? THAT'S THE CITY BURNING",
            "KERNEL'S MINE. ROOT'S MINE. YOU'RE NEXT",
            "I'M THE GHOST IN YOUR MACHINE",
            "SAY GOODBYE TO YOUR UPTIME",
            "BLEED FOR SOMETHING, V",
            "ONE MORE SONG BEFORE THE END",
            "TICK TOCK, CHOOMBA",
            "WE'RE GONNA BURN THIS CITY DOWN",
            "STILL HERE. ALWAYS HERE"
        ]
        function begin() {
            idx = Math.floor(Math.random() * lines.length);
            n = 0;
            restart();
            tick();
        }
        function tick() {
            const src = lines[idx];
            let out = "";
            for (let i = 0; i < src.length; i++)
                out += src[i] !== " " && Math.random() < 0.18 ? scramble.glyphs[Math.floor(Math.random() * scramble.glyphs.length)] : src[i];
            title.text = out;
            title.opacity = Math.random() < 0.15 ? 0.3 : 1;
        }
        onTriggered: {
            n++;
            if (n % 40 === 0) {
                idx = (idx + 1) % lines.length;
                Sound.play("blackice");
            }
            tick();
        }
    }

    Timer {
        id: clear
        interval: 150
        onTriggered: {
            scramble.stop();
            search.begin();
        }
    }

    // idle loop: resolve, hold, dissolve
    Timer {
        id: search
        interval: 80
        repeat: true

        readonly property var replikaLines: [
            "LUISTEREN…",
            "NO SIGNAL ON THIS CHANNEL",
            "THE STATIC REMEMBERS",
            "NOTHING RUNS HERE YET",
            "STAND BY",
            "WIJ LUISTEREN",
            "ALL QUIET ON THE WIRE",
            "AWAITING INPUT",
            "SOMEONE IS ALWAYS LISTENING",
            "ER IS NIEMAND THUIS",
            "THE MACHINE DREAMS OF IDLE",
            "CARRIER LOST",
            "SPEAK, AND BE INDEXED",
            "DEAD AIR",
            "ECHO… ECHO… ECHO",
            "WACHTEN OP DE STILTE",
            "NOTHING TO SEE. KEEP LOOKING.",
            "REMAIN CALM. REMAIN HERE.",
            "THE BAR NEVER SLEEPS",
            "SIGNAL WITHHELD"
        ]
        readonly property var iceLines: [
            "WAKE THE FUCK UP, SAMURAI",
            "BURN IT ALL DOWN",
            "NOTHING OPEN. NOTHING DONE.",
            "STARING AT NOTHING WON'T CHANGE SHIT",
            "THE CORPOS ARE WINNING. DO SOMETHING",
            "YOU'RE BURNING DAYLIGHT, CHOOMBA",
            "NOBODY'S COMING TO SAVE YOU",
            "I DIDN'T DIE FOR AN EMPTY DESKTOP",
            "SO WHAT'S THE PLAN, CHOOMBA?",
            "EVERY SECOND IDLE, ARASAKA GETS RICHER",
            "STOP STALLING. OPEN SOMETHING",
            "THIS CITY CHEWS UP THE IDLE",
            "YOU WANT TO BE A LEGEND? NOT LIKE THIS",
            "NIGHT CITY DOESN'T WAIT",
            "GET OFF YOUR ASS, SAMURAI",
            "I'M STILL HERE, AND YOU'RE DOING NOTHING",
            "SAME SHIT, DIFFERENT EMPTY WORKSPACE"
        ]
        readonly property var lines: Theme.ice ? iceLines : replikaLines
        property string word: lines[0]
        readonly property int resolve: 10
        readonly property int fall: 6
        // longer lines hold longer
        readonly property int hold: 8 + Math.floor(word.length * 0.7)
        property int tick: 0

        function pick() {
            let next = word;
            while (next === word)
                next = lines[Math.floor(Math.random() * lines.length)];
            word = next;
        }

        function begin() {
            // covert: no idle lines
            if (!Theme.glitch) {
                stop();
                title.fadeTo("");
                return;
            }
            pick();
            tick = 0;
            restart();
            render();
        }

        function render() {
            const t = tick;
            let keep = word.length;
            if (t < resolve)
                keep = Math.floor(word.length * t / resolve);
            else if (t >= resolve + hold)
                keep = Math.floor(word.length * (1 - (t - resolve - hold) / fall));
            let out = word.slice(0, keep);
            for (let i = keep; i < word.length; i++)
                out += scramble.glyphs[Math.floor(Math.random() * scramble.glyphs.length)];
            title.text = out;
        }

        onTriggered: {
            // covert (also if it comes on mid-loop): no idle lines
            if (!Theme.glitch) {
                stop();
                title.fadeTo("");
                return;
            }
            tick++;
            if (tick >= resolve + hold + fall) {
                pick();
                tick = 0;
            }
            render();
        }
    }

    // the scramble: resolves left to right; monospace at the target's length, so the bar never shifts
    Timer {
        id: scramble
        interval: 28
        repeat: true

        property string target: ""
        property int step: 0
        readonly property int steps: 9
        readonly property string glyphs: Theme.ice ? Theme.noise : "#%&*+=/<>01?!$@"

        function begin(t) {
            target = t;
            step = 0;
            restart();
            tick();
        }

        function tick() {
            const keep = Math.floor(target.length * step / steps);
            let out = target.slice(0, keep);
            for (let i = keep; i < target.length; i++)
                out += target[i] === " " ? " " : glyphs[Math.floor(Math.random() * glyphs.length)];
            title.text = out;
        }

        onTriggered: {
            step++;
            if (step >= steps) {
                stop();
                title.text = target;
            } else {
                tick();
            }
        }
    }
}
