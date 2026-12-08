import QtQuick
import Quickshell
import Quickshell.Wayland

// Full-screen layer under an open menu; a click outside closes it. Stays mapped and only toggles its input
// region: mapping it on open under a resting pointer grabs Hyprland's pointer focus and eats the next bar click.
PanelWindow {
    id: catcher
    property bool active: false
    // keep the bar clear so it stays clickable
    property int topInset: 0
    signal clicked

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    margins.top: topInset
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "qs-click-catcher"
    mask: active ? full : none

    Region {
        id: none
    }
    Region {
        id: full
        item: area
    }

    MouseArea {
        id: area
        anchors.fill: parent
        enabled: catcher.active
        acceptedButtons: Qt.AllButtons
        onClicked: catcher.clicked()
    }
}
