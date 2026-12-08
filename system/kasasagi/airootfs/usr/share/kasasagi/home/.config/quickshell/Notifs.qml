pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications

// The notification daemon: popups, do-not-disturb, and a history that survives restarts
// (~/.local/state/quickshell/notifications.json). Volume / brightness notifications are dropped: the OSD
// shows those. Views: NotificationPopups, CovertToasts, NotificationList.
Singleton {
    id: root

    property var popups: []      // live Notification objects on screen, newest first
    property var history: []     // plain records, newest first: { id, appName, appIcon, summary, body, image, urgency, time }
    property bool dnd: false
    // while a portal screen share runs, popups are held back (even critical) but still logged
    readonly property bool sharing: ScreenShare.portal
    readonly property int maxHistory: 60
    // nothing is written until the saved history is read; earlier arrivals are merged in
    property bool loaded: false
    // ids restart at 1 after a restart, so replacing (same id) only applies within this run
    readonly property real session: Date.now()
    // unseen since the calendar last opened (covert's count)
    property real seenAt: Date.now()
    readonly property int unseen: history.filter(h => h.time > seenAt).length
    // only covert shows the count; the others' popups count as seen
    Connections {
        target: Theme
        function onIconsChanged() {
            root.seenAt = Date.now();
        }
    }

    readonly property string stateDir: Quickshell.env("HOME") + "/.local/state/quickshell"

    NotificationServer {
        id: server
        keepOnReload: true
        bodySupported: true
        bodyMarkupSupported: true
        bodyHyperlinksSupported: true
        actionsSupported: true
        actionIconsSupported: false
        imageSupported: true
        persistenceSupported: true

        onNotification: n => root.receive(n)
    }

    function receive(n) {
        if (/^(Volume|Brightness): /.test(n.summary ?? ""))
            return;

        n.tracked = true;
        record(n);

        if (sharing || (dnd && n.urgency !== NotificationUrgency.Critical))
            return;
        popups = [n, ...popups.filter(p => p.id !== n.id)];
        Sound.cue("chirp");
        n.closed.connect(() => root.popups = root.popups.filter(p => p !== n));
    }

    function record(n) {
        const entry = {
            id: n.id,
            appName: n.appName || "",
            appIcon: n.appIcon || "",
            summary: n.summary || "",
            body: n.body || "",
            image: n.image || "",
            urgency: n.urgency === NotificationUrgency.Critical ? "critical" : n.urgency === NotificationUrgency.Low ? "low" : "normal",
            time: Date.now(),
            session: session
        };
        history = [entry, ...history.filter(h => !(h.id === n.id && h.session === session))].slice(0, maxHistory);
        save();
    }

    // expired: timed out; otherwise dismissed
    function close(n, expired) {
        if (!n)
            return;
        popups = popups.filter(p => p !== n);
        if (expired)
            n.expire();
        else
            n.dismiss();
    }

    function dismissAll() {
        for (const n of popups.slice())
            close(n, false);
    }

    onSharingChanged: if (sharing)
        popups = []

    function clearHistory() {
        history = [];
        save();
    }

    function setDnd(on) {
        dnd = on;
        Sound.cue(on ? "on" : "off");
        if (on)
            popups = popups.filter(p => p.urgency === NotificationUrgency.Critical);
        save();
    }

    // ---- persistence: history + do-not-disturb
    FileView {
        id: store
        path: root.stateDir + "/notifications.json"
        onLoaded: {
            try {
                const j = JSON.parse(text());
                const early = root.history;
                root.history = [...early, ...(j.history ?? [])].slice(0, root.maxHistory);
                root.dnd = j.dnd ?? false;
                root.loaded = true;
                if (early.length)
                    root.save();
            } catch (e) {
                // unreadable: left alone, never overwritten
            }
        }
        onLoadFailed: err => {
            if (err === FileViewError.FileNotFound) {
                root.loaded = true;
                if (root.history.length)
                    root.save();
            }
        }
        onSaveFailed: Quickshell.execDetached(["mkdir", "-p", root.stateDir])
    }

    function save() {
        if (loaded)
            saveTimer.restart();
    }
    Timer {
        id: saveTimer
        interval: 500
        onTriggered: store.setText(JSON.stringify({ history: root.history, dnd: root.dnd }))
    }

    IpcHandler {
        target: "notifs"
        function dismissAll(): void {
            root.dismissAll();
        }
        function toggleDnd(): void {
            root.setDnd(!root.dnd);
        }
        function clearHistory(): void {
            root.clearHistory();
        }
    }
}
