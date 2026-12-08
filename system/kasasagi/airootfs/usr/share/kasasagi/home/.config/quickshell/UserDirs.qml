pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The user's XDG folders from user-dirs.dirs, so nothing assumes their names; the usual English ones when unset.
//   UserDirs.pictures + "/Wallpapers"      UserDirs.tilde(path) → "~/…" for on-screen text
Singleton {
    id: root
    readonly property string home: Quickshell.env("HOME")
    property var dirs: ({})
    readonly property string download: dirs.DOWNLOAD ?? home + "/Downloads"
    readonly property string music: dirs.MUSIC ?? home + "/Music"
    readonly property string pictures: dirs.PICTURES ?? home + "/Pictures"

    function tilde(p: string): string {
        return p.startsWith(home + "/") ? "~" + p.slice(home.length) : p;
    }

    FileView {
        path: (Quickshell.env("XDG_CONFIG_HOME") || root.home + "/.config") + "/user-dirs.dirs"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const d = {};
            for (const l of text().split("\n")) {
                const m = l.match(/^XDG_(\w+)_DIR="(.*)"$/);
                if (m)
                    d[m[1]] = m[2].replace(/^\$HOME/, root.home);
            }
            root.dirs = d;
        }
    }
}
