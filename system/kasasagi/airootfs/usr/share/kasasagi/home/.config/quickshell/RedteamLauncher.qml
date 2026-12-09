import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// Redteam launcher: categorized tool browser launched with Super+Space.
// Reads catalog.json entries tagged with a wheel category and launches
// terminal tools in kitty, GUI apps directly.

Scope {
    id: root
    property alias open: isl.open
    property string query: ""
    property string category: ""        // selected wheel category
    property var usage: ({})
    property var categories: []         // ordered wheel category names
    property var entries: []            // all wheel entries
    property var cats: []               // [{category, tools[]}]

    readonly property string statePath: Quickshell.env("HOME") + "/.local/state/quickshell/redteam.json"

    function loadCatalog() {
        const proc = new Process(["archangelos-menugen", "--redteam"]);
        proc.waitForFinished(5000);
        const text = proc.readAllStandardOutput();
        proc.close();
        if (!text) return;
        try {
            const data = JSON.parse(text);
            const cats = {};
            for (const c of (data.categories || [])) {
                const tools = (c.items || []).filter(e => e.wheel);
                if (!tools.length) continue;
                cats[c.name] = tools;
            }
            categories = Object.keys(cats).sort();
            cats = categories.map(c => ({category: c, tools: cats[c]}));
            if (categories.length) category = categories[0];
        } catch (e) {
            console.warn("redteam-launcher: menugen output:", e);
        }
    }

    function toggle() {
        open = !open;
        if (open) query = "";
    }

    function score(app, q) {
        const name = (app.name ?? "").toLowerCase();
        let s = 0;
        if (!q.length) s = 1;
        else if (name.startsWith(q)) s = 100;
        else if (name.split(/[\s\-_.]+/).some(w => w.startsWith(q))) s = 80;
        else if (name.includes(q)) s = 60;
        else {
            const extra = [(app.exec ?? ""), (app.app ?? ""), (app.wheel ?? "")].join(" ").toLowerCase();
            if (extra.includes(q)) s = 30;
            else {
                let i = 0;
                for (const c of name) if (c === q[i]) i++;
                if (i === q.length) s = 15;
            }
        }
        return s ? s + Math.min(usage[app.name] ?? 0, 25) * 2 : 0;
    }

    readonly property var results: {
        const q = query.trim().toLowerCase();
        const c = category;
        const tools = cats.find(x => x.category === c)?.tools ?? [];
        return tools.map(a => ({app: a, s: score(a, q)}))
            .filter(r => r.s > 0)
            .sort((a, b) => b.s - a.s || a.app.name.localeCompare(b.app.name))
            .slice(0, 40)
            .map(r => r.app);
    }

    function launch(app) {
        if (!app) return;
        const counts = Object.assign({}, usage);
        counts[app.name] = (counts[app.name] ?? 0) + 1;
        usage = counts;
        store.setText(JSON.stringify(counts));
        const exec = app.exec || "";
        if (app.terminal) {
            Quickshell.execDetached(["kitty", "sh", "-c", exec.replace(/%[a-zA-Z]/g, "") + "; exec \$SHELL"]);
        } else {
            Quickshell.execDetached(exec.split(/\s+/));
        }
        open = false;
    }

    function accept() {
        launch(results[list.currentIndex]);
    }

    FileView {
        id: store
        path: root.statePath
        onLoaded: { try { root.usage = JSON.parse(text()); } catch (e) {} }
    }

    IpcHandler {
        target: "redteam-launcher"
        function toggle(): void { root.toggle(); }
    }

    PromptIsland {
        id: isl
        layerName: "qs-redteam"
        title: "REDTEAM LAUNCHER"
        prompt: "RUN>"
        placeholder: "TOOL OR CATEGORY"
        count: results.length
        keys: [["↑↓", "SELECT"], ["ENTER", "RUN"], ["ESC", "CLOSE"]]
        query: root.query
        list: list
        onEdited: text => root.query = text
        onAccepted: root.accept()

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Repeater {
                model: categories
                delegate: Item {
                    width: 120
                    height: 28
                    Rectangle {
                        anchors.fill: parent
                        color: root.category === modelData ? Theme.accent : "#232a30"
                        radius: 6
                    }
                    BarText {
                        anchors.fill: parent
                        anchors.verticalCenter: parent.verticalCenter
                        horizontalAlignment: Text.AlignHCenter
                        text: modelData
                        color: root.category === modelData ? "#0a0d10" : "#b9bfc4"
                        font.pixelSize: Theme.fontSize - 2
                        font.family: Theme.font
                        font.letterSpacing: 1
                    }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: root.category = modelData
                    }
                }
            }
        }

        ListView {
            id: list
            Layout.fillWidth: true
            implicitHeight: Math.min(contentHeight, 360)
            visible: results.length > 0
            clip: true
            model: results
            currentIndex: 0
            boundsBehavior: Flickable.StopAtBounds
            highlightMoveDuration: 0

            delegate: Item {
                id: row
                required property var modelData
                required property int index
                readonly property bool current: ListView.isCurrentItem
                width: ListView.view.width
                height: 28 + (current && (modelData.description ?? "").length ? 22 : 0)

                Rectangle {
                    visible: row.current && !Theme.icons
                    width: parent.width
                    height: 28
                    color: Theme.fg
                }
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