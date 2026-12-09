import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// Rio terminal theme picker: list themes, apply via archangelos-rio-theme apply <name>
PageScaffold {
    id: root
    title: "Rio Terminal Theme"
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 12

        BarText {
            text: "Select Rio Terminal Theme"
            color: Theme.fg
            font.pixelSize: Theme.fontSize + 4
        }

        ListView {
            id: themeList
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: []
            delegate: ItemDelegate {
                width: themeList.width
                text: modelData.name
                onClicked: {
                    archangelosRioThemeApply(modelData.exec)
                }
            }
        }

        BarText {
            text: "Current: " + archangelosRioThemeCurrent()
            color: Theme.muted
            font.pixelSize: Theme.fontSize - 2
        }
    }

    function archangelosRioThemeCurrent() {
        const proc = new Process(["archangelos-rio-theme", "list"]);
        proc.waitForFinished(3000);
        const text = proc.readAllStandardOutput();
        proc.close();
        const lines = text.trim().split("\n").filter(l => l.startsWith("*"));
        return lines.length ? lines[0].replace(/^\*\s*/, "") : "archangelos-holo";
    }

    function archangelosRioThemeApply(exec) {
        const proc = new Process(["archangelos-rio-theme", "apply", exec]);
        proc.waitForFinished(3000);
        proc.close();
    }

    Component.onCompleted: {
        const proc = new Process(["archangelos-rio-theme", "list"]);
        proc.waitForFinished(3000);
        const text = proc.readAllStandardOutput();
        proc.close();
        const themes = [];
        for (const line of text.trim().split("\n")) {
            const m = line.match(/^\s*(\S+)\s+(.+)$/);
            if (m) themes.push({ name: m[2], exec: m[1] });
        }
        themeList.model = themes;
    }
}