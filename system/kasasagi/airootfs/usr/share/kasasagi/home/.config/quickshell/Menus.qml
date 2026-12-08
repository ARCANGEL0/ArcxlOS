pragma Singleton

import QtQuick
import Quickshell

// One bar menu open at a time: DropPanels register here and the others close. Owns the click-outside catcher,
// one per screen (see ClickCatcher for why it's always mapped).
Singleton {
    id: menus
    signal opened(var who)
    property var current: null
    onOpened: who => menus.current = who
    function closed(who): void {
        if (current === who)
            current = null;
    }
    // a click on the bar that isn't a menu's trigger closes it
    function dismiss(): void {
        if (current?.catchOutside)
            current.closeRequested();
    }

    // the bar stays uncovered so its buttons still get the click
    Variants {
        model: Quickshell.screens
        ClickCatcher {
            required property var modelData
            screen: modelData
            topInset: Theme.barHeight
            active: menus.current?.catchOutside ?? false
            onClicked: menus.current?.closeRequested()
        }
    }
}
