import QtQuick

// Pixel art from strings: one string per row, "x" lit, anything else empty. `px` is the size of a pixel.
Grid {
    id: icon
    required property var art
    property int px: 2
    property color color: Theme.fg
    columns: art[0].length

    Repeater {
        model: icon.art.length * icon.columns
        Rectangle {
            required property int index
            width: icon.px
            height: icon.px
            color: icon.art[Math.floor(index / icon.columns)][index % icon.columns] === "x" ? icon.color : "transparent"
        }
    }
}
