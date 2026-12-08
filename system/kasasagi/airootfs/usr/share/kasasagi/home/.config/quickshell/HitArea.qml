import QtQuick

// A bar item's click and hover area, padded (`padX`, `padY`) so it's easy to hit. Override what differs.
MouseArea {
    property real padX: 10
    property real padY: 6
    anchors.fill: parent
    anchors.leftMargin: -padX
    anchors.rightMargin: -padX
    anchors.topMargin: -padY
    anchors.bottomMargin: -padY
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
}
