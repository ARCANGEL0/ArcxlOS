pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// SSH sessions in and out (ss, who, ps; no root), for paranoid mode only: off clears everything; on takes
// what's open and the failed-login count as the baseline, so only what follows alerts.
Singleton {
    id: root
    property var incoming: []   // [{ ip, user, since }]
    property var outgoing: []   // [{ target, age }]  age in seconds
    property var past: []       // closed remote logins, newest first: [{ user, ip, when, took }]
    property int failed: 0      // failed sshd logins in the last 24 hours (needs journal access)
    property bool failedKnown: false
    signal connected(string user, string ip)
    readonly property bool active: incoming.length > 0 || outgoing.length > 0

    readonly property bool watching: Paranoid.on
    onWatchingChanged: {
        if (watching)
            return;
        incoming = [];
        outgoing = [];
        past = [];
        failed = 0;
        failedKnown = false;
        primed = false;
        seen = {};
    }

    property bool primed: false
    property var seen: ({})

    // ssh options that take an argument
    readonly property string argOpts: "bcDEeFIiJLlmOopQRSWw"

    function cleanIp(peer) {
        const ip = peer.replace(/:\d+$/, "").replace(/^\[|\]$/g, "");
        return ip.replace(/^::ffff:/, "");
    }

    function target(args) {
        const t = args.split(/\s+/).slice(1);
        for (let i = 0; i < t.length; i++) {
            if (t[i].startsWith("-")) {
                if (t[i].length === 2 && argOpts.includes(t[i][1]))
                    i++;
                continue;
            }
            return t[i];
        }
        return "";
    }

    function parse(text) {
        const parts = text.split(/^@@(in|who|out)$/m);
        const sec = {};
        for (let i = 1; i < parts.length; i += 2)
            sec[parts[i]] = parts[i + 1].trim();

        const users = {};
        for (const l of (sec.who ?? "").split("\n")) {
            const m = l.match(/^(\S+)\s+\S+\s+\S+\s+(\d\d:\d\d)\s+\((.+)\)\s*$/);
            if (m)
                users[m[3]] = { user: m[1], since: m[2] };
        }

        const inc = [];
        for (const l of (sec.in ?? "").split("\n")) {
            const f = l.trim().split(/\s+/);
            if (f.length < 4)
                continue;
            const ip = cleanIp(f[f.length - 1]);
            const u = users[ip] ?? {};
            inc.push({ ip: ip, user: u.user ?? "", since: u.since ?? "", key: f[f.length - 1] });
        }

        const out = [];
        for (const l of (sec.out ?? "").split("\n")) {
            const m = l.trim().match(/^(\d+)\s+(\d+)\s+(.*)$/);
            if (!m || m[3].startsWith("ssh:") || Number(m[2]) < 2)
                continue;
            const tgt = target(m[3]);
            if (tgt)
                out.push({ target: tgt, age: Number(m[2]), pid: m[1] });
        }

        // announce only connections new since start
        for (const c of inc) {
            if (primed && !seen[c.key]) {
                Quickshell.execDetached(["notify-send", "-u", "critical", "SSH", "Incoming connection" + (c.user ? " for " + c.user : "") + " from " + c.ip]);
                connected(c.user, c.ip);
            }
        }
        const s = {};
        for (const c of inc)
            s[c.key] = true;
        seen = s;
        primed = true;

        incoming = inc;
        outgoing = out;
    }

    Process {
        id: poll
        command: ["sh", "-c", "echo @@in; ss -Htn state established '( sport = :22 )' 2>/dev/null; echo @@who; who 2>/dev/null; echo @@out; ps -C ssh -o pid=,etimes=,args= 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: root.parse(text)
        }
    }

    Timer {
        interval: 3000
        running: root.watching
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!poll.running) poll.running = true
    }

    // closed logins from wtmp (0.0.0.0 or a display is a local terminal), failed ones from the journal
    Process {
        id: history
        command: ["sh", "-c", "echo @@last; last -i -w -n 40 2>/dev/null; echo @@fail; journalctl _COMM=sshd --since -24h -o cat 2>/dev/null | grep -cE 'Failed password|Invalid user|authentication failure'"]
        stdout: StdioCollector {
            onStreamFinished: {
                const parts = text.split(/^@@(last|fail)$/m);
                const sec = {};
                for (let i = 1; i < parts.length; i += 2)
                    sec[parts[i]] = parts[i + 1].trim();
                const rows = [];
                for (const l of (sec.last ?? "").split("\n")) {
                    const m = l.match(/^(\S+)\s+pts\/\d+\s+(\S+)\s+(\w{3} \w{3}\s+\d+ \d\d:\d\d)\s+-\s+\S+\s+\((.+)\)/);
                    if (m && m[2] !== "0.0.0.0" && !m[2].startsWith(":"))
                        rows.push({ user: m[1], ip: m[2], when: m[3].replace(/\s+/g, " "), took: m[4] });
                    if (rows.length === 3)
                        break;
                }
                root.past = rows;
                // the count also drops as old attempts leave the 24 h window: not news
                const n = Number(sec.fail) || 0;
                if (root.failedKnown && n > root.failed) {
                    const d = n - root.failed;
                    Quickshell.execDetached(["notify-send", "-a", "WHISTLER", "-u", "normal", "FAILED SSH LOGIN",
                        d + (d === 1 ? " new failed attempt" : " new failed attempts") + " to log in over SSH, " + n + " in the last 24 h."]);
                }
                root.failed = n;
                root.failedKnown = true;
            }
        }
    }

    // every 5 min: it reads a day of journal
    Timer {
        interval: 300000
        running: root.watching
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!history.running) history.running = true
    }
}
