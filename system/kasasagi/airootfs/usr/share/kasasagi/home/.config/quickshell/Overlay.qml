import QtQuick
import Quickshell
import Quickshell.Wayland

// A full-screen overlay window (cheat sheet, switcher, display organizer, quickhacks, save screen). Each sets
// its screen, visibility, `layerName` (for hyprland.lua's rules) and colour; `keys` holds the keyboard.
PanelWindow {
    property string layerName: ""
    property bool keys: true
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: keys ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    WlrLayershell.namespace: layerName
}
