pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Paranoid mode's intruder snapshot: a failed unlock (Lock.qml) takes one webcam picture (intruder.sh), at most one
// every 5 s, into Intruders in the pictures folder (UserDirs). Silent while locked (Privacy.qml's camera alarm is held off while `busy`; the
// camera's own LED can't be); after unlocking, one WHISTLER notification says how many tries and pictures there were.
Singleton {
    id: root

    property bool busy: false
    property int shots: 0      // pictures taken since locking
    property int failures: 0   // failed unlocks since locking
    property real lastShot: 0

    function failed(attempt) {
        if (!Paranoid.on)
            return;
        failures++;
        if (busy || Date.now() - lastShot < 5000)
            return;
        lastShot = Date.now();
        busy = true;
        snap.command = [Quickshell.shellDir + "/intruder.sh", String(attempt)];
        snap.running = true;
    }

    // after the unlock: what happened while you were away, if anything
    function unlocked() {
        if (failures > 0 && Paranoid.on) {
            const tries = failures + (failures === 1 ? " failed unlock" : " failed unlocks");
            const pics = shots + (shots === 1 ? " snapshot" : " snapshots");
            report.command = ["sh", "-c", "a=$(notify-send -a WHISTLER -u critical -A open=Open \"$1\" \"$2\") && [ \"$a\" = open ] && xdg-open \"$3\"", "sh",
                shots > 0 ? "INTRUDER CAUGHT" : "FAILED UNLOCKS", shots > 0 ? tries + ", " + pics + " in " + UserDirs.tilde(UserDirs.pictures) + "/Intruders." : tries + " while locked (no camera picture).", UserDirs.pictures + "/Intruders"];
            report.running = true;
        }
        failures = 0;
        shots = 0;
    }

    Process {
        id: snap
        stdout: StdioCollector {
            onStreamFinished: if (text.trim().length > 0) root.shots++
        }
        // the camera's released: the alarm may look again a beat later
        onExited: releaseTimer.restart()
    }
    Timer {
        id: releaseTimer
        interval: 3000
        onTriggered: root.busy = false
    }

    Process {
        id: report
    }
}
