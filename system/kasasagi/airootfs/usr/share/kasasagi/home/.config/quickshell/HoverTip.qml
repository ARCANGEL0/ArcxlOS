import QtQuick
import Quickshell
import Quickshell.Wayland

// Covert's hover tooltip under a bar item: name and value, then the mouse actions (`hints`: [key, action]).
// `target` is the item's MouseArea (clicks hide it). Covert only.
Item {
    id: tip
    required property MouseArea target
    property string text: ""
    property var hints: []
    // hidden while the item's own menu is open
    property bool suppress: false
    onSuppressChanged: if (suppress) {
        delay.stop();
        shown = false;
    }
    property bool shown: false
    // mapToItem isn't reactive: the position is recomputed on open
    property int leftMargin: 4
    onShownChanged: {
        if (shown) {
            const p = target.mapToItem(null, target.width / 2, 0);
            // kept 4 px inside the screen (the battery's ran off the right)
            const screenW = target.QsWindow.window?.screen?.width ?? 1920;
            leftMargin = Math.max(4, Math.min(Math.round(p.x - box.implicitWidth / 2), screenW - box.implicitWidth - 4));
        }
    }

    Timer {
        id: delay
        interval: 450
        onTriggered: tip.shown = Theme.icons && hover.hovered && !tip.suppress && tip.text.length > 0
    }

    // on the item, not a child: a child's hover only reaches the topmost child, and DropPanel's catcher sits
    // over the MouseArea
    HoverHandler {
        id: hover
        parent: tip.target.parent
        cursorShape: Qt.PointingHandCursor
        onHoveredChanged: {
            if (hovered)
                delay.restart();
            else {
                delay.stop();
                tip.shown = false;
            }
        }
    }
    Connections {
        target: tip.target
        function onPressed() {
            delay.stop();
            tip.shown = false;
        }
    }

    PanelWindow {
        visible: tip.shown
        screen: tip.target.QsWindow.window?.screen ?? null
        anchors.top: true
        anchors.left: true
        margins.top: Theme.barHeight + 6
        margins.left: tip.leftMargin
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        mask: Region {}
        implicitWidth: box.implicitWidth
        implicitHeight: box.implicitHeight
        color: "transparent"

        Column {
            id: box
            spacing: 3
            Rectangle {
                width: name.implicitWidth + 20
                height: 26
                color: Qt.alpha(Theme.chipDeep, 0.92)
                Text {
                    id: name
                    anchors.centerIn: parent
                    text: tip.text
                    color: Theme.fg
                    font.family: Theme.font
                    font.pixelSize: 13
                    font.letterSpacing: 1
                    font.capitalization: Font.AllUppercase
                }
            }
            Rectangle {
                visible: tip.hints.length > 0
                width: keys.implicitWidth + 20
                height: 24
                color: Qt.alpha(Theme.chipDeep, 0.92)
                Text {
                    id: keys
                    anchors.centerIn: parent
                    textFormat: Text.StyledText
                    text: tip.hints.map(h => "<font color='" + Theme.accent + "'>[" + h[0] + "]</font> " + h[1]).join("&nbsp;&nbsp;&nbsp;")
                    color: Theme.soft
                    font.family: Theme.font
                    font.pixelSize: 12
                }
            }
        }
    }
}
