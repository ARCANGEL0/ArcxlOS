import QtQuick

// Covert SIGNAL: a host's line comes in as a Deus Ex Infolink call over the spectrum (caption, name plate,
// voice trace, typed words); gone when the line ends.
Item {
    id: root
    property string host: ""
    property string station: ""
    property string channel: ""
    property string origin: "SIGNAL · " + station
    property string words: ""
    // ScopeViz.amp, the trace's swing
    property var levels: []
    readonly property bool active: visible

    property int typed: 0
    onWordsChanged: typed = 0
    onVisibleChanged: if (visible) {
        typed = 0;
        reveal.restart();
    }
    Timer {
        running: root.visible && root.typed < root.words.length
        interval: 28
        repeat: true
        onTriggered: root.typed++
    }

    Item {
        id: body
        anchors.fill: parent
        opacity: 0

        Row {
            id: head
            anchors.left: parent.left
            anchors.top: parent.top
            spacing: 7
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 6
                height: 6
                color: Theme.accent
            }
            Text {
                text: "INFOLINK"
                color: Theme.muted
                font.family: Theme.font
                font.pixelSize: 10
                font.letterSpacing: 1.5
            }
        }
        Text {
            anchors.right: parent.right
            anchors.verticalCenter: head.verticalCenter
            text: "ENCRYPTED · " + root.channel
            color: Theme.muted
            font.family: Theme.font
            font.pixelSize: 10
            font.letterSpacing: 1.5
        }
        Rectangle {
            id: rule
            anchors.top: head.bottom
            anchors.topMargin: 8
            width: parent.width
            height: 1
            color: Theme.lift
        }

        Text {
            id: name
            anchors.top: rule.bottom
            anchors.topMargin: 10
            text: root.host.toUpperCase()
            color: Theme.fg
            font.family: Theme.pixelFont
            font.pixelSize: 20
            font.letterSpacing: 2
            font.weight: Font.DemiBold
            font.variableAxes: { "wght": 600 }
        }
        Text {
            id: from
            anchors.top: name.bottom
            anchors.topMargin: 3
            text: root.origin
            color: Theme.muted
            font.family: Theme.font
            font.pixelSize: 11
            font.letterSpacing: 1
        }

        VoiceTrace {
            id: trace
            anchors.top: from.bottom
            anchors.topMargin: 12
            width: parent.width
            height: 40
            levels: root.levels
        }

        Text {
            anchors.top: trace.bottom
            anchors.topMargin: 12
            width: parent.width
            text: root.words.slice(0, root.typed)
            color: Theme.fg
            font.family: Theme.font
            font.pixelSize: 13
            lineHeight: 1.2
            wrapMode: Text.WordWrap
            maximumLineCount: 4
            elide: Text.ElideRight
        }
    }

    Rectangle {
        id: flash
        anchors.fill: parent
        color: Theme.fg
        opacity: 0
    }
    SequentialAnimation {
        id: reveal
        ScriptAction {
            script: {
                body.opacity = 0;
                flash.opacity = 0.9;
            }
        }
        PauseAnimation { duration: 60 }
        ParallelAnimation {
            NumberAnimation { target: flash; property: "opacity"; to: 0; duration: 240; easing.type: Easing.OutQuad }
            NumberAnimation { target: body; property: "opacity"; to: 1; duration: 240; easing.type: Easing.OutQuad }
        }
    }
}
