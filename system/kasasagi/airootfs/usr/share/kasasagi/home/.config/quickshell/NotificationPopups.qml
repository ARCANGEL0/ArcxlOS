import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Notifications
import Quickshell.Wayland
import Quickshell.Widgets

// On-screen notifications. Chatter: one typed line under the bar, queued, held for its timeout (hover pauses,
// click runs the default action). Warnings (critical, or the shell's own alerts): a red card with actions;
// critical ones stay. Covert uses CovertToasts instead.
Scope {
    CovertToasts {}

    id: root

    function isWarning(n) {
        return n?.urgency === NotificationUrgency.Critical || n?.appName === "WHISTLER";
    }
    readonly property var warnings: Notifs.popups.filter(n => isWarning(n))
    // oldest first
    readonly property var chatter: Notifs.popups.filter(n => !isWarning(n)).slice().reverse()

    // ---------------------------------------------------------------- the wire feed
    PanelWindow {
        id: feedWin
        screen: Theme.focusedScreen
        visible: feed.n !== null && !Theme.icons
        anchors.top: true
        margins.top: Theme.barHeight + 8
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "qs-notifications"
        implicitWidth: Math.min(feedRow.implicitWidth + 24, (screen?.width ?? 1600) * 0.7)
        implicitHeight: 26
        color: "transparent"

        Item {
            id: feed
            anchors.fill: parent
            readonly property var n: root.chatter[0] ?? null
            readonly property int waiting: Math.max(0, root.chatter.length - 1)
            readonly property string app: (n?.appName || "SYSTEM").toUpperCase()
            readonly property string body: (n?.body ?? "").replace(/<[^>]*>/g, "").replace(/\s+/g, " ").trim()
            readonly property string line: (n?.summary ?? "") + (body ? "  —  " + body : "")
            readonly property int timeout: (n?.expireTimeout ?? 0) > 0 ? n.expireTimeout : 5000
            readonly property var defaultAction: (n?.actions ?? []).find(a => a.identifier === "default") ?? null
            readonly property string glyphs: Theme.noise

            // typed in ~250 ms whatever the length; the newest character is noise while it lands
            property int typed: 0
            property string shown: ""
            property real remaining: 1
            onNChanged: {
                typed = 0;
                remaining = 1;
                if (n) {
                    Sound.play("tick");
                    typer.restart();
                    hold.restart();
                }
            }
            Timer {
                id: typer
                interval: 16
                repeat: true
                onTriggered: {
                    feed.typed = Math.min(feed.line.length, feed.typed + Math.max(1, Math.ceil(feed.line.length / 15)));
                    if (feed.typed >= feed.line.length)
                        stop();
                }
            }
            // bartmoss: the whole line from the start, the unread part as hex
            readonly property string text: {
                const t = line.slice(0, typed);
                if (Theme.ice && typed < line.length) {
                    let rest = "";
                    for (let i = typed; i < line.length; i++)
                        rest += line[i] === " " ? " " : glyphs[Math.floor(Math.random() * glyphs.length)];
                    return t + rest;
                }
                return typed < line.length && t.length ? t.slice(0, -1) + glyphs[Math.floor(Math.random() * glyphs.length)] : t;
            }
            // hover pauses the hold
            NumberAnimation {
                id: hold
                target: feed
                property: "remaining"
                from: 1
                to: 0
                duration: feed.timeout
                paused: running && feedHover.hovered
                // covert keeps its own time in CovertToasts (closing here cut it short)
                onFinished: if (feed.n && !Theme.icons) Notifs.close(feed.n, true)
            }
            HoverHandler {
                id: feedHover
            }

            Rectangle {
                anchors.fill: parent
                color: "#101010"
                border.width: 1
                border.color: feedHover.hovered ? Theme.fg : Theme.border
            }
            RowLayout {
                id: feedRow
                anchors.verticalCenter: parent.verticalCenter
                x: 10
                width: parent.width - 20
                spacing: 8
                BarText {
                    text: Theme.say("◉ MELDUNG", "◉ MESSAGE", "◉ INTERCEPT")
                    color: Theme.cyan
                    font.pixelSize: Theme.fontSize - 2
                    font.letterSpacing: 1
                }
                BarText {
                    text: (Theme.ice ? "SRC " : "") + feed.app + "  ›"
                    color: Theme.muted
                    font.pixelSize: Theme.fontSize - 2
                    font.letterSpacing: 1
                }
                BarText {
                    Layout.fillWidth: true
                    Layout.maximumWidth: 720
                    text: feed.text
                    textFormat: Text.PlainText
                    font.family: Theme.font
                    font.capitalization: Font.MixedCase
                    font.pixelSize: Theme.fontSize
                    color: Theme.fg
                    elide: Text.ElideRight
                }
                BarText {
                    visible: feed.waiting > 0
                    text: "+" + feed.waiting
                    color: Theme.cyan
                    font.pixelSize: Theme.fontSize - 2
                }
                Row {
                    spacing: 2
                    Repeater {
                        model: 6
                        Rectangle {
                            required property int index
                            width: 4
                            height: 8
                            color: index < Math.ceil(feed.remaining * 6) ? Theme.cyan : Theme.dim
                        }
                    }
                }
            }
            TapHandler {
                acceptedButtons: Qt.LeftButton
                onTapped: {
                    const n = feed.n;
                    if (!n)
                        return;
                    if (feed.defaultAction)
                        feed.defaultAction.invoke();
                    else
                        Panels.calendar("toggle");
                    Notifs.close(n, false);
                }
            }
            // right click: dismiss
            TapHandler {
                acceptedButtons: Qt.RightButton
                onTapped: if (feed.n) Notifs.close(feed.n, false)
            }
        }
    }

    // ---------------------------------------------------------------- warnings
    PanelWindow {
        screen: Theme.focusedScreen
        visible: root.warnings.length > 0 && !Theme.icons
        anchors.top: true
        margins.top: Theme.barHeight + 8 + (feedWin.visible ? feedWin.implicitHeight + 8 : 0)
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "qs-notifications"
        implicitWidth: 440
        implicitHeight: Math.max(1, cards.implicitHeight)
        color: "transparent"

        ListView {
            id: cards
            anchors.fill: parent
            implicitHeight: contentHeight
            spacing: 8
            interactive: false
            model: ScriptModel {
                values: root.warnings.slice(0, 3)
            }
            add: Transition {
                ParallelAnimation {
                    NumberAnimation { property: "y"; from: -40; duration: 240; easing.type: Easing.OutCubic }
                    NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 180 }
                }
            }
            remove: Transition {
                NumberAnimation { property: "opacity"; to: 0; duration: 160 }
            }
            displaced: Transition {
                ParallelAnimation {
                    NumberAnimation { property: "y"; duration: 200; easing.type: Easing.OutCubic }
                    NumberAnimation { property: "opacity"; to: 1; duration: 180 }
                }
            }

            delegate: Item {
                id: card
                required property var modelData
                readonly property var n: modelData
                readonly property bool critical: n?.urgency === NotificationUrgency.Critical
                // critical stays; the shell's own alerts run 8 s unless the app says otherwise
                readonly property int timeout: critical || n?.expireTimeout === 0 ? 0 : (n?.expireTimeout ?? 0) > 0 ? n.expireTimeout : 8000
                readonly property var actions: (n?.actions ?? []).filter(a => a.identifier !== "default")
                readonly property var defaultAction: (n?.actions ?? []).find(a => a.identifier === "default") ?? null
                readonly property string body: (n?.body ?? "").replace(/<[^>]*>/g, "")
                readonly property string stamp: Qt.formatTime(new Date(), "hh:mm")
                readonly property string icon: {
                    const i = n?.appIcon ?? "";
                    return i.startsWith("/") || i.startsWith("file:") ? i : i ? Quickshell.iconPath(i, true) : "";
                }

                width: ListView.view.width
                implicitHeight: box.implicitHeight
                height: implicitHeight

                property real remaining: 1
                NumberAnimation on remaining {
                    from: 1
                    to: 0
                    duration: Math.max(1, card.timeout)
                    running: card.timeout > 0
                    paused: running && cardHover.hovered
                    onFinished: if (!Theme.icons) Notifs.close(card.n, true)
                }
                HoverHandler {
                    id: cardHover
                }

                Rectangle {
                    id: box
                    width: parent.width
                    implicitHeight: band.height + bodyRow.implicitHeight + 24
                    color: "#121212"
                    border.width: 2
                    border.color: Theme.danger

                    Rectangle {
                        id: band
                        x: 2
                        y: 2
                        width: parent.width - 4
                        height: 24
                        color: Theme.danger
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 10
                            BarText {
                                text: Theme.say("▲ ACHTUNG ▲", "▲ WARNING ▲", "▲ PRIORITY TRAFFIC ▲")
                                color: Theme.fg
                                font.bold: true
                                font.letterSpacing: 2
                                font.pixelSize: Theme.fontSize - 1
                            }
                            BarText {
                                Layout.fillWidth: true
                                text: (card.n?.appName || "SYSTEM").toUpperCase()
                                color: Theme.fg
                                opacity: 0.8
                                font.pixelSize: Theme.fontSize - 2
                                font.letterSpacing: 1
                                elide: Text.ElideRight
                            }
                            BarText {
                                text: card.stamp
                                color: Theme.fg
                                opacity: 0.8
                                font.pixelSize: Theme.fontSize - 2
                            }
                            BarText {
                                text: "✕"
                                color: Theme.fg
                                font.pixelSize: Theme.fontSize
                                MouseArea {
                                    anchors.fill: parent
                                    anchors.margins: -6
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Notifs.close(card.n, false)
                                }
                            }
                        }
                    }

                    RowLayout {
                        id: bodyRow
                        x: 14
                        y: band.y + band.height + 12
                        width: parent.width - 28
                        spacing: 14

                        Image {
                            Layout.preferredWidth: 40
                            Layout.preferredHeight: 40
                            Layout.alignment: Qt.AlignTop
                            visible: status === Image.Ready
                            source: (card.n?.image ?? "") || card.icon
                            sourceSize: Qt.size(20, 20)
                            smooth: false
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            BarText {
                                Layout.fillWidth: true
                                visible: text.length > 0
                                text: card.n?.summary ?? ""
                                textFormat: Text.PlainText
                                font.family: Theme.pixelFont
                                font.pixelSize: Theme.fontSize + 10
                                font.letterSpacing: 1
                                color: Theme.fg
                                wrapMode: Text.Wrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                            }
                            BarText {
                                Layout.fillWidth: true
                                visible: card.body.length > 0
                                text: card.body
                                textFormat: Text.PlainText
                                font.family: Theme.font
                                font.capitalization: Font.MixedCase
                                font.pixelSize: Theme.fontSize - 1
                                wrapMode: Text.Wrap
                                maximumLineCount: 5
                                elide: Text.ElideRight
                                color: Theme.muted
                                TapHandler {
                                    enabled: card.defaultAction !== null
                                    onTapped: {
                                        card.defaultAction.invoke();
                                        Notifs.close(card.n, false);
                                    }
                                }
                            }
                            Flow {
                                Layout.fillWidth: true
                                visible: card.actions.length > 0
                                spacing: 14
                                Repeater {
                                    model: card.actions
                                    ActionText {
                                        required property var modelData
                                        text: modelData.text
                                        onClicked: {
                                            modelData.invoke();
                                            Notifs.close(card.n, false);
                                        }
                                    }
                                }
                            }
                            // no countdown on critical
                            Row {
                                visible: card.timeout > 0
                                Layout.topMargin: 2
                                spacing: 2
                                Repeater {
                                    model: 20
                                    Rectangle {
                                        required property int index
                                        width: 8
                                        height: 3
                                        color: index < Math.ceil(card.remaining * 20) ? Theme.danger : Theme.dim
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
