import QtQuick

// The organizer in bartmoss: one phosphor CRT filling the display, cyan by day and amber by night. Where Replika's
// screen leaves space empty, this one fills it: a lit HUD band, the board, a framed slab with the readout and menu,
// a lit band of keys. The glitch mark in the HUD flips back to Replika. `org` is Displays.qml.
Item {
    id: deck
    required property var org
    anchors.fill: parent
    readonly property var m: org.mons[org.sel] ?? null
    readonly property var r: m ? org.rect(m) : null
    // the phosphor follows the sun like the KOLIBRI's AUTO: cyan by day, amber by night (Sun.qml); `ink` is the dark
    // glass, also the text on the lit bands
    readonly property bool day: !Sun.night
    readonly property color glow: day ? "#7fdce6" : "#f2a41c"
    readonly property color glowDim: Qt.alpha(glow, 0.55)
    readonly property color ink: day ? "#06131a" : "#160d03"
    readonly property color inkDim: Qt.alpha(ink, 0.5)
    MouseArea {
        anchors.fill: parent
    }

    // the glass, filling the display: dark tinted phosphor, the content, scanlines and the tube's falloff over it
    component Lcd: Rectangle {
        default property alias content: lcdBody.data
        color: deck.ink
        clip: true
        Item {
            id: lcdBody
            anchors.fill: parent
            anchors.margins: 28
        }
        // the phosphor's faint glow from the middle of the tube
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: "transparent" }
                GradientStop { position: 0.5; color: Qt.alpha(deck.glow, 0.05) }
                GradientStop { position: 1; color: "transparent" }
            }
        }
        Canvas {
            anchors.fill: parent
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                ctx.fillStyle = "rgba(0,0,0,0.22)";
                for (let y = 0; y < height; y += 3)
                    ctx.fillRect(0, y, width, 1);
                const g = ctx.createRadialGradient(width / 2, height / 2, Math.min(width, height) * 0.4, width / 2, height / 2, Math.max(width, height) * 0.75);
                g.addColorStop(0, "rgba(0,0,0,0)");
                g.addColorStop(1, "rgba(0,0,0,0.55)");
                ctx.fillStyle = g;
                ctx.fillRect(0, 0, width, height);
            }
        }
    }
    Lcd {
        anchors.fill: parent

        // ------------------------------------------------ HUD band
        Rectangle {
            id: band
            width: parent.width
            height: 52
            color: deck.glow
            Row {
                x: 16
                anchors.verticalCenter: parent.verticalCenter
                spacing: 40
                Repeater {
                    model: [
                        ["DISPLAYS", String(org.mons.length).padStart(2, "0")],
                        ["ON", String(org.lit().length).padStart(2, "0")],
                        ["WORKSPACES", deck.m ? String(org.wsOf(deck.m).length).padStart(2, "0") : "--"],
                        ["MODE", org.confirm > 0 ? "KEEP?" : org.carrying ? "CARRY" : "LAYOUT"]
                    ]
                    Row {
                        required property var modelData
                        spacing: 10
                        Text {
                            text: modelData[0]
                            color: deck.inkDim
                            font.family: Theme.pixelFont
                            font.pixelSize: 26
                        }
                        Text {
                            text: modelData[1]
                            color: deck.ink
                            font.family: Theme.pixelFont
                            font.pixelSize: 26
                        }
                    }
                }
            }
            // the maker's mark, small
            Row {
                anchors.right: layerSlot.left
                anchors.rightMargin: 26
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10
                KasasagiMark {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 22
                    height: 25
                    color: deck.ink
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "KASASAGI"
                    color: deck.ink
                    font.family: Theme.pixelFont
                    font.pixelSize: 26
                    font.letterSpacing: 2
                }
            }
            // the magpie layer: click to flip back to Replika (Jack.qml); no label on purpose
            Item {
                id: layerSlot
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                width: layerMark.width
                height: layerMark.height
                PixelIcon {
                    id: layerMark
                    px: 2
                    art: Jack.marks[1]
                    color: deck.ink
                }
                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -6
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        Sound.play("latch");
                        Jack.on = !Jack.on;
                    }
                }
            }
        }

        // ------------------------------------------------ the board, on the glass
        DisplayBoard {
            org: deck.org
            y: band.height + 20
            width: Math.round(parent.width * 0.62)
            height: foot.y - y - 20
            phosphor: true
            ph: deck.glow
            phCut: deck.ink
        }

        // ------------------------------------------------ the ink slab: readout and menu
        Rectangle {
            id: slab
            x: Math.round(parent.width * 0.62) + 20
            y: band.height + 20
            width: parent.width - x
            height: foot.y - y - 20
            color: "transparent"
            border.width: 2
            border.color: deck.glow
            Item {
                anchors.fill: parent
                anchors.margins: 18
                Column {
                    id: readout
                    width: parent.width
                    spacing: 8
                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        text: deck.m ? "▶ " + deck.m.name : "▶ NO DISPLAY"
                        color: deck.glow
                        font.family: Theme.pixelFont
                        font.pixelSize: 28
                    }
                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        text: deck.m ? org.makeModel(deck.m) : ""
                        color: deck.glowDim
                        font.family: Theme.pixelFont
                        font.pixelSize: 18
                    }
                    Rectangle {
                        width: parent.width
                        height: 2
                        color: deck.glow
                    }
                    Grid {
                        columns: 2
                        columnSpacing: 16
                        rowSpacing: 2
                        Repeater {
                            model: !deck.m ? [] : deck.m.off ? ["STATE", "OFF", "WS", org.wsOf(deck.m).join(" ") || "NONE"] : [
                                "MODE", deck.m.mode.split("@")[0].replace("x", " × "),
                                "RATE", Math.round(Number(deck.m.mode.split("@")[1])) + " HZ",
                                "SCALE", "× " + deck.m.scale,
                                "TURN", deck.m.transform * 90 + "°",
                                "AT", deck.r.x + ", " + deck.r.y,
                                "WS", org.wsOf(deck.m).join(" ") || "NONE"
                            ]
                            Text {
                                required property var modelData
                                required property int index
                                text: modelData
                                color: index % 2 ? deck.glow : deck.glowDim
                                font.family: Theme.font
                                font.pixelSize: 19
                            }
                        }
                    }
                }
                Grid {
                    id: menuGrid
                    anchors.bottom: parent.bottom
                    width: parent.width
                    columns: 2
                    spacing: 8
                    Repeater {
                        model: org.confirm > 0 ? [["Keep", "", true], ["Revert", "", true]]
                            : org.carrying ? [["Move", "MOVE", true], ["Rotate", "ROTATE", true], ["Resolution", "RESOLUTION", true], ["Scale", "SCALE", true],
                                               ["Put down", "", true], ["Put back", "", true]]
                            : [["Lift", "LIFT", !(deck.m && deck.m.off)], ["Workspace", "WORKSPACE", !(deck.m && deck.m.off)],
                               [deck.m && deck.m.off ? "Turn on" : "Turn off", "POWER", true], ["Apply", "APPLY", true]]
                        Rectangle {
                            required property var modelData
                            readonly property bool on: modelData[1] !== "" && modelData[1] === org.lastAct
                            width: (menuGrid.width - 8) / 2
                            height: 34
                            color: on ? deck.glow : "transparent"
                            border.width: 2
                            border.color: deck.glow
                            opacity: modelData[2] ? 1 : 0.4
                            Text {
                                anchors.centerIn: parent
                                text: modelData[0]
                                color: parent.on ? deck.ink : deck.glow
                                font.family: Theme.font
                                font.pixelSize: 18
                            }
                        }
                    }
                }
            }
        }

        // ------------------------------------------------ the keys, on an ink band
        Rectangle {
            id: foot
            anchors.bottom: parent.bottom
            width: parent.width
            height: hints.height + 20
            color: deck.glow
            Flow {
                id: hints
                x: 16
                y: 10
                width: parent.width - 32
                spacing: 24
                Repeater {
                    model: [["H J K L", "PICK"], ["ENTER", "LIFT / DROP"], ["R", "ROTATE"], ["M N", "MODE"],
                        ["+ -", "SCALE"], ["1-0", "WORKSPACE"], ["D", "POWER"], ["A", "APPLY"], ["ESC", "CLOSE"]]
                    Row {
                        required property var modelData
                        spacing: 8
                        Text {
                            text: modelData[0]
                            color: deck.ink
                            font.family: Theme.font
                            font.pixelSize: 16
                        }
                        Text {
                            text: modelData[1]
                            color: deck.inkDim
                            font.family: Theme.font
                            font.pixelSize: 16
                        }
                    }
                }
            }
        }
    }
}
