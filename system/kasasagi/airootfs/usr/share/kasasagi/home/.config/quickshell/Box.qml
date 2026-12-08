import QtQuick
import QtQuick.Layouts

// Outline or solid block around a bar item. Set `visible` on the Box itself when the item can hide
// (binding it to the item's visibility would hide the item for good).
Item {
    default property alias content: inner.data
    property int padding: 8
    // transparent: outline only
    property color fill: "transparent"
    property color outline: Theme.frame
    // which bottom corners are cut
    property bool cutLeft: false
    property bool cutRight: true
    property bool cutTopLeft: false
    // 0: square (passive readouts); cut corners mark interactive ones
    property int cut: 6
    // white border along the chamfer
    property bool ring: false

    implicitWidth: inner.implicitWidth + padding * 2 + 4
    implicitHeight: 26
    Layout.alignment: Qt.AlignVCenter

    ChamferFrame {
        anchors.fill: parent
        cut: parent.cut
        cutLeft: parent.cutLeft && parent.cut > 0
        cutRight: parent.cutRight && parent.cut > 0
        cutTopLeft: parent.cutTopLeft && parent.cut > 0
        fill: parent.fill
        // outline-only boxes disappear where the mode draws none (covert)
        stroke: parent.ring ? Theme.fg : parent.fill.a > 0 ? parent.fill : Theme.boxed ? parent.outline : "transparent"
    }

    RowLayout {
        id: inner
        anchors.fill: parent
        anchors.leftMargin: parent.padding + 2
        anchors.rightMargin: parent.padding + 2
        spacing: 8
    }
}
