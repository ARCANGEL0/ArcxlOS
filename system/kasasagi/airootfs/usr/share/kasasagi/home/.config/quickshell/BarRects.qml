pragma Singleton

import QtQuick
import Quickshell

// Where the bar's islands sit per screen, so backdrop effects can stay off them. Islands publish under
// their own key; list(screen) returns [[x, y, w, h], ...].
Singleton {
    id: root
    property var rects: ({})

    function set(screen, key, r) {
        if (!screen)
            return;
        const all = Object.assign({}, rects);
        const mine = Object.assign({}, all[screen] ?? {});
        if (r)
            mine[key] = r;
        else
            delete mine[key];
        all[screen] = mine;
        rects = all;
    }
    function list(screen) {
        return Object.values(rects[screen] ?? {});
    }
}
