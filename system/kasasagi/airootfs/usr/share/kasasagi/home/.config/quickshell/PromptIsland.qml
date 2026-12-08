import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

// The floating prompt the launcher and the clipboard share: window, frame, title bar, key hints and the prompt
// line; the user's content goes under it. Arrows, Tab and Ctrl+J/K/N/P move through `list`; Enter is
// `accepted`, Esc closes, other Ctrl+keys go to `ctrlKey`.
Scope {
    id: island
    property bool open: false
    property string layerName: ""
    property int islandWidth: 560
    property string title: ""
    property string titleNote: ""
    property string titleCount: ""
    property string prompt: ""
    property string placeholder: ""
    property string count: ""
    property var keys: []
    property string query: ""
    property Item list: null
    default property alias content: column.data
    signal edited(string text)
    signal accepted
    signal ctrlKey(var event)

    function step(d) {
        if (list)
            list.currentIndex = Math.max(0, Math.min(list.count - 1, list.currentIndex + d));
    }

    ClickCatcher {
        screen: Theme.focusedScreen
        active: island.open
        onClicked: island.open = false
    }

    PanelWindow {
        screen: Theme.focusedScreen
        visible: island.open
        anchors.top: true
        margins.top: Math.round((screen?.height ?? 1080) * 0.18)
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        WlrLayershell.namespace: island.layerName
        // room for Replika's shadow on both sides, so the card stays centred
        implicitWidth: card.width + shadow.offset * 2
        implicitHeight: card.height + shadow.offset
        color: "transparent"

        Item {
            id: card
            x: shadow.offset
            width: island.islandWidth
            height: 28 + 12 + column.implicitHeight + 34
            opacity: island.open ? 1 : 0
            scale: island.open ? 1 : 0.96
            Behavior on opacity {
                NumberAnimation { duration: Theme.glitch ? 140 : 240 }
            }
            Behavior on scale {
                NumberAnimation { duration: Theme.glitch ? 200 : Theme.motionMs; easing.type: Theme.motionEase }
            }

            // a window: the frame lit, the shadow in the frame's resting colour
            HatchShadow { id: shadow; color: Theme.frame }
            MenuFrame { id: frame; w: 0; shards: true; anchors.fill: parent }
            WindowFrame { anchors.fill: parent }

            Row {
                anchors.left: parent.left
                anchors.leftMargin: 14
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 6
                spacing: 16
                Repeater {
                    model: island.keys
                    KeyCap {
                        required property var modelData
                        key: modelData[0]
                        label: modelData[1]
                    }
                }
            }

            Rectangle {
                id: titleBar
                x: 2
                y: 2
                width: parent.width - 4
                height: 26
                // no band: the title as text, TITLE > (covert keeps its dark band)
                color: Theme.icons ? Theme.frameLive : "transparent"
                TitlePill {
                    id: titleText
                    boxed: false
                    textColor: Theme.icons ? Theme.bandTitle : Theme.fg
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: island.title
                }
                WindowChevron {
                    id: titleChevron
                    visible: !Theme.icons
                    anchors.left: titleText.right
                    anchors.leftMargin: Theme.icons ? 0 : 8
                    width: Theme.icons ? 0 : implicitWidth
                    anchors.verticalCenter: parent.verticalCenter
                }
                BarText {
                    anchors.left: titleChevron.right
                    anchors.leftMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    visible: island.titleNote !== "" && !Theme.english
                    text: island.titleNote
                    font.family: "Noto Sans CJK JP"
                    color: Theme.icons ? Theme.bandFg : Theme.muted
                    font.pixelSize: Theme.fontSize - 1
                }
                BarText {
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    visible: island.titleCount !== "" && !Theme.icons
                    text: "[" + island.titleCount + "]"
                    color: Theme.accent
                    font.pixelSize: Theme.fontSize - 3
                    font.letterSpacing: 1
                }
            }

            ColumnLayout {
                id: column
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: titleBar.bottom
                anchors.margins: 16
                anchors.topMargin: 14
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    BarText {
                        text: island.prompt
                        color: Theme.accent
                        font.family: Theme.font
                        font.pixelSize: 18
                    }
                    Item {
                        Layout.fillWidth: true
                        implicitHeight: 28
                        TextInput {
                            id: search
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.min(contentWidth + 2, parent.width - 20)
                            color: Theme.fg
                            font.family: Theme.font
                            font.pixelSize: 18
                            clip: true
                            focus: island.open
                            cursorVisible: false
                            cursorDelegate: Item {}
                            text: island.query
                            onTextChanged: {
                                island.edited(text);
                                if (island.list)
                                    island.list.currentIndex = 0;
                            }
                            onAccepted: island.accepted()
                            Keys.onEscapePressed: island.open = false
                            Keys.onUpPressed: island.step(-1)
                            Keys.onDownPressed: island.step(1)
                            Keys.onTabPressed: if (island.list) island.list.currentIndex = (island.list.currentIndex + 1) % Math.max(1, island.list.count)
                            Keys.onPressed: e => {
                                if (!(e.modifiers & Qt.ControlModifier))
                                    return;
                                if (e.key === Qt.Key_J || e.key === Qt.Key_N)
                                    island.step(1);
                                else if (e.key === Qt.Key_K || e.key === Qt.Key_P)
                                    island.step(-1);
                                else {
                                    island.ctrlKey(e);
                                    return;
                                }
                                e.accepted = true;
                            }
                        }
                        // covert: a thin line that breathes instead of the block
                        Rectangle {
                            x: search.text.length ? search.width + 2 : 0
                            anchors.verticalCenter: parent.verticalCenter
                            width: Theme.glitch ? 11 : 2
                            height: 20
                            color: Theme.fg
                            SequentialAnimation on opacity {
                                running: island.open
                                loops: Animation.Infinite
                                NumberAnimation { to: 1; duration: Theme.glitch ? 0 : 420; easing.type: Easing.InOutSine }
                                PauseAnimation { duration: Theme.glitch ? 530 : 220 }
                                NumberAnimation { to: 0; duration: Theme.glitch ? 0 : 420; easing.type: Easing.InOutSine }
                                PauseAnimation { duration: Theme.glitch ? 530 : 220 }
                            }
                        }
                        BarText {
                            visible: search.text.length === 0
                            x: 18
                            anchors.verticalCenter: parent.verticalCenter
                            text: island.placeholder
                            color: Theme.border
                            font.pixelSize: Theme.fontSize - 2
                            font.letterSpacing: 1
                        }
                    }
                    BarText {
                        visible: island.count !== "" && !Theme.icons
                        text: island.count
                        color: Theme.cyan
                        font.pixelSize: Theme.fontSize - 3
                        font.letterSpacing: 1
                    }
                }
                Rectangle {
                    Layout.fillWidth: true
                    Layout.bottomMargin: 4
                    implicitHeight: 1
                    color: Theme.border
                }
            }
        }
    }
}
