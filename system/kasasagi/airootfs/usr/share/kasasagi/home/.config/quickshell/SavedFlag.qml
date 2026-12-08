import QtQuick
import Quickshell
import Quickshell.Io

// An on / off switch saved in ~/.local/state/quickshell/<name> (run.sh makes the folder).
// `toggled` fires on change, not on the restore at start.
Scope {
    id: flag
    required property string name
    property bool on: false
    signal toggled
    property bool restored: false

    FileView {
        id: store
        path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/quickshell/" + flag.name
        blockLoading: true
        printErrors: false
    }
    Component.onCompleted: {
        on = store.text().trim() === "on";
        restored = true;
    }
    onOnChanged: if (restored) {
        store.setText(on ? "on\n" : "off\n");
        toggled();
    }
}
