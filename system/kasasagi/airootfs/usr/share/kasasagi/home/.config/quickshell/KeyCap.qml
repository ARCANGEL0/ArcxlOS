import QtQuick

// Key hint, as a command palette prints it: [ENTER] Run, in the accent. Covert: gold [F], the word in its soft grey.
Row {
    id: cap
    property string key
    property string label
    spacing: 6

    BarText {
        anchors.verticalCenter: parent.verticalCenter
        text: "[" + cap.key + "]"
        color: Theme.accent
        font.pixelSize: Theme.fontSize - 3
    }
    BarText {
        anchors.verticalCenter: parent.verticalCenter
        text: cap.label
        color: Theme.icons ? Theme.soft : Theme.accent
        font.pixelSize: Theme.fontSize - 3
        font.letterSpacing: 1
    }
}
