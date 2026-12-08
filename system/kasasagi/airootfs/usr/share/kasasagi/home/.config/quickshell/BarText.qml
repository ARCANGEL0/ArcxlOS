import QtQuick

Text {
    color: Theme.fg
    font.family: Theme.font
    font.pixelSize: Theme.fontSize
    font.capitalization: Font.AllUppercase
    verticalAlignment: Text.AlignVCenter
    // Theme.ico() output is rich text
    textFormat: text.startsWith("<span") ? Text.RichText : Text.AutoText
}
