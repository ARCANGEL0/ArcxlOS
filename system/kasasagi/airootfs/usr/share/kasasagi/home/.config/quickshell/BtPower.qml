pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth

// Remembers the Bluetooth switch across logins (BlueZ powers the adapter on every boot). Referenced from
// BluetoothIndicator so it loads with the bar.
Singleton {
    id: root
    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property string stateFile: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/quickshell/bluetooth"
    property bool applied: false

    FileView {
        id: store
        path: root.stateFile
        blockLoading: true
        printErrors: false
    }

    function apply() {
        if (applied || !adapter)
            return;
        applied = true;
        let want = "";
        try {
            want = store.text().trim();
        } catch (e) {}
        if (want === "on" || want === "off")
            adapter.enabled = want === "on";
    }
    onAdapterChanged: apply()
    Component.onCompleted: apply()

    Connections {
        target: root.adapter
        function onEnabledChanged() {
            if (root.applied)
                store.setText(root.adapter.enabled ? "on\n" : "off\n");
        }
    }
}
