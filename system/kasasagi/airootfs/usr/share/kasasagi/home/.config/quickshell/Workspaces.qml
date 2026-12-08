import QtQuick
import Quickshell

// Bar workspaces (Compositor.qml): numerals, the focused one in kanji; click one, or scroll over them. Switching
// wipes the fill in from the old workspace's side in four hard steps (covert fades). Urgent ones blink yellow.
Item {
    id: root
    // empty: every workspace
    property string screenName: ""

    readonly property var kanji: ({
        "1": "一", "2": "二", "3": "三", "4": "四", "5": "五", "6": "六", "7": "七", "8": "八", "9": "九", "10": "十"
    })

    implicitWidth: row.implicitWidth
    implicitHeight: 24

    // the previously focused one, so the wipe knows its side
    readonly property string focusName: Compositor.names.find(n => Compositor.workspaces[n]?.focused) ?? ""
    property string prevName: ""
    property string curName: ""
    onFocusNameChanged: {
        prevName = curName;
        curName = focusName;
    }

    readonly property var shown: Compositor.names.filter(n => !root.screenName || Compositor.workspaces[n]?.output === root.screenName)

    // the wheel over them steps to the next / previous one on this output, wrapping (a notch each; touchpads add up)
    property real wheelSum: 0
    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: e => {
            root.wheelSum += e.angleDelta.y || -e.angleDelta.x;
            if (Math.abs(root.wheelSum) < 120)
                return;
            Menus.dismiss();
            Compositor.stepOn(root.screenName, root.wheelSum > 0 ? -1 : 1);
            root.wheelSum = 0;
        }
    }

    Row {
        id: row
        spacing: 4

        Repeater {
            // ScriptModel diffs, so existing buttons stay instead of rebuilding
            model: ScriptModel {
                values: root.shown
            }

            delegate: Item {
                id: ws
                // state is looked up by name, so updates don't rebuild the button
                required property string modelData
                readonly property var info: Compositor.workspaces[modelData] ?? ({})
                readonly property bool focused: info.focused ?? false

                width: Math.max(30, label.implicitWidth + 14)
                height: 24
                transformOrigin: Item.Center

                property bool ready: false
                property bool wiping: false
                readonly property bool outlined: info.visible && !focused && !flash
                property real frac: 1
                property bool fromLeft: true
                Component.onCompleted: ready = true

                readonly property bool urgent: info.urgent ?? false
                property bool flash: false
                onUrgentChanged: flash = urgent
                Timer {
                    running: ws.urgent
                    interval: 450
                    repeat: true
                    onTriggered: ws.flash = !ws.flash
                }
                onFocusedChanged: {
                    if (focused && ready) {
                        Sound.play("tick");
                        Qt.callLater(startWipe);
                    }
                }
                function startWipe() {
                    fromLeft = Compositor.names.indexOf(root.prevName) < Compositor.names.indexOf(modelData);
                    // covert fades its fill instead (below)
                    if (Theme.glitch)
                        wipe.restart();
                }

                // orange with black numerals; focused white; on another monitor an outline
                ChamferFrame {
                    anchors.fill: parent
                    cut: ws.focused ? 6 : 0
                    cutTop: true
                    strokeWidth: 0
                    fill: ws.outlined || (Theme.icons && ws.focused && !ws.flash) ? "transparent" : ws.flash ? Theme.caution : ws.focused && !ws.wiping ? Theme.wsActive : Theme.wsIdle
                }

                // covert: crossfade between old and new
                Rectangle {
                    anchors.fill: parent
                    visible: Theme.icons
                    color: Theme.wsActive
                    opacity: ws.focused && !ws.flash ? 1 : 0
                    Behavior on opacity {
                        NumberAnimation { duration: 200; easing.type: Easing.InOutQuad }
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    visible: ws.outlined
                    color: "transparent"
                    border.width: 2
                    border.color: Theme.wsAway
                }

                ChamferFrame {
                    anchors.fill: parent
                    cut: 0
                    strokeWidth: 0
                    fill: Theme.fg
                    opacity: mouse.containsMouse && !ws.focused ? 0.25 : 0

                    Behavior on opacity {
                        NumberAnimation { duration: 120 }
                    }
                }

                // the wipe, clipped to what's covered so far
                Item {
                    visible: ws.wiping
                    height: parent.height
                    width: Math.round(ws.width * ws.frac)
                    x: ws.fromLeft ? 0 : ws.width - width
                    clip: true

                    ChamferFrame {
                        x: -parent.x
                        width: ws.width
                        height: ws.height
                        cut: 6
                        cutTop: true
                        strokeWidth: 0
                        fill: Theme.wsActive
                    }
                }

                SequentialAnimation {
                    id: wipe
                    PropertyAction { target: ws; property: "wiping"; value: true }
                    PropertyAction { target: ws; property: "frac"; value: 0.25 }
                    PauseAnimation { duration: 30 }
                    PropertyAction { target: ws; property: "frac"; value: 0.5 }
                    PauseAnimation { duration: 30 }
                    PropertyAction { target: ws; property: "frac"; value: 0.75 }
                    PauseAnimation { duration: 30 }
                    PropertyAction { target: ws; property: "frac"; value: 1 }
                    PropertyAction { target: ws; property: "wiping"; value: false }
                }

                BarText {
                    id: label
                    anchors.centerIn: parent
                    text: ws.focused && !Theme.english ? (root.kanji[ws.modelData] ?? ws.modelData) : ws.modelData
                    color: ws.flash ? "#000000" : ws.outlined ? Theme.wsAway : ws.focused ? Theme.wsActiveFg : Theme.wsIdleFg
                    Behavior on color {
                        enabled: Theme.icons
                        ColorAnimation { duration: 200; easing.type: Easing.InOutQuad }
                    }
                    // kanji in Noto medium like the 監視 badge; numerals bold
                    readonly property bool isKanji: ws.focused && !Theme.english && root.kanji[ws.modelData] !== undefined
                    font.family: isKanji ? "Noto Sans CJK JP" : Theme.font
                    font.weight: isKanji ? Font.Medium : Font.Bold
                }

                MouseArea {
                    id: mouse
                    anchors.fill: parent
                    onClicked: {
                        Menus.dismiss();
                        Compositor.activate(ws.modelData);
                    }
                }
            }
        }
    }
}
