import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell

// A bar cell: a tab with cut bottom corners; children go in a row. Publishes its rect to BarRects so the
// backdrop can draw around it.
Item {
    default property alias content: row.data
    // drawn behind the content; rowX is where the content starts
    property alias underlay: under.data
    readonly property real rowX: row.x
    property int padding: 12
    property int spacing: 12
    // size of the diagonal cut on the bottom corners
    property int cut: 8
    // off where the cell meets the screen edge
    property bool cutLeft: true
    property bool cutRight: true

    // whole pixels, so dropdowns line up with the edges
    implicitWidth: Math.round(row.implicitWidth + padding * 2 + (cutLeft ? cut / 2 : 0) + (cutRight ? cut / 2 : 0))
    implicitHeight: Theme.barHeight - 2

    // off for cells whose text changes length (window title), or the neighbours slide
    property bool animateWidth: true

    // republished on move and every couple of seconds, in case a parent moved it
    readonly property string screenName: QsWindow.window?.screen?.name ?? ""
    readonly property string rectKey: "island-" + Math.floor(Math.random() * 1e9)
    function publish() {
        const p = mapToItem(null, 0, 0);
        BarRects.set(screenName, rectKey, visible && width > 0 ? [p.x, p.y, width, height] : null);
    }
    onXChanged: publish()
    onYChanged: publish()
    onWidthChanged: publish()
    onVisibleChanged: publish()
    onScreenNameChanged: publish()
    Component.onCompleted: Qt.callLater(publish)
    Component.onDestruction: BarRects.set(screenName, rectKey, null)
    Timer {
        interval: 2000
        running: true
        repeat: true
        onTriggered: parent.publish()
    }

    Behavior on implicitWidth {
        enabled: animateWidth
        NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
    }

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            fillColor: Theme.island
            strokeColor: "transparent"
            startX: 0
            startY: 0
            PathLine { x: width; y: 0 }
            PathLine { x: width; y: height - (cutRight ? cut : 0) }
            PathLine { x: width - (cutRight ? cut : 0); y: height }
            PathLine { x: cutLeft ? cut : 0; y: height }
            PathLine { x: 0; y: height - (cutLeft ? cut : 0) }
            PathLine { x: 0; y: 0 }
        }
    }

    Item {
        id: under
        anchors.fill: parent
    }

    RowLayout {
        id: row
        anchors.centerIn: parent
        spacing: parent.spacing
    }
}
