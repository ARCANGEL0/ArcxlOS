import QtQuick

// Small ON / OFF tag (like SIGNAL's EIN / STUMM). `marked`: chosen but not live. `clickable` makes it a switch.
Rectangle {
    id: tag
    property string text: ""
    property bool on: false
    property bool clickable: false
    property bool marked: false
    signal clicked

    implicitWidth: label.implicitWidth + 14
    implicitHeight: 18
    color: on ? Theme.accent : "transparent"
    border.width: on ? 0 : 1
    border.color: marked ? Theme.fg : Theme.border

    BarText {
        id: label
        anchors.centerIn: parent
        text: tag.text
        color: tag.on ? Theme.bg : tag.marked ? Theme.fg : Theme.muted
        font.pixelSize: Theme.fontSize - 4
        font.letterSpacing: 1
    }
    MouseArea {
        anchors.fill: parent
        anchors.margins: -3
        enabled: tag.clickable
        cursorShape: Qt.PointingHandCursor
        onClicked: tag.clicked()
    }
}
