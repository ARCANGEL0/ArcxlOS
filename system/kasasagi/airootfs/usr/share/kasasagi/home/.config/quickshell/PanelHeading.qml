import QtQuick
import QtQuick.Layouts

// Panel section heading: caps, a rule, an optional StateTag switch at the right (`tag`).
RowLayout {
    id: head
    property alias text: label.text
    // empty: no switch
    property string tag: ""
    property bool tagOn: false
    signal tagClicked

    Layout.fillWidth: true
    spacing: 8

    BarText {
        id: label
        color: Theme.accent
        font.pixelSize: Theme.fontSize - 2
        font.letterSpacing: 2
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.alignment: Qt.AlignVCenter
        implicitHeight: 1
        color: Theme.border
    }

    StateTag {
        visible: head.tag.length > 0
        text: head.tag
        on: head.tagOn
        clickable: true
        onClicked: head.tagClicked()
    }
}
