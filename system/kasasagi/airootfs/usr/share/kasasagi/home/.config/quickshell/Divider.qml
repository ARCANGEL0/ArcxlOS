import QtQuick
import QtQuick.Layouts

// The mark between items on the bar: Replika a crosshair, bartmoss a square dot (none in covert).
Item {
    Layout.preferredWidth: 9
    Layout.preferredHeight: 9
    Layout.alignment: Qt.AlignVCenter
    Rectangle { visible: !Theme.ice; x: 0; y: 4; width: 9; height: 1; color: Theme.muted }
    Rectangle { visible: !Theme.ice; x: 4; y: 0; width: 1; height: 9; color: Theme.muted }
    Rectangle { visible: Theme.ice; x: 2; y: 2; width: 5; height: 5; color: Theme.muted }
}
