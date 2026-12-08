import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell

// Bar clock and date. Click: CalendarPanel (notifications are under the calendar).
Item {
    id: root
    implicitWidth: row.implicitWidth
    implicitHeight: row.implicitHeight

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    RowLayout {
        id: row
        anchors.fill: parent
        spacing: 10

        Row {
            spacing: 0
            BarText {
                text: Qt.formatDateTime(clock.date, "HH")
                color: Theme.clock
                font.family: Theme.font
                font.weight: Font.Medium
                font.features: { "tnum": 1 }
                renderType: Text.NativeRendering
            }
            BarText {
                id: colon
                text: ":"
                color: Theme.clock
                font.family: Theme.font
                font.weight: Font.Medium
                renderType: Text.NativeRendering
                // the colon blinks, except in covert
                Timer {
                    running: !Theme.icons
                    interval: 1000
                    repeat: true
                    onTriggered: colon.opacity = colon.opacity > 0.5 ? 0.15 : 1
                    onRunningChanged: if (!running) colon.opacity = 1
                }
            }
            BarText {
                text: Qt.formatDateTime(clock.date, "mm")
                color: Theme.clock
                font.family: Theme.font
                font.weight: Font.Medium
                font.features: { "tnum": 1 }
                renderType: Text.NativeRendering
            }
        }

        Shape {
            visible: !Theme.ice && !Theme.icons
            Layout.preferredWidth: 10
            Layout.preferredHeight: 9
            Layout.alignment: Qt.AlignVCenter
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                fillColor: Theme.accentFg
                strokeColor: "transparent"
                startX: 2.5
                startY: 0
                PathLine { x: 7.5; y: 0 }
                PathLine { x: 10; y: 4.5 }
                PathLine { x: 7.5; y: 9 }
                PathLine { x: 2.5; y: 9 }
                PathLine { x: 0; y: 4.5 }
                PathLine { x: 2.5; y: 0 }
            }
        }

        Shape {
            visible: Theme.ice
            Layout.preferredWidth: 9
            Layout.preferredHeight: 11
            Layout.alignment: Qt.AlignVCenter
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                fillColor: Theme.accentFg
                strokeColor: "transparent"
                startX: 3
                startY: 0
                PathLine { x: 9; y: 0 }
                PathLine { x: 6; y: 11 }
                PathLine { x: 0; y: 11 }
                PathLine { x: 3; y: 0 }
            }
        }

        BarText {
            text: Theme.ice ? Qt.locale("en_US").toString(clock.date, "ddd yyyy-MM-dd").toUpperCase()
                : Theme.english ? Qt.locale("en_US").toString(clock.date, "dddd, MMM d") : Qt.locale("de_DE").toString(clock.date, "dddd, d. MMM")
            color: Theme.clockDate
            font.family: Theme.font
            font.weight: Font.Medium
            renderType: Text.NativeRendering
        }
    }

    HitArea {
        id: tipArea
        padX: 0
        padY: 0
        onClicked: calendar.open = !calendar.open
    }

    CalendarPanel {
        id: calendar
        screen: root.QsWindow.window?.screen ?? null
    }

    // `qs ipc call calendar toggle` / `notifications toggle` (Panels.qml): open on the focused screen
    Connections {
        target: Panels
        function onCalendar(action) {
            const here = root.QsWindow.window?.screen?.name === Theme.focusedScreen?.name;
            calendar.open = here && !calendar.open;
        }
    }

    // covert: hover tooltip
    HoverTip {
        suppress: calendar.open
        target: tipArea
        text: "Calendar" + (Notifs.unseen > 0 ? " · " + Notifs.unseen + " NEW" : "")
        hints: [["CLICK", "Calendar and inbox"]]
    }
}
