pragma Singleton

import QtQuick
import Quickshell

// Jacked into bartmoss: the layer mark on the display organizer's screen (DisplaysReplika / DisplaysBartmoss) flips it,
// BlackIce.qml follows it. Covert overrides it. Saved in ~/.local/state/quickshell/blackjack.
Singleton {
    property alias on: flag.on
    // the two layers' marks (the organizer screen, the desktop's datasheet), 11x11 for PixelIcon: Signalis's downward
    // triangle for Replika, broken signal bars for bartmoss
    readonly property var marks: [
        ["xxxxxxxxxxx", ".xxxxxxxxx.", ".xxxxxxxxx.", "..xxxxxxx..", "..xxxxxxx..", "...xxxxx...", "...xxxxx...", "....xxx....", "....xxx....", ".....x.....", "..........."],
        ["...........", "...........", "xxxxxxx....", "...........", "...xxxxxxxx", "...........", "xxx..xxxxx.", "...........", ".xxxxxx..xx", "...........", "..........."]
    ]
    readonly property color red: "#d41900"

    SavedFlag {
        id: flag
        name: "blackjack"
    }
}
