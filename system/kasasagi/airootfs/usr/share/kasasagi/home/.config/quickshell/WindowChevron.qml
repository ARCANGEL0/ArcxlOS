import QtQuick

// The accent chevron after a window's title (TITLE >), as a command line's prompt
BarText {
    text: ">"
    color: Theme.accent
    font.family: Theme.pixelFont
    font.pixelSize: Theme.fontSize + 4
}
