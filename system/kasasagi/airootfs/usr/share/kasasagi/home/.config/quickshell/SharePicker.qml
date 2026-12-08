import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// Screen-share picker for xdg-desktop-portal-hyprland. Its custom_picker_binary is hypr/share-picker.sh, which
// calls `qs ipc call sharepicker open <fifo> <windows>` and waits on the fifo for the answer.
Scope {
    id: root

    property bool open: false
    property string fifo: ""
    property var windows: []

    function answer(text: string): void {
        reply.command = ["sh", "-c", 'printf "%s\\n" "$2" > "$1"', "sh", root.fifo, text];
        reply.running = true;
        root.open = false;
    }

    IpcHandler {
        target: "sharepicker"
        // `windows`: the portal's list as lswt-style JSON, or "none"
        function open(fifo: string, windows: string): void {
            root.fifo = fifo;
            root.windows = [];
            try {
                root.windows = JSON.parse(windows).toplevels;
            } catch (e) {}
            root.open = true;
        }
    }

    Process {
        id: reply
    }

    DropPanel {
        open: root.open
        screen: Theme.focusedScreen
        title: "Share screen"
        centered: true
        hoverOpen: false
        panelWidth: 380
        panelHeight: list.implicitHeight + 24
        onCloseRequested: root.answer("")

        ColumnLayout {
            id: list
            x: 12
            y: 12
            width: parent.width - 24
            spacing: 2

            BarText {
                text: "CHOOSE WHAT TO SHARE"
                color: Theme.muted
                font.pixelSize: Theme.fontSize - 2
                font.letterSpacing: 1.5
            }

            Repeater {
                model: Quickshell.screens

                Rectangle {
                    id: row
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: 32
                    color: hover.hovered ? Theme.fg : "transparent"

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 8

                        BarText {
                            text: "■"
                            color: hover.hovered ? Theme.bg : Theme.accent
                        }
                        BarText {
                            Layout.fillWidth: true
                            text: "Whole screen · " + row.modelData.name
                            color: hover.hovered ? Theme.bg : Theme.fg
                            elide: Text.ElideRight
                        }
                        BarText {
                            text: row.modelData.width + "×" + row.modelData.height
                            color: hover.hovered ? Theme.bg : Theme.muted
                            font.pixelSize: Theme.fontSize - 2
                        }
                    }

                    HoverHandler {
                        id: hover
                    }
                    TapHandler {
                        onTapped: root.answer("Monitor: " + row.modelData.name)
                    }
                }
            }

            BarText {
                Layout.topMargin: 6
                text: "SINGLE WINDOW"
                color: Theme.muted
                font.pixelSize: Theme.fontSize - 2
                font.letterSpacing: 1.5
                visible: root.windows.length > 0
            }

            Repeater {
                model: root.windows

                Rectangle {
                    id: wrow
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: 32
                    color: whover.hovered ? Theme.fg : "transparent"

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 8

                        BarText {
                            text: "□"
                            color: whover.hovered ? Theme.bg : Theme.accent
                        }
                        BarText {
                            Layout.fillWidth: true
                            text: wrow.modelData.title || wrow.modelData["app-id"]
                            color: whover.hovered ? Theme.bg : Theme.fg
                            elide: Text.ElideRight
                        }
                        BarText {
                            text: wrow.modelData["app-id"] || ""
                            color: whover.hovered ? Theme.bg : Theme.muted
                            font.pixelSize: Theme.fontSize - 2
                        }
                    }

                    HoverHandler {
                        id: whover
                    }
                    TapHandler {
                        onTapped: root.answer("Window: " + wrow.modelData.identifier)
                    }
                }
            }
        }
    }
}
