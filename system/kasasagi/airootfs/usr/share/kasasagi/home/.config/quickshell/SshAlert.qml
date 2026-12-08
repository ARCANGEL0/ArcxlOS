import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Incoming SSH login alarm: the screen edge flashes red three times while a banner (who, from where) holds steady
// for six seconds. `qs ipc call sshalert test` plays it.
Scope {
    id: root
    property string who: ""
    property string ip: ""

    Connections {
        target: Ssh
        function onConnected(user, ip) {
            if (!Paranoid.on)
                return;
            root.who = user;
            root.ip = ip;
            Sound.play("siren");
            show.restart();
            flash.restart();
            hold.restart();
        }
    }

    IpcHandler {
        target: "sshalert"
        function test(): void {
            Ssh.connected("test", "203.0.113.7");
        }
    }

    Timer {
        id: show
        interval: 6600
    }

    PanelWindow {
        id: win
        screen: Theme.focusedScreen
        visible: show.running
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "qs-ssh-alert"
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        mask: Region {}

        // bartmoss: Netwatch look, lime on black
        readonly property bool cp: Theme.ice
        readonly property color lime: "#d8f23a"
        readonly property color tone: cp ? lime : Theme.danger

        Item {
            id: fx
            anchors.fill: parent
            opacity: 0

            Rectangle {
                anchors.fill: parent
                color: "transparent"
                border.width: 10
                border.color: win.tone
            }
            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    orientation: Gradient.Vertical
                    GradientStop { position: 0; color: win.cp ? Qt.rgba(0.85, 0.95, 0.23, 0.28) : Qt.rgba(0.56, 0.01, 0.06, 0.35) }
                    GradientStop { position: 0.25; color: "transparent" }
                    GradientStop { position: 0.75; color: "transparent" }
                    GradientStop { position: 1; color: win.cp ? Qt.rgba(0.85, 0.95, 0.23, 0.28) : Qt.rgba(0.56, 0.01, 0.06, 0.35) }
                }
            }
        }

        Item {
            id: bn
            anchors.centerIn: parent
            opacity: 0
            width: banner.width
            height: banner.height

            Rectangle {
                id: banner
                width: Math.max(360, msg.implicitWidth + 48)
                height: 64
                color: win.cp ? "#050805" : Theme.bg
                border.width: 2
                border.color: win.tone

                Rectangle {
                    x: 2
                    y: 2
                    width: parent.width - 4
                    height: 20
                    color: win.tone
                    BarText {
                        anchors.centerIn: parent
                        text: "▲ ACHTUNG · INCOMING SSH LINK ▲"
                        color: win.cp ? "#050805" : Theme.fg
                        font.bold: true
                        font.letterSpacing: 2
                        font.pixelSize: Theme.fontSize - 3
                    }
                }
                Rectangle {
                    visible: win.cp
                    anchors.right: parent.right
                    anchors.top: parent.bottom
                    anchors.topMargin: 4
                    width: tag.implicitWidth + 12
                    height: 16
                    color: "#ff2a3a"
                    BarText {
                        id: tag
                        anchors.centerIn: parent
                        text: "BREACH DETECTED"
                        color: "#050805"
                        font.bold: true
                        font.letterSpacing: 1
                        font.pixelSize: Theme.fontSize - 4
                    }
                }
                BarText {
                    id: msg
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 32
                    text: (root.who ? root.who + "@" : "") + root.ip
                    color: win.cp ? win.lime : Theme.fg
                    font.bold: true
                }
            }
        }

        SequentialAnimation {
            id: flash
            loops: 1
            PropertyAction { target: fx; property: "opacity"; value: 1 }
            PauseAnimation { duration: 260 }
            PropertyAction { target: fx; property: "opacity"; value: 0.15 }
            PauseAnimation { duration: 180 }
            PropertyAction { target: fx; property: "opacity"; value: 1 }
            PauseAnimation { duration: 260 }
            PropertyAction { target: fx; property: "opacity"; value: 0.15 }
            PauseAnimation { duration: 180 }
            PropertyAction { target: fx; property: "opacity"; value: 1 }
            PauseAnimation { duration: 700 }
            NumberAnimation { target: fx; property: "opacity"; to: 0; duration: 500 }
        }

        SequentialAnimation {
            id: hold
            PropertyAction { target: bn; property: "opacity"; value: 1 }
            PauseAnimation { duration: 6000 }
            NumberAnimation { target: bn; property: "opacity"; to: 0; duration: 500 }
        }
    }
}
