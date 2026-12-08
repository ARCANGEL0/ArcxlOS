import QtQuick
import QtQuick.Layouts

// Covert's summary bar over a list: label left, count right. Covert only.
Rectangle {
    id: bar
    property string label: ""
    property string value: ""
    visible: Theme.icons
    Layout.fillWidth: true
    implicitHeight: 26
    color: Theme.soft
    Text {
        x: 10
        anchors.verticalCenter: parent.verticalCenter
        text: bar.label
        color: Theme.selectFg
        font.family: Theme.font
        font.pixelSize: 12
        font.letterSpacing: 1
    }
    Text {
        anchors.right: parent.right
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        text: bar.value
        color: Theme.selectFg
        font.family: Theme.font
        font.pixelSize: 12
        font.weight: Font.DemiBold
        font.features: { "tnum": 1 }
    }
}
