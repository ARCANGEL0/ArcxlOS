pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Pipewire

// Screen capture from PipeWire's nodes, no processes:
//   sharing  something captures the screen (a Stream/Output/Video node; webcams don't make one)
//   portal   the desktop portal is casting (an xdpw-stream node); Notifs holds popups back meanwhile
Singleton {
    id: root

    readonly property var nodes: Pipewire.nodes.values
    readonly property bool sharing: nodes.some(n => n.isStream && n.properties?.["media.class"] === "Stream/Output/Video")
    readonly property bool portal: nodes.some(n => String(n.name ?? "").startsWith("xdpw-stream")
        || Object.values(n.properties ?? {}).some(v => String(v).startsWith("xdpw-stream")))
}
