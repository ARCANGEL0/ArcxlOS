import QtQuick
import QtQuick.Layouts
import Quickshell

// Notification log (under the calendar in CalendarPanel; Notifs is the daemon). One line per message, newest
// first; click to unfold and copy, ✕ dismisses one still on screen. Covert: inventory cells.
Item {
    id: root
    property real maxHeight: 260
    Layout.fillWidth: true
    implicitHeight: Math.min(content.implicitHeight, maxHeight)

    property int unfolded: -1
    // the line the calendar's keys are on (-1 none)
    property int keyIndex: -1

    function openLine(i) {
        const n = Notifs.history[i];
        if (!n)
            return;
        unfolded = unfolded === i ? -1 : i;
        const body = (n.body ?? "").replace(/<[^>]*>/g, "");
        Quickshell.execDetached(["wl-copy", [n.summary, body].filter(s => s && s.length).join("\n")]);
    }

    function stamp(ms) {
        const d = new Date(ms);
        const today = new Date().toDateString() === d.toDateString();
        return today ? Qt.formatTime(d, "HH:mm") : Qt.formatDate(d, "dd.MM");
    }

    Flickable {
        id: logFlick
        anchors.fill: parent
        contentHeight: content.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        // inset 6 px so the key box has room before the clip (CalendarPanel widens the list to match)
        ColumnLayout {
            id: content
            x: 6
            width: parent.width - 12
            spacing: 0

            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                PanelHeading {
                    text: "Inbox"
                    tag: Notifs.dnd ? "SILENT" : "DND"
                    tagOn: Notifs.dnd
                    onTagClicked: Notifs.setDnd(!Notifs.dnd)
                }
                ActionText {
                    visible: Notifs.history.length > 0
                    text: "Clear"
                    onClicked: {
                        root.unfolded = -1;
                        Notifs.clearHistory();
                    }
                }
            }

            Repeater {
                model: Notifs.history

                delegate: Item {
                    id: line
                    required property var modelData
                    required property int index
                    readonly property bool unfolded: root.unfolded === index
                    readonly property bool keyOn: root.keyIndex === index
                    readonly property bool hot: hover.hovered || keyOn
                    onKeyOnChanged: if (keyOn) {
                        const y = line.y;
                        if (y < logFlick.contentY)
                            logFlick.contentY = y;
                        else if (y + line.height > logFlick.contentY + logFlick.height)
                            logFlick.contentY = Math.min(Math.max(0, logFlick.contentHeight - logFlick.height), y + line.height - logFlick.height);
                    }
                    readonly property var live: modelData.session === Notifs.session ? (Notifs.popups.find(p => p.id === modelData.id) ?? null) : null
                    readonly property string body: (modelData.body ?? "").replace(/<[^>]*>/g, "")
                    property bool copied: false

                    Layout.fillWidth: true
                    Layout.topMargin: index === 0 ? 6 : 0
                    implicitHeight: Theme.icons ? ccol.implicitHeight + 14 + 3 : col.implicitHeight + 8

                    Rectangle {
                        visible: Theme.icons
                        anchors.fill: parent
                        anchors.bottomMargin: 3
                        color: line.hot || line.unfolded ? Theme.lift : Qt.alpha(Theme.chip, 0.85)
                        border.width: 1
                        border.color: line.hot || line.unfolded ? Theme.fg : Qt.alpha(Theme.fg, 0.12)
                        Behavior on color {
                            ColorAnimation { duration: 120 }
                        }
                    }
                    ColumnLayout {
                        id: ccol
                        visible: Theme.icons
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        anchors.topMargin: 7
                        spacing: 3

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            Rectangle {
                                visible: line.live !== null || line.modelData.urgency === "critical"
                                implicitWidth: 5
                                implicitHeight: 5
                                color: line.modelData.urgency === "critical" ? Theme.bad : Theme.accent
                            }
                            BarText {
                                Layout.fillWidth: true
                                text: line.copied ? (Theme.ice ? "SLOTTED" : "COPIED") : line.modelData.appName || "SYSTEM"
                                color: Theme.muted
                                font.pixelSize: Theme.fontSize - 3
                                font.letterSpacing: 1
                                elide: Text.ElideRight
                            }
                            BarText {
                                text: root.stamp(line.modelData.time)
                                color: Theme.muted
                                font.pixelSize: Theme.fontSize - 3
                                font.letterSpacing: 1
                            }
                            ActionText {
                                visible: line.live !== null
                                text: Theme.glyph(0xf0156)
                                font.pixelSize: Theme.fontSize - 2
                                onClicked: Notifs.close(line.live, false)
                            }
                        }
                        BarText {
                            Layout.fillWidth: true
                            text: line.modelData.summary || line.body
                            textFormat: Text.PlainText
                            font.capitalization: Font.MixedCase
                            font.pixelSize: Theme.fontSize - 1
                            color: Theme.fg
                            elide: Text.ElideRight
                        }
                        BarText {
                            visible: line.unfolded && line.body.length > 0
                            Layout.fillWidth: true
                            text: line.body
                            textFormat: Text.PlainText
                            font.capitalization: Font.MixedCase
                            font.pixelSize: Theme.fontSize - 2
                            wrapMode: Text.Wrap
                            color: Theme.muted
                        }
                    }

                    Rectangle {
                        visible: !Theme.icons
                        anchors.bottom: parent.bottom
                        width: parent.width
                        height: 1
                        color: Theme.dim
                    }

                    HoverHandler {
                        id: hover
                    }
                    // Replika, bartmoss: the key line inverted, drawn inside the line so nothing hits the clip
                    readonly property bool accented: keyOn && !Theme.icons
                    Rectangle {
                        visible: line.accented
                        anchors.fill: parent
                        anchors.bottomMargin: 1
                        color: Theme.select
                        z: -1
                    }

                    ColumnLayout {
                        id: col
                        visible: !Theme.icons
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.topMargin: 4
                        anchors.leftMargin: 4
                        anchors.rightMargin: 4
                        spacing: 3

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            BarText {
                                Layout.preferredWidth: 40
                                text: root.stamp(line.modelData.time)
                                // critical in the bright red (the dark one vanishes as text), on-screen ones cyan
                                color: line.accented ? Theme.selectFg : line.modelData.urgency === "critical" ? Theme.accent : line.live ? Theme.cyan : Theme.border
                                font.family: Theme.font
                                font.pixelSize: Theme.fontSize - 2
                            }
                            BarText {
                                Layout.preferredWidth: 72
                                text: line.copied ? (Theme.ice ? "SLOTTED" : "COPIED") : line.modelData.appName || "SYSTEM"
                                color: line.accented ? Theme.selectFg : line.copied ? Theme.accent : Theme.muted
                                font.pixelSize: Theme.fontSize - 3
                                font.letterSpacing: 1
                                elide: Text.ElideRight
                            }
                            BarText {
                                Layout.fillWidth: true
                                text: line.modelData.summary || line.body
                                textFormat: Text.PlainText
                                font.capitalization: Font.MixedCase
                                font.family: Theme.font
                                font.pixelSize: Theme.fontSize - 1
                                color: line.accented ? Theme.selectFg : line.hot || line.unfolded ? Theme.fg : Qt.tint(Theme.fg, Qt.rgba(0, 0, 0, 0.25))
                                elide: Text.ElideRight
                            }
                            ActionText {
                                visible: line.live !== null
                                text: Theme.glyph(0xf0156)
                                ink: line.accented ? Theme.selectFg : "transparent"
                                font.pixelSize: Theme.fontSize - 1
                                onClicked: Notifs.close(line.live, false)
                            }
                        }

                        BarText {
                            visible: line.unfolded && line.body.length > 0
                            Layout.fillWidth: true
                            Layout.leftMargin: 48
                            Layout.bottomMargin: 2
                            text: line.body
                            textFormat: Text.PlainText
                            font.capitalization: Font.MixedCase
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSize - 2
                            wrapMode: Text.Wrap
                            color: line.accented ? Qt.alpha(Theme.selectFg, 0.7) : Theme.muted
                        }
                    }

                    TapHandler {
                        onTapped: {
                            root.unfolded = line.unfolded ? -1 : line.index;
                            const text = [line.modelData.summary, line.body].filter(s => s && s.length).join("\n");
                            Quickshell.execDetached(["wl-copy", text]);
                            line.copied = true;
                            copiedReset.restart();
                        }
                    }
                    Timer {
                        id: copiedReset
                        interval: 1400
                        onTriggered: line.copied = false
                    }
                }
            }

            // empty log: a blinking cursor (not in covert)
            Row {
                visible: Notifs.history.length === 0
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 14
                Layout.bottomMargin: 10
                spacing: 6
                BarText {
                    text: Theme.icons ? "NO MESSAGES" : "— NO MESSAGES —"
                    color: Theme.muted
                    font.pixelSize: Theme.fontSize - 2
                    font.letterSpacing: 1
                }
                Rectangle {
                    visible: !Theme.icons
                    anchors.verticalCenter: parent.verticalCenter
                    width: 8
                    height: 13
                    color: Theme.muted
                    SequentialAnimation on opacity {
                        running: Notifs.history.length === 0
                        loops: Animation.Infinite
                        NumberAnimation { to: 0; duration: 0 }
                        PauseAnimation { duration: 530 }
                        NumberAnimation { to: 1; duration: 0 }
                        PauseAnimation { duration: 530 }
                    }
                }
            }

        }
    }
}
