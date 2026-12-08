import QtQuick
import Quickshell
import Quickshell.Services.Notifications
import Quickshell.Wayland

// Covert's notifications: a chip per message under the bar (app in gold, red for warnings), a time bar at its
// end, actions as key chips. Hover holds, click runs the default action, right click dismisses. Same store as
// the others (Notifs.qml).
PanelWindow {
    id: win
    screen: Theme.focusedScreen
    visible: Theme.icons && Notifs.popups.length > 0
    anchors.top: true
    margins.top: Theme.barHeight + 18
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "qs-notifications"
    color: "transparent"
    implicitWidth: 720
    implicitHeight: Math.max(1, stack.implicitHeight)

    // near-solid so it reads over any window
    readonly property color chip: Qt.alpha(Theme.chip, 0.95)
    function isWarning(n) {
        return n?.urgency === NotificationUrgency.Critical || n?.appName === "WHISTLER";
    }

    Column {
        id: stack
        width: win.width
        spacing: 6

        Repeater {
            // ScriptModel keeps each toast's state when another arrives
            model: ScriptModel {
                values: Notifs.popups.slice(0, 4)
            }

            Item {
                id: toast
                required property var modelData
                readonly property var n: modelData
                readonly property bool warning: win.isWarning(n)
                readonly property bool critical: n?.urgency === NotificationUrgency.Critical
                readonly property int timeout: critical || n?.expireTimeout === 0 ? 0
                    : (n?.expireTimeout ?? 0) > 0 ? n.expireTimeout : warning ? 10000 : 7000
                readonly property var defaultAction: (n?.actions ?? []).find(a => a.identifier === "default") ?? null
                readonly property var actions: (n?.actions ?? []).filter(a => a.identifier !== "default").slice(0, 3)
                readonly property string body: (n?.body ?? "").replace(/<[^>]*>/g, "").replace(/\s+/g, " ").trim()
                readonly property color mark: critical ? Theme.bad : warning ? Theme.caution : Theme.accent
                readonly property string time: Qt.formatTime(new Date(), "HH:mm")
                readonly property string title: n?.summary || n?.appName || "Notification"
                readonly property var hints: (defaultAction ? [{ key: "↵", label: "Open", act: defaultAction }] : [])
                    .concat(actions.map((a, i) => ({ key: String(i + 1), label: a.text, act: a })))

                width: stack.width
                implicitHeight: col.implicitHeight

                // the timeout bar fills, holds, then the toast leaves and only then is the notification closed
                property real remaining: 1
                property bool leaving: false
                NumberAnimation on remaining {
                    running: toast.timeout > 0
                    paused: hover.hovered
                    from: 1
                    to: 0
                    duration: Math.max(1, toast.timeout)
                    onFinished: exit.start()
                }
                SequentialAnimation {
                    id: exit
                    PauseAnimation { duration: 450 }
                    ScriptAction {
                        script: toast.leaving = true
                    }
                    // Plate.leaving runs 70 + 240 ms
                    PauseAnimation { duration: 340 }
                    ScriptAction {
                        script: Notifs.close(toast.n, true)
                    }
                }

                HoverHandler {
                    id: hover
                    cursorShape: Qt.PointingHandCursor
                }
                TapHandler {
                    acceptedButtons: Qt.LeftButton
                    onTapped: {
                        if (toast.defaultAction)
                            toast.defaultAction.invoke();
                        else
                            Panels.calendar("toggle");
                        Notifs.close(toast.n, false);
                    }
                }
                TapHandler {
                    acceptedButtons: Qt.RightButton
                    onTapped: Notifs.close(toast.n, false)
                }

                Row {
                    id: col
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 4

                    Plate {
                        lead: (toast.n?.appName || "System").toUpperCase()
                        leadColor: toast.mark
                        text: toast.title + (toast.body !== "" && toast.body !== toast.title ? "  ·  " + toast.body : "")
                        size: 14
                        maxWidth: win.width - 40 - (toast.hints.length ? hintsRow.implicitWidth + 4 : 0)
                        progress: toast.timeout > 0 ? 1 - toast.remaining : 1
                        leaving: toast.leaving
                    }
                    Row {
                        id: hintsRow
                        visible: toast.hints.length > 0
                        spacing: 4
                        Repeater {
                            model: toast.hints
                            Plate {
                                required property var modelData
                                required property int index
                                lead: "[" + modelData.key + "]"
                                text: modelData.label
                                size: 13
                                delay: 80 + index * 60
                                leaving: toast.leaving
                                clickable: true
                                onClicked: {
                                    modelData.act.invoke();
                                    Notifs.close(toast.n, false);
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    component Plate: Rectangle {
        id: plate
        property string text: ""
        property string lead: ""
        property color leadColor: Theme.accent
        property color ink: Theme.fg
        property int size: 14
        property int lines: 1
        property int delay: 0
        property bool clickable: false
        property bool leaving: false
        onLeavingChanged: if (leaving) {
            arrive.stop();
            depart.start();
        }
        // -1: no bar
        property real progress: -1
        readonly property int meterW: progress >= 0 ? 44 + 12 : 0
        signal clicked
        property real maxWidth: win.width - 40
        readonly property real textMax: maxWidth - 20 - meterW - (lead ? leadText.implicitWidth + 6 : 0)

        width: Math.min(maxWidth, (lead ? leadText.implicitWidth + 6 : 0) + textWidth.advanceWidth + 21 + meterW)
        height: Math.max(mainText.height, leadText.height) + 12
        color: plateTap.pressed ? Qt.alpha(Theme.fg, 0.16) : plateHover.hovered ? Theme.lift : win.chip
        opacity: 0

        Row {
            id: content
            x: 10
            y: 6
            spacing: 6
            opacity: 0
            Text {
                id: leadText
                visible: plate.lead !== ""
                text: plate.lead
                color: plate.leadColor
                font.family: Theme.font
                font.pixelSize: plate.size
            }
            Text {
                id: mainText
                width: Math.min(textWidth.advanceWidth + 1, plate.textMax)
                text: plate.text
                textFormat: Text.PlainText
                wrapMode: plate.lines > 1 ? Text.Wrap : Text.NoWrap
                maximumLineCount: plate.lines
                elide: Text.ElideRight
                // natural width from the metrics: implicitWidth follows the width once elided
                TextMetrics {
                    id: textWidth
                    text: plate.text
                    font: mainText.font
                }
                color: plate.ink
                font.family: Theme.font
                font.pixelSize: plate.size
                lineHeight: 1.15
            }
        }
        Rectangle {
            visible: plate.progress >= 0
            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            width: 44
            height: 4
            color: Qt.alpha(Theme.fg, 0.22)
            opacity: content.opacity
            Rectangle {
                width: parent.width * Math.max(0, plate.progress)
                height: parent.height
                color: plate.leadColor
            }
        }
        Rectangle {
            id: flash
            anchors.fill: parent
            color: Theme.fg
            opacity: 0
        }
        SequentialAnimation {
            id: arrive
            running: true
            PauseAnimation { duration: plate.delay }
            ScriptAction {
                script: {
                    flash.opacity = 1;
                    plate.opacity = 1;
                }
            }
            PauseAnimation { duration: 70 }
            ParallelAnimation {
                NumberAnimation { target: flash; property: "opacity"; to: 0; duration: 260; easing.type: Easing.OutQuad }
                NumberAnimation { target: content; property: "opacity"; to: 1; duration: 260; easing.type: Easing.OutQuad }
            }
        }
        SequentialAnimation {
            id: depart
            ParallelAnimation {
                NumberAnimation { target: flash; property: "opacity"; to: 1; duration: 70; easing.type: Easing.InQuad }
                NumberAnimation { target: content; property: "opacity"; to: 0; duration: 70 }
            }
            NumberAnimation { target: plate; property: "opacity"; to: 0; duration: 240; easing.type: Easing.InQuad }
        }
        HoverHandler {
            id: plateHover
            enabled: plate.clickable
        }
        TapHandler {
            id: plateTap
            enabled: plate.clickable
            onTapped: plate.clicked()
        }
    }
}
