import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// App launcher (Super+D, `qs ipc call launcher toggle`), on PromptIsland. Ranking in score(); frequent apps
// rise (counts in ~/.local/state/quickshell/launcher.json). A sum like 12*3+4 prints the result; Enter copies.
Scope {
    id: root
    property alias open: isl.open
    property string query: ""
    property var usage: ({})

    readonly property string statePath: Quickshell.env("HOME") + "/.local/state/quickshell/launcher.json"

    function toggle() {
        open = !open;
        if (open)
            query = "";
    }

    // digits and operators only, so evaluating it is safe
    readonly property string calc: {
        const q = query.trim();
        if (!/^[\d\s.+\-*/%()^]+$/.test(q) || !/\d\s*[-+*/%^]\s*[\d(]/.test(q))
            return "";
        try {
            const v = Function("return (" + q.replace(/\^/g, "**") + ")")();
            return Number.isFinite(v) ? String(Math.round(v * 1e10) / 1e10) : "";
        } catch (e) {
            return "";
        }
    }

    function score(app, q) {
        const name = (app.name ?? "").toLowerCase();
        let s = 0;
        if (!q.length)
            s = 1;
        else if (name.startsWith(q))
            s = 100;
        else if (name.split(/[\s\-_.]+/).some(w => w.startsWith(q)))
            s = 80;
        else if (name.includes(q))
            s = 60;
        else {
            const extra = [app.genericName, app.comment, String(app.keywords ?? ""), String(app.categories ?? "")].join(" ").toLowerCase();
            if (extra.includes(q))
                s = 30;
            else {
                // letters in order: "ff" -> Firefox
                let i = 0;
                for (const c of name)
                    if (c === q[i])
                        i++;
                if (i === q.length)
                    s = 15;
            }
        }
        return s ? s + Math.min(usage[app.name] ?? 0, 25) * 2 : 0;
    }

    readonly property var results: {
        const q = query.trim().toLowerCase();
        const apps = [...DesktopEntries.applications.values].filter(a => !a.noDisplay);
        return apps.map(a => ({ app: a, s: score(a, q) }))
            .filter(r => r.s > 0)
            .sort((a, b) => b.s - a.s || a.app.name.localeCompare(b.app.name))
            .slice(0, 40)
            .map(r => r.app);
    }

    function category(app) {
        const c = String(app?.categories ?? "");
        const map = [["WebBrowser", "WEB"], ["Development", "DEV"], ["Office", "OFFICE"], ["Graphics", "GFX"], ["Game", "GAME"],
            ["Video", "VIDEO"], ["Audio", "AUDIO"], ["Network", "NET"], ["Settings", "SET"], ["System", "SYS"], ["Utility", "UTIL"],
            ["Education", "EDU"], ["Science", "SCI"]];
        for (const [k, v] of map)
            if (c.includes(k))
                return v;
        return "APP";
    }

    function launch(app) {
        if (!app)
            return;
        const counts = Object.assign({}, usage);
        counts[app.name] = (counts[app.name] ?? 0) + 1;
        usage = counts;
        store.setText(JSON.stringify(counts));
        if (app.runInTerminal)
            Quickshell.execDetached(["kitty", "sh", "-c", app.execString.replace(/%[a-zA-Z]/g, "")]);
        else
            app.execute();
        open = false;
    }

    function accept() {
        if (calc.length) {
            Quickshell.execDetached(["wl-copy", calc]);
            open = false;
        } else {
            launch(results[list.currentIndex]);
        }
    }

    FileView {
        id: store
        path: root.statePath
        onLoaded: {
            try {
                root.usage = JSON.parse(text());
            } catch (e) {}
        }
    }

    IpcHandler {
        target: "launcher"
        function toggle(): void {
            root.toggle();
        }
    }

    PromptIsland {
        id: isl
        layerName: "qs-launcher"
        islandWidth: 560
        title: "RUN PROGRAM"
        prompt: "RUN>"
        placeholder: "PROGRAM OR SUM"
        count: root.calc.length ? "SUM" : String(list.count).padStart(3, "0") + " MATCHES"
        keys: [["↑↓", "SELECT"], ["ENTER", "RUN"], ["ESC", "CLOSE"]]
        query: root.query
        list: list
        onEdited: text => root.query = text
        onAccepted: root.accept()

        SummaryBar {
            Layout.bottomMargin: 4
            label: root.calc.length ? "CALCULATOR" : "PROGRAMS"
            value: root.calc.length ? "SUM" : String(list.count)
        }

        RowLayout {
            Layout.fillWidth: true
            visible: root.calc.length > 0
            spacing: 12
            BarText {
                text: "="
                color: Theme.accent
                font.family: Theme.font
                font.pixelSize: 26
            }
            BarText {
                Layout.fillWidth: true
                text: root.calc
                color: Theme.fg
                font.family: Theme.font
                font.pixelSize: 26
                elide: Text.ElideRight
            }
            BarText {
                text: "ENTER COPIES"
                color: Theme.muted
                font.pixelSize: Theme.fontSize - 3
                font.letterSpacing: 1
            }
        }

        ListView {
            id: list
            Layout.fillWidth: true
            implicitHeight: Math.min(contentHeight, 360)
            visible: !root.calc.length && count > 0
            clip: true
            model: root.results
            currentIndex: 0
            boundsBehavior: Flickable.StopAtBounds
            highlightMoveDuration: 0

            delegate: Item {
                id: row
                required property var modelData
                required property int index
                readonly property bool current: ListView.isCurrentItem
                readonly property string note: modelData.genericName || modelData.comment || ""
                width: ListView.view.width
                height: 28 + (current && note.length ? 22 : 0)

                Rectangle {
                    visible: row.current && !Theme.icons
                    width: parent.width
                    height: 28
                    color: Theme.fg
                }
                // covert: list rows with MenuTab
                MenuTab {
                    id: rowTab
                    visible: Theme.icons
                    y: 2
                    height: 24
                    on: row.current
                }
                Rectangle {
                    visible: Theme.icons
                    x: 17
                    y: 2
                    width: parent.width - x
                    height: 24
                    color: row.current ? rowTab.highlight : Qt.alpha(Theme.chip, 0.7)
                    border.width: row.current ? 1 : 0
                    border.color: rowTab.highlightEdge
                }

                RowLayout {
                    width: parent.width
                    height: 28
                    spacing: 10

                    BarText {
                        Layout.leftMargin: Theme.icons ? 26 : 8
                        Layout.preferredWidth: 22
                        text: String(row.index + 1).padStart(2, "0")
                        color: row.current && !Theme.icons ? Theme.bg : row.current ? Theme.soft : Theme.border
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize - 2
                    }
                    BarText {
                        text: row.modelData.name
                        color: row.current && !Theme.icons ? Theme.bg : Theme.fg
                        font.pixelSize: Theme.fontSize + 1
                        font.letterSpacing: 1
                    }
                    BarText {
                        Layout.fillWidth: true
                        text: ". ".repeat(60)
                        clip: true
                        color: row.current && !Theme.icons ? Theme.bg : Theme.dim
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize - 2
                    }
                    BarText {
                        Layout.rightMargin: 8
                        text: root.category(row.modelData)
                        color: row.current && !Theme.icons ? Theme.bg : row.current ? Theme.soft : Theme.muted
                        font.pixelSize: Theme.fontSize - 3
                        font.letterSpacing: 1
                    }
                }

                // the selected app's description under it
                BarText {
                    visible: row.current && row.note.length > 0
                    x: 40
                    y: 31
                    width: parent.width - 48
                    text: "↳ " + row.note
                    color: Theme.icons ? Theme.accent : Theme.cyan
                    font.family: Theme.font
                    font.capitalization: Font.MixedCase
                    font.pixelSize: Theme.fontSize - 2
                    elide: Text.ElideRight
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    onEntered: list.currentIndex = row.index
                    onClicked: root.launch(row.modelData)
                }
            }
        }

        BarText {
            visible: !root.calc.length && list.count === 0
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 10
            Layout.bottomMargin: 10
            text: "— NO ENTRY —"
            color: Theme.muted
            font.pixelSize: Theme.fontSize - 2
            font.letterSpacing: 1
        }
    }
}
