import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell

// Bar telemetry badge (監視; covert: a triangle, filled while paranoid). Click: the telemetry window.
// Doubles as the recording timer and the SHARING alert. Alarm colours come from Ssh, Sys and Privacy, below.
Item {
    id: status
    property bool open: false

    // while recording and sharing at once, the two alternate
    property bool alt: false
    readonly property string mode: Recorder.recording && (!ScreenShare.sharing || !alt) ? "rec" : ScreenShare.sharing ? "share" : "idle"
    Timer {
        interval: 2500
        running: Recorder.recording && ScreenShare.sharing
        repeat: true
        onTriggered: status.alt = !status.alt
    }

    // fill by alarm: red default, cyan own SSH out, yellow failed logins / mic or camera in use, flashing for an
    // incoming SSH session or a critical CPU temperature
    readonly property string alarm: Ssh.incoming.length > 0 || Sys.critical ? "critical"
        : Ssh.failed > 0 || (Paranoid.on && (Privacy.mic || Privacy.cam)) ? "warn"
        : Ssh.outgoing.length > 0 ? "info" : ""
    property bool blink: false
    Timer {
        running: status.alarm === "critical" && !status.open && !Theme.icons
        interval: 450
        repeat: true
        onTriggered: status.blink = !status.blink
        onRunningChanged: if (!running) status.blink = false
    }
    readonly property color idleFill: alarm === "critical" ? (blink ? Theme.fg : Theme.accent)
        : alarm === "warn" ? Theme.warn : alarm === "info" ? Theme.cyan : Theme.badge

    implicitWidth: box.implicitWidth
    implicitHeight: box.implicitHeight
    Layout.alignment: Qt.AlignVCenter

    Box {
        id: box
        anchors.fill: parent
        cutRight: true
        // covert: boxed only for the timer and SHARING
        fill: status.mode === "rec" ? Theme.fg : status.mode === "share" ? Theme.accent : Theme.icons ? "transparent"
            : status.open ? Theme.fg : status.idleFill

        // covert: the gold triangle, filled while paranoid
        Shape {
            Layout.alignment: Qt.AlignHCenter | Qt.AlignVCenter
            visible: status.mode === "idle" && Theme.icons
            implicitWidth: 16
            implicitHeight: 14
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: status.open ? Theme.fg : Theme.badgeFg
                strokeWidth: 1.6
                fillColor: Paranoid.on ? strokeColor : "transparent"
                Behavior on fillColor {
                    ColorAnimation { duration: 260; easing.type: Easing.OutQuad }
                }
                joinStyle: ShapePath.MiterJoin
                startX: 8
                startY: 1
                PathLine { x: 15; y: 13 }
                PathLine { x: 1; y: 13 }
                PathLine { x: 8; y: 1 }
            }
        }

        BarText {
            Layout.alignment: Qt.AlignHCenter
            visible: status.mode === "idle" && !Theme.icons
            text: Theme.ice ? "BIOMON" : Theme.english ? "MONITOR" : "監視"
            font.family: Theme.english || Theme.ice ? Theme.font : "Noto Sans CJK JP"
            font.weight: Font.Medium
            font.letterSpacing: 2
            // dark on an alarm's or the open panel's fill
            color: status.open || status.alarm !== "" ? Theme.bg : Theme.badgeFg
        }

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            visible: status.mode !== "idle"
            spacing: 6

            Rectangle {
                id: dot
                implicitWidth: 10
                implicitHeight: 10
                color: status.mode === "rec" ? Theme.bg : Theme.fg

                SequentialAnimation on opacity {
                    running: status.mode !== "idle"
                    loops: Animation.Infinite
                    onRunningChanged: if (!running) dot.opacity = 1
                    NumberAnimation { to: 0.3; duration: 700; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 1; duration: 700; easing.type: Easing.InOutSine }
                }
            }

            BarText {
                text: status.mode === "rec" ? Math.floor(Recorder.elapsed / 60) + ":" + String(Recorder.elapsed % 60).padStart(2, "0") : "SHARING"
                color: status.mode === "rec" ? Theme.bg : Theme.fg
                font.features: { "tnum": 1 }
                renderType: Text.NativeRendering
            }
        }
    }

    HitArea {
        id: tipArea
        padX: 0
        padY: 0
        // while recording, a click stops it
        onClicked: status.mode === "rec" ? Recorder.stop() : status.open = !status.open
    }

    // `qs ipc call status toggle|reveal|dismiss` (Panels.qml; also the three-finger swipes)
    Connections {
        target: Panels
        function onStatus(action) {
            const here = status.QsWindow.window?.screen?.name === Theme.focusedScreen?.name;
            status.open = action === "dismiss" ? false : action === "reveal" ? here : here && !status.open;
        }
    }

    DropPanel {
        title: Theme.ice ? "Biomon" : "Monitoring"
        shards: true
        open: status.open
        anchorItem: status
        panelWidth: telemetry.implicitWidth + 4
        panelHeight: telemetry.implicitHeight + 2
        onCloseRequested: status.open = false
        hoverOpen: false

        Telemetry {
            id: telemetry
        }
    }

    // covert: hover tooltip
    HoverTip {
        suppress: status.open
        target: tipArea
        text: status.mode === "rec" ? "Recording" : Theme.ice ? "Biomon" : "Monitoring"
        hints: status.mode === "rec" ? [["CLICK", "Stop"]] : [["CLICK", "System and security"]]
    }
}
