import QtQuick

// Covert's lock screen (a Deus Ex login terminal), driven by the same lock state as LockSurface.qml; what it
// can't know itself comes in as properties.
FocusScope {
    id: cl
    required property var lockState
    property date date: new Date()
    property string host: ""
    property string user: ""
    property string layoutCode: ""
    property string batteryText: ""
    signal keyPressed(int key)

    readonly property bool denied: lockState.error && !lockState.busy
    readonly property color chip: Qt.alpha(Theme.chip, 0.78)

    Connections {
        target: cl.lockState
        function onFailed() {
            sway.restart();
        }
        function onPasswordChanged() {
            if (cl.lockState.password !== input.text)
                input.text = cl.lockState.password;
        }
    }
    SequentialAnimation {
        id: sway
        NumberAnimation { target: shift; property: "x"; to: -12; duration: 90; easing.type: Easing.OutQuad }
        NumberAnimation { target: shift; property: "x"; to: 8; duration: 130; easing.type: Easing.InOutQuad }
        NumberAnimation { target: shift; property: "x"; to: -3; duration: 130; easing.type: Easing.InOutQuad }
        NumberAnimation { target: shift; property: "x"; to: 0; duration: 180; easing.type: Easing.OutQuad }
    }

    // the input is invisible; the box draws it
    TextInput {
        id: input
        width: 0
        height: 0
        opacity: 0
        focus: true
        echoMode: TextInput.Password
        enabled: !cl.lockState.busy
        onTextChanged: {
            cl.lockState.password = text;
            if (text.length)
                cl.lockState.error = false;
        }
        onAccepted: cl.lockState.submit()
        Keys.onPressed: event => cl.keyPressed(event.key)
        Keys.onEscapePressed: text = ""
        Component.onCompleted: text = cl.lockState.password
    }
    MouseArea {
        anchors.fill: parent
        onClicked: input.forceActiveFocus()
    }

    Rectangle {
        anchors.fill: parent
        opacity: 0.85
        gradient: Gradient {
            GradientStop { position: 0; color: "#2c5a6b" }
            GradientStop { position: 1; color: "#173440" }
        }
    }

    // ---------------------------------------------------------------- the padlock and the box
    Column {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -40
        spacing: 24
        transform: Translate { id: shift }

        Canvas {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 40
            height: 52
            onPaint: {
                const ctx = getContext("2d");
                const c = width / 2;
                ctx.reset();
                ctx.strokeStyle = Theme.fg;
                ctx.lineWidth = 4;
                ctx.beginPath();
                ctx.moveTo(c - 11, 26);
                ctx.lineTo(c - 11, 15);
                ctx.arc(c, 15, 11, Math.PI, 0);
                ctx.lineTo(c + 11, 26);
                ctx.stroke();
                ctx.fillStyle = Theme.fg;
                ctx.fillRect(c - 17, 25, 34, 26);
            }
        }

        // the box carries all states: PASSWORD, VERIFYING / TOUCH YOUR KEY, red denial; typing clears it
        Rectangle {
            id: box
            width: 360
            height: 42
            color: cl.denied && !input.text.length ? Theme.bad : "#e9ecee"
            Behavior on color {
                ColorAnimation { duration: 120 }
            }
            Text {
                visible: cl.lockState.busy || !input.text.length
                anchors.centerIn: parent
                text: cl.denied || cl.lockState.busy ? (cl.lockState.message || (cl.denied ? "ACCESS DENIED" : "VERIFYING…")) : "PASSWORD"
                color: cl.denied ? "#ffffff" : Theme.muted
                font.family: "Montserrat"
                font.pixelSize: 13
                font.weight: cl.denied ? Font.DemiBold : Font.Normal
                font.letterSpacing: 2
            }
            // drawn dots: the font's bullet is too thin
            Row {
                visible: !cl.lockState.busy && input.text.length > 0
                anchors.centerIn: parent
                spacing: 8
                Repeater {
                    model: Math.min(input.text.length, Math.floor((box.width - 48 + 8) / 18))  // as many as fit, 24 px clear each side
                    Rectangle {
                        width: 10
                        height: 10
                        radius: 5
                        color: "#1a2026"
                    }
                }
            }
        }

    }

    // ---------------------------------------------------------------- info chips
    component Chip: Rectangle {
        property alias text: label.text
        property alias textColor: label.color
        property bool header: false
        width: label.implicitWidth + 22
        height: header ? 30 : 28
        color: header ? Qt.alpha(Theme.chip, 0.9) : cl.chip
        Text {
            id: label
            anchors.verticalCenter: parent.verticalCenter
            x: 11
            color: Theme.fg
            font.family: "Montserrat"
            font.pixelSize: parent.header ? 15 : 14
            font.letterSpacing: 0.5
        }
    }
    Column {
        anchors.right: parent.right
        anchors.rightMargin: parent.width * 0.1
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: 30
        spacing: 4

        Chip { header: true; text: "SESSION" }
        Chip { text: (cl.user || "USER").toUpperCase() + (cl.host ? "@" + cl.host.toUpperCase() : ""); textColor: "#a8e6a1" }
        Item { width: 1; height: 14 }
        Chip { header: true; text: "SYSTEM INFO" }
        Chip { text: "TIME : " + Qt.formatDateTime(cl.date, "HH:mm") + "  ·  " + Qt.locale("en_US").toString(cl.date, "ddd MMM d").toUpperCase() }
        Chip { visible: Weather.ready; text: Theme.ico(Weather.icon(Weather.code, Weather.night), "WEATHER : " + Weather.temp + "°  ·  " + Weather.desc) }
        Chip { visible: cl.layoutCode !== ""; text: "LAYOUT : " + cl.layoutCode }
        Chip { visible: cl.batteryText !== ""; text: "POWER : " + cl.batteryText }
    }

}
