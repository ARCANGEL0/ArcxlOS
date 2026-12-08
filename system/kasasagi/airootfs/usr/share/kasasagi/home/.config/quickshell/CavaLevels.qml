pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// One cava for the bar's radio bars and the mixer's OUT meter; runs while either shows it, stops 5 s after.
Singleton {
    id: root
    property var levels: []
    property string lastLine: ""

    // AudioPanel counts itself in and out
    property int watchers: 0
    readonly property bool audible: Radio.playing || watchers > 0
    onAudibleChanged: {
        if (audible) {
            quiet.stop();
            cava.running = true;
        } else
            quiet.restart();
    }
    Component.onCompleted: cava.running = audible
    Timer {
        id: quiet
        interval: 5000
        onTriggered: {
            cava.running = false;
            root.levels = [];
            root.lastLine = "";
        }
    }

    // cava quits when its sink goes away (DAC replugged, default changed): bring it back
    Timer {
        id: respawn
        interval: 2000
        onTriggered: if (root.audible) cava.running = true
    }

    Process {
        id: cava
        running: false
        onExited: if (root.audible) respawn.restart()
        // --pdeathsig: dies with the shell, even on SIGKILL
        command: ["setpriv", "--pdeathsig", "TERM", "cava", "-p", Quickshell.env("HOME") + "/.config/quickshell/cava.conf"]
        stdout: SplitParser {
            onRead: data => {
                // identical frames (silence) don't redraw
                if (data === root.lastLine)
                    return;
                root.lastLine = data;
                root.levels = data.split(";").filter(s => s.length).map(Number);
            }
        }
    }
}
