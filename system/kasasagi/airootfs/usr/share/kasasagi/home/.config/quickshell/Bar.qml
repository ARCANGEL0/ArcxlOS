import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

// Top bar, one per screen (shell.qml). Three islands: left (workspaces, title), center (clock, notifications),
// right (status pills, readouts, battery). New readouts go in the right island's Box. Mode looks branch on
// Theme.icons (covert) and Theme.ice (bartmoss).
PanelWindow {
    id: bar
    required property var modelData

    screen: modelData
    anchors {
        top: true
        left: true
        right: true
    }
    // taller than the bar by covert's shadow; only the bar takes space and clicks
    implicitHeight: Theme.barHeight + Theme.barShade
    exclusiveZone: Theme.barHeight
    mask: Region {
        item: strip
    }
    color: "transparent"
    // hyprland.lua's layer rules match this
    WlrLayershell.namespace: "qs-bar"

    // covert: a solid strip
    Rectangle {
        id: strip
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: Theme.barHeight
        color: Theme.barFill
    }

    // bartmoss: the readouts sit on ink dithered out from the screen's edge (DitherShadow.qml)
    DitherShadow {
        visible: Theme.ice
        anchors.left: parent.left
        anchors.right: parent.right
        height: Theme.barHeight
        color: Theme.bg
        from: 0.9
    }

    // covert: the drop shadow
    Rectangle {
        visible: Theme.barShade > 0
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: strip.bottom
        height: Theme.barShade
        gradient: Gradient {
            GradientStop { position: 0; color: Theme.barShadow }
            GradientStop { position: 1; color: "transparent" }
        }
    }

    // covert: the bottom hairline
    Rectangle {
        visible: Theme.barLine.a > 0
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: strip.bottom
        height: 1
        color: Theme.barLine
    }

    IdleInhibitor {
        window: bar
        enabled: Lucid.on
    }

    // clicks no item takes close the open menu
    MouseArea {
        id: barArea
        anchors.fill: strip
        acceptedButtons: Qt.AllButtons
        onClicked: Menus.dismiss()
        // two-finger sideways swipe: one workspace per swipe on this screen; vertical scrolls pass through (volume uses them)
        property real swept: 0
        property bool stepped: false
        onWheel: w => {
            if (Math.abs(w.angleDelta.x) <= Math.abs(w.angleDelta.y)) {
                w.accepted = false;
                return;
            }
            swipeEnd.restart();
            if (stepped)
                return;
            swept += w.angleDelta.x;
            if (Math.abs(swept) >= 120) {
                Compositor.stepOn(bar.screen?.name ?? "", swept < 0 ? 1 : -1);
                stepped = true;
            }
        }
        // a pause ends the swipe
        Timer {
            id: swipeEnd
            interval: 220
            onTriggered: {
                barArea.swept = 0;
                barArea.stepped = false;
            }
        }
    }

    // the SIGNAL button (click: the radio panel), one per bar: covert's ear in the readout box by the volume; the framed
    // meter just before it
    Cava {
        id: signal
        parent: !Theme.icons ? signalOut : signalIn
        anchors.centerIn: parent
    }

    // left: workspaces, window title
    Island {
        id: left
        animateWidth: false
        cutLeft: false
        anchors.left: parent.left
        anchors.top: parent.top

        Workspaces {
            id: workspaces
            screenName: bar.screen?.name ?? ""
        }

        Divider {
            visible: title.visible && !Theme.icons
        }

        // takes the room up to the center island, elided
        WindowTitle {
            id: title
            readonly property real room: center.x - left.x - 2 * left.padding - left.cut - workspaces.implicitWidth
                - 2 * left.spacing - 4 - 8
            Layout.maximumWidth: Math.max(0, Math.min(640, room))
            visible: text.length > 0 && room > 40

            // double-click: toggle floating
            MouseArea {
                anchors.fill: parent
                onClicked: Menus.dismiss()
                onDoubleClicked: Quickshell.execDetached(["hyprctl", "dispatch", "hl.dsp.window.float({ action = \"toggle\" })"])
            }
        }
    }

    // center: weather, clock, notifications, rec dot; slides left if the right island grows into it
    Island {
        id: center
        spacing: 6
        cutLeft: false
        cutRight: false
        anchors.top: parent.top
        x: Math.round(Math.min((bar.width - width) / 2, right.x - width - 8))

        Box {
            cutLeft: true
            cutRight: false
            Clock {}
            // covert: the unseen-notifications badge by the date (9+)
            Item {
                Layout.alignment: Qt.AlignVCenter
                visible: Theme.icons && Notifs.unseen > 0
                implicitWidth: 20
                implicitHeight: 20
                scale: visible ? 1 : 0.4
                Behavior on scale {
                    NumberAnimation { duration: 260; easing.type: Easing.OutBack }
                }
                Rectangle {
                    anchors.centerIn: parent
                    width: 14
                    height: 14
                    rotation: 45
                    antialiasing: true
                    color: Theme.select
                }
                Text {
                    anchors.centerIn: parent
                    text: Notifs.unseen > 9 ? "9+" : String(Notifs.unseen)
                    color: Theme.selectFg
                    font.family: Theme.font
                    font.pixelSize: Notifs.unseen > 9 ? 8 : 10
                    font.bold: true
                }
            }
        }

        Status {
            id: kanji
        }
    }

    // right: status, readouts, battery
    RowLayout {
        id: right
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: 0

        Island {
            id: firstRight
            cutRight: false
            spacing: 6

            // pills for what's switched on (warnings live on the 監視 badge)
            StatusPill {
                Layout.alignment: Qt.AlignVCenter
                kind: "white"
                icon: true
                bare: Theme.icons
                text: Theme.icons ? Theme.ico(0xf0208) : Theme.glyph(0xf0208)
                visible: Lucid.on
            }
            StatusPill {
                Layout.alignment: Qt.AlignVCenter
                kind: "white"
                bare: Theme.icons
                text: Theme.icons ? Theme.ico(0xf04b3) : "DIVE"
                visible: ServerMode.on
            }
            // VEIL: the VPN pill, up while any tunnel is (WireGuard, OpenVPN, Tailscale exit node); yellow
            // while connecting
            StatusPill {
                readonly property bool connecting: Vpn.connecting || Ovpn.connecting || Tailscale.connecting
                readonly property bool up: Vpn.activeTunnel !== null || Ovpn.active !== null || Tailscale.exitNode !== null
                Layout.alignment: Qt.AlignVCenter
                kind: connecting ? "caution" : Theme.ice ? "black" : "info"
                bare: Theme.icons
                text: Theme.icons ? Theme.ico(0xf099d) : "VEIL" + (connecting ? "…" : "")
                visible: connecting || up
            }
            // paranoid mode; covert shows it in its status triangle instead
            StatusPill {
                Layout.alignment: Qt.AlignVCenter
                kind: Theme.ice ? "black" : "info"
                text: "ICE"
                visible: Paranoid.on && !Theme.icons
            }
            // DNS going around the VPN (Exposure.qml)
            StatusPill {
                Layout.alignment: Qt.AlignVCenter
                kind: "danger"
                blink: true
                triangle: true
                bare: Theme.icons
                text: Theme.icons ? Theme.ico(0xf0ecc) : "DNS LEAK"
                visible: Exposure.leak
            }

            Item {
                id: signalOut
                visible: !Theme.icons
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: signal.implicitWidth
                implicitHeight: signal.implicitHeight
            }
            // readouts: volume, language, bluetooth, network. Volume and language stay grey until changed or hovered
            Box {
                id: volBox
                cut: 6
                outline: Theme.border

                Item {
                    id: signalIn
                    visible: Theme.icons
                    implicitWidth: signal.implicitWidth
                    implicitHeight: signal.implicitHeight
                }
                Rectangle {
                    visible: Theme.icons
                    Layout.preferredWidth: 2
                    Layout.preferredHeight: 14
                    Layout.alignment: Qt.AlignVCenter
                    color: Theme.border
                }
                Volume {
                    id: volItem
                    property bool lit: false
                    // lit while in use: covert gold, Replika green
                    color: lit || volHover.hovered ? (muted ? Theme.muted : Theme.icons ? Theme.accent : Theme.green) : Theme.muted
                    Behavior on color {
                        enabled: Theme.icons
                        ColorAnimation { duration: 260 }
                    }
                    onLevelChanged: if (visible) flash()
                    onMutedChanged: if (visible) flash()
                    function flash() {
                        lit = true;
                        volTimer.restart();
                    }
                    HoverHandler {
                        id: volHover
                    }
                    Timer {
                        id: volTimer
                        interval: 2000
                        onTriggered: volItem.lit = false
                    }
                }
                Rectangle {
                    Layout.preferredWidth: 2
                    Layout.preferredHeight: 14
                    Layout.alignment: Qt.AlignVCenter
                    color: Theme.border
                }
                Language {
                    id: langItem
                    property bool lit: false
                    color: lit || langHover.hovered ? (Theme.icons ? Theme.accent : Theme.amber) : Theme.muted
                    Behavior on color {
                        enabled: Theme.icons
                        ColorAnimation { duration: 260 }
                    }
                    onLayoutChanged: {
                        lit = true;
                        langTimer.restart();
                    }
                    HoverHandler {
                        id: langHover
                    }
                    Timer {
                        id: langTimer
                        interval: 2000
                        onTriggered: langItem.lit = false
                    }
                }
                Rectangle {
                    // no adapter, no readout or divider
                    visible: btInd.visible
                    Layout.preferredWidth: 2
                    Layout.preferredHeight: 14
                    Layout.alignment: Qt.AlignVCenter
                    color: Theme.border
                }
                BluetoothIndicator {
                    id: btInd
                    Layout.alignment: Qt.AlignVCenter
                }
                Rectangle {
                    Layout.preferredWidth: 2
                    Layout.preferredHeight: 14
                    Layout.alignment: Qt.AlignVCenter
                    color: Theme.border
                }
                Network {
                    id: netItem
                    Layout.alignment: Qt.AlignVCenter
                    Layout.maximumWidth: 130
                }
            }

            Box {
                // outlined while discharging, or on mains with no battery
                ring: (!batItem.present || !batItem.full) && !Theme.quietFull
                cutTopLeft: true
                // cyan on mains, white charging, orange full, else the health colour; covert draws its own icon
                fill: Theme.quietFull ? "transparent" : !batItem.present ? Theme.cyan : batItem.charging ? Theme.fg : batItem.full ? Theme.accent : batItem.levelColor
                Battery {
                    id: batItem
                    onAccent: true
                }
            }
        }
    }
}
