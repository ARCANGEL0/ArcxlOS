import QtQuick

// Frame for the prompt menus (launcher, clipboard): an outline; covert a frameless slab.
Item {
    id: frame
    property color fill: Theme.bg
    // red outline
    property bool live: false
    property color stroke: live ? Theme.frameLive : Theme.edge
    property real w: Theme.icons ? 0 : 2

    // covert's shard texture
    property alias shards: bg.shards
    CarbonBg { id: bg; anchors.fill: parent }
    Rectangle { x: 0; y: 0; width: parent.width; height: frame.w; color: frame.stroke }
    Rectangle { x: 0; y: parent.height - frame.w; width: parent.width; height: frame.w; color: frame.stroke }
    Rectangle { x: 0; y: 0; width: frame.w; height: parent.height; color: frame.stroke }
    Rectangle { x: parent.width - frame.w; y: 0; width: frame.w; height: parent.height; color: frame.stroke }
}
