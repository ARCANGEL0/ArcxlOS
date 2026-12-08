import QtQuick
import QtQuick.Layouts

// Login screen styled after the Quickshell lock screen. Plain QtQuick only, no SddmComponents.
Rectangle {
    id: root
    width: 1280
    height: 720
    color: "#000000"

    readonly property color bg: "#000000"
    readonly property color surface: "#0b0b0b"
    readonly property color border: "#4a4a4a"
    readonly property color muted: "#7e7f7c"
    readonly property color fg: "#ffffff"
    readonly property color accent: "#D41900"
    readonly property color danger: "#8E020F"
    readonly property string mono: "IBM Plex Mono, monospace"

    property int userIndex: userModel.lastIndex >= 0 ? userModel.lastIndex : 0
    property int sessionIndex: sessionModel.lastIndex >= 0 ? sessionModel.lastIndex : 0
    property bool failed: false
    property bool busy: false
    property int attempts: 0
    property string message: ""
    property bool powerOpen: false
    property bool sessionOpen: false
    property date now: new Date()

    // SDDM's models expose roles by number; these are the UserRole offsets from its C++ headers
    function userName() {
        return userModel.count ? userModel.data(userModel.index(userIndex, 0), Qt.UserRole + 1) : "";
    }
    function userLabel() {
        if (!userModel.count)
            return "";
        const real = userModel.data(userModel.index(userIndex, 0), Qt.UserRole + 2);
        return real ? real : userName();
    }
    function sessionLabel() {
        return sessionModel.count ? sessionModel.data(sessionModel.index(sessionIndex, 0), Qt.UserRole + 4) : "";
    }

    FontLoader {
        id: wideFont
        source: Qt.resolvedUrl("RubikMonoOne.ttf")
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: root.now = new Date()
    }

    Connections {
        target: sddm
        function onLoginFailed() {
            root.busy = false;
            root.failed = true;
            root.attempts++;
            root.message = root.attempts >= 3 ? "ANOMALIE ERKANNT"
                : root.attempts === 2 ? "KEIN ABGLEICH — NEUER VERSUCH"
                : "KENNUNG ABGELEHNT";
            field.noiseLen = Math.max(8, field.noiseLen);
            input.text = "";
            if (root.attempts >= 2)
                shakeAnim.restart();
            flashAnim.restart();
            input.forceActiveFocus();
        }
        function onLoginSucceeded() {
            root.busy = true;
            root.message = "KENNUNG BESTÄTIGT";
        }
    }

    function submit() {
        if (busy || !userModel.count)
            return;
        busy = true;
        sddm.login(userName(), input.text, sessionIndex);
    }

    // CRT static: a small noise tile redrawn ~10 times a second and stretched over the screen
    Canvas {
        id: noise
        anchors.fill: parent
        opacity: 0.06
        smooth: false
        canvasSize: Qt.size(192, 108)
        renderStrategy: Canvas.Cooperative
        onPaint: {
            const ctx = getContext("2d");
            const img = ctx.createImageData(192, 108);
            for (let i = 0; i < img.data.length; i += 4) {
                const v = Math.random() * 255;
                img.data[i] = v;
                img.data[i + 1] = v;
                img.data[i + 2] = v;
                img.data[i + 3] = 255;
            }
            ctx.putImageData(img, 0, 0);
        }
        Timer {
            interval: 100
            running: true
            repeat: true
            onTriggered: noise.requestPaint()
        }
    }

    // a faint band that rolls down the screen every few seconds
    Rectangle {
        id: roll
        width: root.width
        height: root.height * 0.12
        opacity: 0.025
        gradient: Gradient {
            GradientStop { position: 0.0; color: "transparent" }
            GradientStop { position: 0.5; color: root.fg }
            GradientStop { position: 1.0; color: "transparent" }
        }
        SequentialAnimation on y {
            loops: Animation.Infinite
            NumberAnimation { from: -root.height * 0.12; to: root.height; duration: 5000 }
            PauseAnimation { duration: 3000 }
        }
    }

    // scanlines
    Column {
        anchors.fill: parent
        spacing: 3
        Repeater {
            model: Math.ceil(root.height / 4)
            Rectangle {
                width: root.width
                height: 1
                color: root.fg
                opacity: 0.035
            }
        }
    }

    // menu button in the style of the game's title menu: kanji in brackets over a line and a wide-spaced bar.
    // Orange by default, white while hovered (or `active`).
    component MenuButton: Item {
        id: mb
        property string kanji
        property string label
        property bool active: false
        property int spacing: 8
        signal clicked

        implicitWidth: 190
        width: implicitWidth
        height: 70
        readonly property bool lit: area.containsMouse || active

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "《" + mb.kanji + "》"
            color: root.accent
            font.family: "Noto Sans CJK SC"
            font.bold: true
            font.pixelSize: 22
        }
        Rectangle {
            y: 30
            width: parent.width
            height: 2
            color: root.accent
        }
        Rectangle {
            y: 36
            width: parent.width
            height: 30
            color: mb.lit ? root.fg : root.accent
            clip: true

            Text {
                anchors.centerIn: parent
                // the trailing letter-spacing would push the word off-centre
                anchors.horizontalCenterOffset: mb.spacing / 2
                width: Math.min(implicitWidth, parent.width - 12)
                text: mb.label
                color: root.bg
                elide: Text.ElideRight
                font.family: root.mono
                font.bold: true
                font.capitalization: Font.AllUppercase
                font.pixelSize: 15
                font.letterSpacing: mb.spacing
            }
        }
        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            onClicked: mb.clicked()
        }
    }

    Item {
        id: win
        anchors.centerIn: parent
        width: 520
        height: body.implicitHeight + 80
        transform: Translate { id: shake }
        SequentialAnimation {
            id: shakeAnim
            NumberAnimation { target: shake; property: "x"; to: -14; duration: 40 }
            NumberAnimation { target: shake; property: "x"; to: 12; duration: 60 }
            NumberAnimation { target: shake; property: "x"; to: -8; duration: 50 }
            NumberAnimation { target: shake; property: "x"; to: 5; duration: 50 }
            NumberAnimation { target: shake; property: "x"; to: 0; duration: 40 }
        }

        ColumnLayout {
            id: body
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.topMargin: 40
            anchors.leftMargin: 24
            anchors.rightMargin: 24
            spacing: 6

            Text {
                Layout.alignment: Qt.AlignHCenter
                text: Qt.formatDateTime(root.now, "HH:mm")
                color: root.accent
                font.family: wideFont.name
                font.capitalization: Font.AllUppercase
                font.pixelSize: 80
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                text: Qt.locale("de_DE").toString(root.now, "dddd, d MMMM")
                color: root.muted
                font.family: root.mono
                font.capitalization: Font.AllUppercase
                font.pixelSize: 16
                font.letterSpacing: 2
            }

            // user: click to cycle
            Text {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 18
                text: root.userLabel() + (userModel.count > 1 ? "  ▾" : "")
                color: root.fg
                font.family: root.mono
                font.capitalization: Font.AllUppercase
                font.pixelSize: 16

                MouseArea {
                    anchors.fill: parent
                    enabled: userModel.count > 1
                    onClicked: {
                        root.userIndex = (root.userIndex + 1) % userModel.count;
                        input.forceActiveFocus();
                    }
                }
            }

            // password field: no border, just a flat dark strip with blocks instead of dots
            Rectangle {
                id: field
                Layout.fillWidth: true
                Layout.topMargin: 6
                implicitHeight: 46
                color: root.surface

                // a failed attempt flashes the strip red in three hard steps, then it is empty again
                property bool flash: false
                property int noiseLen: 8
                Rectangle {
                    anchors.fill: parent
                    color: root.danger
                    visible: parent.flash
                }
                SequentialAnimation {
                    id: flashAnim
                    PropertyAction { target: field; property: "flash"; value: true }
                    PauseAnimation { duration: 110 }
                    PropertyAction { target: field; property: "flash"; value: false }
                    PauseAnimation { duration: 90 }
                    PropertyAction { target: field; property: "flash"; value: true }
                    PauseAnimation { duration: 110 }
                    PropertyAction { target: field; property: "flash"; value: false }
                    PauseAnimation { duration: 90 }
                    PropertyAction { target: field; property: "flash"; value: true }
                    PauseAnimation { duration: 260 }
                    PropertyAction { target: field; property: "flash"; value: false }
                }

                TextInput {
                    id: input
                    anchors.fill: parent
                    opacity: 0
                    focus: true
                    echoMode: TextInput.Password
                    enabled: !root.busy
                    onTextChanged: if (text.length) {
                        root.failed = false;
                        field.noiseLen = Math.min(text.length, 24);
                    }
                    onAccepted: root.submit()
                    Keys.onEscapePressed: text = ""
                }

                Text {
                    anchors.centerIn: parent
                    visible: input.text.length === 0 && !field.flash
                    text: root.busy ? "…" : "IDENTIFIKATION ERFORDERLICH"
                    color: root.muted
                    font.family: root.mono
                    font.capitalization: Font.AllUppercase
                    font.pixelSize: 13
                    font.letterSpacing: 2
                }

                // a failed attempt: the blocks scramble into noise while the strip flashes
                Text {
                    id: scramble
                    anchors.centerIn: parent
                    visible: field.flash
                    color: root.fg
                    font.family: root.mono
                    font.pixelSize: 16
                    font.letterSpacing: 2
                    Timer {
                        running: field.flash
                        repeat: true
                        interval: 45
                        triggeredOnStart: true
                        onTriggered: {
                            const g = "▒░▓█";
                            let t = "";
                            for (let i = 0; i < field.noiseLen; i++)
                                t += g[Math.floor(Math.random() * g.length)];
                            scramble.text = t;
                        }
                    }
                }

                Row {
                    anchors.centerIn: parent
                    spacing: 5
                    visible: input.text.length > 0 && !field.flash
                    Repeater {
                        model: Math.min(input.text.length, 24)
                        Rectangle {
                            width: 10
                            height: 16
                            color: root.failed ? root.accent : root.fg
                        }
                    }
                    Rectangle {
                        width: 10
                        height: 16
                        color: root.accent
                        opacity: root.now.getSeconds() % 2 === 0 ? 1 : 0
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: input.forceActiveFocus()
                }
            }

            // white once something is typed, orange otherwise
            MenuButton {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 22
                implicitWidth: 220
                kanji: "登录"
                label: root.busy ? "…" : "LOGIN"
                spacing: 14
                active: input.text.length > 0
                onClicked: root.submit()
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                id: msgLine
                property string full: root.busy && !root.failed ? "ABGLEICH LÄUFT…" : root.message
                text: full.length ? full : " "
                color: root.busy ? root.muted : root.accent
                font.family: root.mono
                font.pixelSize: 13
                font.letterSpacing: 2
            }
        }
    }

    // click anywhere else to close either menu
    MouseArea {
        anchors.fill: parent
        visible: root.powerOpen || root.sessionOpen
        onClicked: {
            root.powerOpen = false;
            root.sessionOpen = false;
        }
    }

    // session picker, bottom left: same box and dropdown as PWR
    Rectangle {
        id: sess
        anchors.left: parent.left
        anchors.leftMargin: 60
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 40
        visible: sessionModel.count > 0
        width: sessText.implicitWidth + 24
        height: sessText.implicitHeight + 12
        color: root.sessionOpen || sessArea.containsMouse ? root.accent : "transparent"
        border.color: root.accent
        border.width: 2

        Text {
            id: sessText
            anchors.centerIn: parent
            text: root.sessionLabel()
            color: root.sessionOpen || sessArea.containsMouse ? root.bg : root.accent
            font.family: root.mono
            font.weight: Font.DemiBold
            font.capitalization: Font.AllUppercase
            font.pixelSize: 14
            font.letterSpacing: 1.5
        }
        MouseArea {
            id: sessArea
            anchors.fill: parent
            hoverEnabled: true
            onClicked: {
                root.powerOpen = false;
                root.sessionOpen = !root.sessionOpen;
            }
        }
    }

    // the list opens upward, left-aligned to the box
    Rectangle {
        anchors.left: sess.left
        anchors.bottom: sess.top
        anchors.bottomMargin: 8
        width: 220
        height: 26 + sessEntries.implicitHeight
        visible: root.sessionOpen
        color: root.bg
        border.color: root.accent
        border.width: 2

        Rectangle {
            x: 2
            y: 2
            width: parent.width - 4
            height: 22
            color: root.accent
            Text {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: 8
                text: "SITZUNG"
                color: root.bg
                font.family: root.mono
                font.weight: Font.DemiBold
                font.pixelSize: 12
                font.letterSpacing: 1.5
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                anchors.right: parent.right
                anchors.rightMargin: 8
                text: "会话"
                color: root.bg
                font.family: "Noto Sans CJK SC"
                font.bold: true
                font.pixelSize: 13
            }
        }

        Column {
            id: sessEntries
            x: 2
            y: 26
            width: parent.width - 4

            Repeater {
                model: sessionModel.count
                Rectangle {
                    required property int index
                    width: sessEntries.width
                    height: 38
                    color: sessRow.containsMouse ? root.accent : "transparent"

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        text: sessionModel.data(sessionModel.index(index, 0), Qt.UserRole + 4)
                        color: sessRow.containsMouse ? root.bg : root.fg
                        font.family: root.mono
                        font.capitalization: Font.AllUppercase
                        font.pixelSize: 14
                        font.letterSpacing: 1.5
                    }
                    // marks the current session
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        width: 8
                        height: 8
                        visible: index === root.sessionIndex
                        color: sessRow.containsMouse ? root.bg : root.accent
                    }
                    MouseArea {
                        id: sessRow
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: {
                            root.sessionIndex = index;
                            root.sessionOpen = false;
                        }
                    }
                }
            }
        }
    }

    // PWR: the same orange outlined box as the bar, filled while its menu is open
    Rectangle {
        id: pwr
        anchors.right: parent.right
        anchors.rightMargin: 60
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 40
        visible: sddm.canReboot || sddm.canPowerOff
        width: pwrText.implicitWidth + 24
        height: pwrText.implicitHeight + 12
        color: root.powerOpen || pwrArea.containsMouse ? root.accent : "transparent"
        border.color: root.accent
        border.width: 2

        Text {
            id: pwrText
            anchors.centerIn: parent
            text: "PWR"
            color: root.powerOpen || pwrArea.containsMouse ? root.bg : root.accent
            font.family: root.mono
            font.weight: Font.DemiBold
            font.pixelSize: 14
            font.letterSpacing: 1.5
        }
        MouseArea {
            id: pwrArea
            anchors.fill: parent
            hoverEnabled: true
            onClicked: {
                root.sessionOpen = false;
                root.powerOpen = !root.powerOpen;
            }
        }
    }

    // the menu opens upward, right-aligned to the button
    Rectangle {
        anchors.right: pwr.right
        anchors.bottom: pwr.top
        anchors.bottomMargin: 8
        width: 200
        height: 26 + entries.implicitHeight
        visible: root.powerOpen
        color: root.bg
        border.color: root.accent
        border.width: 2

        Rectangle {
            x: 2
            y: 2
            width: parent.width - 4
            height: 22
            color: root.accent
            Text {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: 8
                text: "SYSTEM"
                color: root.bg
                font.family: root.mono
                font.weight: Font.DemiBold
                font.pixelSize: 12
                font.letterSpacing: 1.5
            }
        }

        Column {
            id: entries
            x: 2
            y: 26
            width: parent.width - 4

            Repeater {
                model: [
                    { kanji: "重启", label: "REBOOT", ok: sddm.canReboot },
                    { kanji: "关机", label: "SHUT DOWN", ok: sddm.canPowerOff }
                ]
                Rectangle {
                    required property var modelData
                    visible: modelData.ok
                    width: entries.width
                    height: modelData.ok ? 38 : 0
                    color: rowArea.containsMouse ? root.accent : "transparent"

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        text: modelData.label
                        color: rowArea.containsMouse ? root.bg : root.fg
                        font.family: root.mono
                        font.pixelSize: 14
                        font.letterSpacing: 1.5
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        text: modelData.kanji
                        color: rowArea.containsMouse ? root.bg : root.accent
                        font.family: "Noto Sans CJK SC"
                        font.bold: true
                        font.pixelSize: 15
                    }
                    MouseArea {
                        id: rowArea
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: modelData.label === "REBOOT" ? sddm.reboot() : sddm.powerOff()
                    }
                }
            }
        }
    }

    // the greeter's own pointer: weston never shows a theme cursor here, so draw one
    HoverHandler {
        id: pointer
        cursorShape: Qt.BlankCursor
    }
    // white chunky pixel crosshair (4px cells, short arms, open centre), like the game's
    Item {
        z: 1000
        visible: pointer.hovered
        x: pointer.point.position.x
        y: pointer.point.position.y
        Repeater {
            model: [[-3, 0], [-2, 0], [2, 0], [3, 0], [0, -3], [0, -2], [0, 2], [0, 3]]
            Rectangle {
                x: modelData[0] * 4 - 2
                y: modelData[1] * 4 - 2
                width: 4
                height: 4
                color: root.fg
            }
        }
    }

    Component.onCompleted: input.forceActiveFocus()
}
