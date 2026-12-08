import QtQuick

// SIGNAL's transcript (L on the radio panel): synced lyrics typed out at a cursor like a teleprompter,
// plain lyrics rolled over the song, host lines along the bottom. All data from Radio (radiod reads the
// lyrics from disk, see tools/lyrics.py). Covert: a plain ebook page.
Item {
    id: root
    clip: true

    readonly property var lines: Radio.lyricLines
    readonly property string kind: Radio.on || Radio.tape ? Radio.lyricsKind : ""
    readonly property real pos: Radio.songPos
    // -1 before the first line
    readonly property int at: {
        let i = -1;
        for (let k = 0; k < lines.length; k++) {
            if (lines[k][0] <= pos)
                i = k;
            else
                break;
        }
        return i;
    }
    property bool blink: true
    Timer {
        interval: 420
        repeat: true
        running: root.visible
        onTriggered: root.blink = !root.blink
    }

    function clock(s) {
        s = Math.max(0, Math.floor(s));
        return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0");
    }

    readonly property bool page: Theme.icons
    Item {
        id: pageHead
        visible: root.page
        anchors { left: parent.left; right: parent.right; top: parent.top }
        height: visible ? pageTitle.implicitHeight + pageBy.implicitHeight + 12 : 0
        Text {
            id: pageTitle
            anchors { left: parent.left; right: pageStatus.left; rightMargin: 10; top: parent.top }
            text: Radio.haunted ? "Intercept" : Radio.title || (Radio.on || Radio.tape ? "Untitled" : "No carrier")
            color: Theme.fg
            font.family: Theme.font
            font.pixelSize: 15
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
        Text {
            id: pageBy
            anchors { left: parent.left; right: parent.right; top: pageTitle.bottom; topMargin: 2 }
            text: Radio.haunted ? "" : Radio.artist
            color: Theme.muted
            font.family: Theme.font
            font.pixelSize: 12
            elide: Text.ElideRight
        }
        Text {
            id: pageStatus
            anchors { right: parent.right; verticalCenter: pageTitle.verticalCenter }
            text: head.statusText
            color: Radio.haunted ? Theme.bad : Theme.muted
            font.family: Theme.font
            font.pixelSize: 10
            font.letterSpacing: 1.5
        }
        Rectangle {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: 1
            color: Theme.lift
        }
    }

    Item {
        id: head
        visible: !root.page
        anchors { left: parent.left; right: parent.right; top: parent.top }
        height: visible ? 18 : 0
        readonly property string statusText: Radio.haunted ? "INTERCEPT" : headStatus.status[0]
        BarText {
            anchors { left: parent.left; verticalCenter: parent.verticalCenter }
            text: "TRANSCRIPT"
            color: Theme.cyan
            font.pixelSize: Theme.fontSize - 4
            font.letterSpacing: 2
        }
        BarText {
            id: headStatus
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            readonly property var status: ({
                "timed": [root.at < 0 && root.lines.length ? "SYNC LOCK  T-" + Math.ceil(root.lines[0][0] - root.pos) : "SYNC LOCK", Theme.cyan],
                "plain": ["FREE ROLL", Theme.warn],
                "instrumental": ["CARRIER ONLY", Theme.cyan],
                "none": ["NO TRANSCRIPT", Theme.warn],
                "": [Radio.on || Radio.tape ? "ACQUIRING" : "NO CARRIER", Theme.border]
            })[Radio.haunted ? "" : root.kind] ?? ["", Theme.border]
            text: Radio.haunted ? "INTERCEPT" : status[0]
            color: Radio.haunted ? Theme.bad : status[1]
            font.pixelSize: Theme.fontSize - 4
            font.letterSpacing: 2
        }
        Rectangle {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: 1
            color: Theme.border
        }
    }

    ListView {
        id: list
        anchors { left: parent.left; right: parent.right; top: root.page ? pageHead.bottom : head.bottom; bottom: hostStrip.top; topMargin: root.page ? 10 : 6; bottomMargin: 4; rightMargin: root.page ? 14 : 0 }
        visible: (root.kind === "timed" || root.kind === "plain") && !Radio.haunted
        model: root.lines
        interactive: false
        spacing: 3
        currentIndex: Math.max(0, root.at)
        // the current line sits a bit above the middle
        highlightRangeMode: ListView.StrictlyEnforceRange
        preferredHighlightBegin: height * 0.4
        preferredHighlightEnd: height * 0.4 + 20
        highlightMoveDuration: 380
        highlightMoveVelocity: -1

        delegate: Item {
            id: row
            required property var modelData
            required property int index
            readonly property int rel: index - root.at
            readonly property bool live: rel === 0
            readonly property string words: modelData[1] || "· · ·"
            // typed fast, done well before the next line
            readonly property real next: index + 1 < root.lines.length ? root.lines[index + 1][0] : modelData[0] + 6
            readonly property real perChar: Math.min(0.035, Math.max(0.008, (next - modelData[0]) * 0.55 / Math.max(1, words.length)))
            readonly property int shown: live && !root.page ? Math.min(words.length, Math.floor((root.pos - modelData[0]) / perChar) + 1) : words.length
            width: list.width
            // the whole line is laid out from the start and the cursor drawn over it, so wrapping never changes mid-type
            height: line.implicitHeight
            opacity: rel < 0 ? Math.max(0.12, 0.55 + rel * 0.14) : rel === 0 ? 1 : rel <= 2 ? 0.55 : 0.25

            function esc(t) {
                return t.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
            }

            BarText {
                id: prompt
                width: root.page ? 0 : 14
                height: row.height
                visible: row.live && !root.page
                text: ">"
                color: Theme.signalInk
                font.pixelSize: line.font.pixelSize
                verticalAlignment: Text.AlignTop
            }
            TextEdit {
                id: line
                x: prompt.width
                width: parent.width - prompt.width
                readOnly: true
                activeFocusOnPress: false
                selectByMouse: false
                wrapMode: TextEdit.Wrap
                textFormat: TextEdit.RichText
                font.family: Theme.font
                font.pixelSize: Theme.fontSize - 1
                // covert: as written; the others in capitals
                font.capitalization: Theme.icons ? Font.MixedCase : Font.AllUppercase
                color: row.live ? Theme.fg : row.rel < 0 ? Theme.muted : root.page ? Theme.soft : Theme.border
                text: row.live && row.shown < row.words.length
                    ? row.esc(row.words.slice(0, row.shown)) + "<span style='color:transparent'>" + row.esc(row.words.slice(row.shown)) + "</span>"
                    : row.esc(row.words)
            }
            Rectangle {
                // clamped: during a line change `shown` can run past the text
                readonly property rect at: row.live ? line.positionToRectangle(Math.min(row.shown, line.length)) : Qt.rect(0, 0, 0, 0)
                visible: row.live && !root.page && (row.shown < row.words.length || root.blink)
                x: line.x + at.x + (row.shown >= row.words.length ? 2 : 0)
                y: line.y + at.y + 1
                width: Math.round(line.font.pixelSize * 0.6)
                height: Math.max(4, at.height - 2)
                color: Theme.fg
            }
        }
    }

    // the haunt's transcript printed as lines like the lyrics: the live one typed in place and glitching, older ones fading
    Column {
        id: hauntRows
        anchors.centerIn: list
        spacing: 5
        visible: Radio.haunted && Radio.feedItems.length > 0
        Repeater {
            model: Radio.feedItems
            BarText {
                required property string modelData
                required property int index
                anchors.horizontalCenter: parent.horizontalCenter
                text: modelData
                color: Theme.bad
                opacity: Math.max(0.15, 1 - (Radio.feedItems.length - 1 - index) * 0.25)
                font.capitalization: Font.AllUppercase
                font.pixelSize: Theme.fontSize
                font.letterSpacing: 2
            }
        }
    }

    Column {
        anchors.centerIn: list
        spacing: 6
        visible: !list.visible
        BarText {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: !hauntRows.visible
            readonly property string msg: Radio.haunted ? (Radio.feed || Radio.noise) : root.kind === "instrumental" ? (root.page ? "Instrumental" : "♪ INSTRUMENTAL ♪") : root.kind === "none" ? (root.page ? "No words on file" : "NO TRANSCRIPT ON FILE") : Radio.on || Radio.tape ? (root.page ? "Acquiring…" : "ACQUIRING") : (root.page ? "No carrier" : "NO CARRIER")
            text: msg
            font.capitalization: root.page && !Radio.haunted ? Font.MixedCase : Font.AllUppercase
            color: Radio.haunted ? Theme.bad : root.page ? Theme.muted : root.kind === "none" ? Theme.warn : root.kind === "instrumental" ? Theme.cyan : Theme.border
            font.pixelSize: Theme.fontSize
            font.letterSpacing: 1
        }
        BarText {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: !Radio.haunted && !root.page && (root.kind === "instrumental" || root.kind === "none")
            text: (root.kind === "instrumental" ? "NO VOICE ON THIS CARRIER" : "TOOLS/LYRICS.PY TO FETCH") + (root.blink ? " █" : "  ")
            color: Theme.muted
            font.pixelSize: Theme.fontSize - 4
            font.letterSpacing: 1
        }
    }

    Item {
        id: hostStrip
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        readonly property string host: Radio.on ? (Radio.stations[Radio.current]?.host ?? "") : ""
        readonly property bool up: Radio.say !== ""
        property double since: 0
        property int typed: 0
        height: up ? hostText.implicitHeight + 8 : 0
        Behavior on height { NumberAnimation { duration: 140 } }
        Connections {
            target: Radio
            function onSayChanged() {
                hostStrip.since = Date.now();
                hostStrip.typed = 0;
            }
        }
        Timer {
            interval: 40
            repeat: true
            running: hostStrip.up
            onTriggered: hostStrip.typed = Math.floor((Date.now() - hostStrip.since) / 45)
        }
        Rectangle {
            anchors { left: parent.left; right: parent.right; top: parent.top }
            height: 1
            color: Theme.border
            visible: hostStrip.up
        }
        BarText {
            id: hostText
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            visible: hostStrip.up
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
            font.capitalization: Theme.icons ? Font.MixedCase : Font.AllUppercase
            font.pixelSize: Theme.fontSize - 3
            lineHeightMode: Text.FixedHeight
            lineHeight: font.pixelSize + 5
            color: Theme.signalInk
            text: (hostStrip.host ? hostStrip.host + " ▸ " : "HOST ▸ ") + Radio.say.slice(0, hostStrip.typed) + "█"
        }
    }

    // covert's page scroll indicator
    Item {
        visible: root.page && list.visible && root.lines.length > 0
        anchors { right: parent.right; top: list.top; bottom: list.bottom }
        width: 2
        Rectangle {
            anchors.fill: parent
            color: Theme.lift
        }
        Rectangle {
            readonly property real frac: Math.min(1, Math.max(0.08, list.height / Math.max(1, list.contentHeight)))
            readonly property real at: root.lines.length > 1 ? Math.max(0, root.at) / (root.lines.length - 1) : 0
            width: parent.width
            height: parent.height * frac
            y: (parent.height - height) * at
            color: Theme.soft
            Behavior on y {
                NumberAnimation { duration: 380; easing.type: Easing.OutCubic }
            }
        }
    }

    // faint scanlines (not on covert)
    Column {
        visible: !root.page
        anchors.fill: parent
        spacing: 2
        Repeater {
            model: Math.max(0, Math.ceil(root.height / 3))
            Rectangle {
                width: root.width
                height: 1
                color: "#000000"
                opacity: 0.18
            }
        }
    }
}
