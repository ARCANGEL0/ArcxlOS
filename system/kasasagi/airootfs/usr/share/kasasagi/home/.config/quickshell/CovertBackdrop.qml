import QtQuick
import Quickshell

// Covert's desktop: the newest image in the pictures folder's Wallpapers (Wallpaper.qml), cropped, with a vignette;
// darker while the workspace has windows (`dim`).
Item {
    id: cb
    property bool dim: false
    // canvases don't paint while hidden: repaint when covert comes on
    onVisibleChanged: if (visible) vignette.requestPaint()

    Image {
        id: photo
        anchors.fill: parent
        source: Wallpaper.source
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
        // decoded at screen width, not the camera's (a 4000 px photo would sit in memory at full size)
        sourceSize.width: cb.width
        opacity: status === Image.Ready ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 700; easing.type: Easing.OutCubic } }
    }

    Canvas {
        id: vignette
        anchors.fill: parent
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d");
            const w = width, h = height;
            ctx.reset();
            const v = ctx.createRadialGradient(w / 2, h / 2, h * 0.3, w / 2, h / 2, Math.hypot(w, h) * 0.6);
            v.addColorStop(0, "rgba(0,0,0,0)");
            v.addColorStop(1, "rgba(0,0,0,0.55)");
            ctx.fillStyle = v;
            ctx.fillRect(0, 0, w, h);
        }
    }

    Rectangle {
        anchors.fill: parent
        color: "#000000"
        opacity: cb.dim ? 0.3 : 0
        Behavior on opacity { NumberAnimation { duration: 600; easing.type: Easing.OutCubic } }
    }
}
