import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// Bar network readout (nmcli). Click: NetworkPanel (Wi-Fi, WireGuard, OpenVPN, Tailscale); right click:
// nm-connection-editor.
BarText {
    id: net
    property bool onAccent: false
    property string kind: "none"   // wifi, ethernet or none
    property string name: ""
    property int signal: 0   // percent
    property int dbm: 0
    property bool radioOn: true

    // "limited": linked, no internet
    property bool error: false
    readonly property color tone: Theme.icons ? (kind === "none" ? Theme.muted : error ? Theme.bad : Theme.good)
        : kind === "none" ? (radioOn ? Theme.fg : Theme.muted) : error ? Theme.fg : Theme.accent
    textFormat: Theme.icons ? Text.RichText : Text.PlainText
    color: tone
    // covert: wifi bars by dBm, ethernet, off, or the alert icon when there's no internet
    text: Theme.icons
        ? Theme.ico(kind === "none" ? (radioOn ? 0xf092f : 0xf092d) : error ? 0xf092b : kind === "ethernet" ? 0xf0200
            : dbm > -55 ? 0xf0928 : dbm > -67 ? 0xf0925 : dbm > -75 ? 0xf0922 : 0xf091f)
        : kind === "none" ? (radioOn ? "NET ON" : "NET OFF") : error ? "NET ERR" : kind === "ethernet" ? "ETH" : "NET " + dbm + "dBm"

    Process {
        id: poll
        command: ["sh", "-c", "nmcli -t -f TYPE,STATE,CONNECTION device | grep -m1 -E '^(wifi|ethernet):connected:'; nmcli -t -f ACTIVE,SIGNAL device wifi list --rescan no | grep -m1 '^yes:'; echo CONN:$(nmcli networking connectivity); echo RADIO:$(nmcli radio wifi)"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n").filter(l => l.length);
                const conn = lines.find(l => l.startsWith("CONN:"));
                net.error = !!conn && /limited|portal/.test(conn);
                net.radioOn = lines.includes("RADIO:enabled");
                const dev = lines.find(l => /^(wifi|ethernet):connected:/.test(l));
                if (!dev) {
                    net.kind = "none";
                    return;
                }
                const parts = dev.split(":");
                net.kind = parts[0];
                net.name = parts.slice(2).join(":").replace(/\\:/g, ":");
                const wifi = lines.find(l => l.startsWith("yes:"));
                net.signal = wifi ? Number(wifi.split(":")[1]) : 0;
            }
        }
    }

    // re-read on NetworkManager events (NmEvents), and each minute for the signal strength
    Connections {
        target: NmEvents
        function onChanged() {
            if (!poll.running)
                poll.running = true;
        }
    }
    Timer {
        interval: 60000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!poll.running) poll.running = true
    }
    // dBm from /proc/net/wireless every 5 s, no process
    FileView {
        id: wireless
        path: "/proc/net/wireless"
        blockLoading: true
        printErrors: false
    }
    Timer {
        interval: 5000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            wireless.reload();
            const row = wireless.text().split("\n").slice(2).find(l => l.trim().length);
            net.dbm = row ? (Number(row.trim().split(/\s+/)[3]) || 0) : 0;
        }
    }

    HitArea {
        id: area
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: e => {
            if (e.button === Qt.RightButton)
                Quickshell.execDetached(["nm-connection-editor"]);
            else
                panel.open = !panel.open;
        }
    }

    NetworkPanel {
        id: panel
        screen: net.QsWindow.window?.screen ?? null
        onChanged: poll.running = true
    }

    // covert: hover tooltip
    HoverTip {
        suppress: panel.open
        target: area
        text: "Network · " + (net.kind === "none" ? "OFFLINE" : net.name || net.kind)
        hints: [["CLICK", "Network"], ["RMB", "Connections"]]
    }
}
