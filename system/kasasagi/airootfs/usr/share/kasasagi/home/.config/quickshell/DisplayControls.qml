import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// Brightness and night light controls, embedded in BatteryPanel. Night light settings live in Settings.qml.
Item {
    id: root
    property bool open: false
    implicitHeight: content.implicitHeight

    // ---------------------------------------------------------------- brightness
    property int brightness: 0   // percent

    onOpenChanged: if (open) readBrightness.running = true

    Process {
        id: readBrightness
        command: ["brightnessctl", "-m"]
        stdout: StdioCollector {
            onStreamFinished: {
                const f = text.trim().split(",");
                if (f.length >= 4)
                    root.brightness = parseInt(f[3]);
            }
        }
    }

    // applied at most every 60 ms while dragging
    property int pendingBrightness: -1
    Timer {
        id: applyBrightness
        interval: 60
        onTriggered: {
            if (root.pendingBrightness >= 0)
                Quickshell.execDetached(["brightnessctl", "-q", "set", root.pendingBrightness + "%"]);
            root.pendingBrightness = -1;
        }
    }
    function setBrightness(v) {
        brightness = Math.max(1, Math.min(100, Math.round(v)));
        pendingBrightness = brightness;
        if (!applyBrightness.running)
            applyBrightness.start();
    }

    // ---------------------------------------------------------------- building blocks
    component Heading: PanelHeading {
        Layout.topMargin: 8
    }

    component Row_: RowLayout {
        property int icon
        property string label
        default property alias control: slot.data
        Layout.fillWidth: true
        spacing: 10
        BarText {
            text: Theme.glyph(icon)
            color: Theme.accentFg
            font.pixelSize: 16
            Layout.preferredWidth: 20
            horizontalAlignment: Text.AlignHCenter
        }
        BarText {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            text: label
            font.family: Theme.font
            elide: Text.ElideRight
        }
        Item {
            id: slot
            implicitWidth: childrenRect.width
            implicitHeight: childrenRect.height
        }
    }

    component Toggle: Rectangle {
        id: tg
        property bool on: false
        signal toggled
        implicitWidth: 36
        implicitHeight: 20
        radius: 0
        color: on ? Theme.fg : Theme.border
        Behavior on color {
            ColorAnimation { duration: 150 }
        }
        Rectangle {
            width: 14
            height: 14
            radius: 0
            y: 3
            x: tg.on ? tg.width - width - 3 : 3
            color: Theme.fg
            Behavior on x {
                NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
            }
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: tg.toggled()
        }
        // Enter flips, L on, H off
        NavSpot {
            activate: () => tg.toggled()
            adjust: d => {
                if ((d > 0) !== tg.on)
                    tg.toggled();
            }
        }
    }

    component Segmented: Rectangle {
        id: seg
        property var options: []      // [{ id, label }]
        property string current: ""
        signal picked(string id)
        readonly property int index: Math.max(0, options.findIndex(o => o.id === current))
        // H / L step, Enter cycles
        NavSpot {
            activate: () => seg.picked(seg.options[(seg.index + 1) % seg.options.length].id)
            adjust: d => seg.picked(seg.options[Math.max(0, Math.min(seg.options.length - 1, seg.index + d))].id)
        }
        readonly property real part: (width - 4) / Math.max(1, options.length)
        implicitHeight: 26
        radius: 0
        color: Theme.icons ? Qt.alpha(Theme.chip, 0.85) : Theme.bg
        border.width: Theme.icons ? 1 : 0
        border.color: Qt.alpha(Theme.fg, 0.1)

        Rectangle {
            x: 2 + seg.index * seg.part
            y: 2
            width: seg.part
            height: parent.height - 4
            radius: 0
            color: Theme.fg
            Behavior on x {
                NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
            }
        }
        Row {
            x: 2
            y: 2
            Repeater {
                model: seg.options
                delegate: Item {
                    required property var modelData
                    width: seg.part
                    height: seg.height - 4
                    BarText {
                        anchors.centerIn: parent
                        text: modelData.label
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize - 1
                        color: seg.current === modelData.id ? Theme.bg : Theme.muted
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: seg.picked(modelData.id)
                    }
                }
            }
        }
    }

    // value 0..1; emits moved(v)
    component Slider: Item {
        id: sl
        property real value: 0
        property color fill: Theme.fg
        property color track: Theme.border
        signal moved(real v)
        implicitHeight: 20

        SegMeter {
            visible: !Theme.icons
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            value: sl.value
            fill: sl.fill
            track: sl.track
        }
        // covert: twenty cells
        Row {
            visible: Theme.icons
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            spacing: 2
            Repeater {
                model: 20
                Rectangle {
                    required property int index
                    width: (sl.width - 38) / 20
                    height: 10
                    color: index < Math.round(sl.value * 20) ? sl.fill : Qt.alpha(Theme.fg, 0.08)
                    Behavior on color {
                        ColorAnimation { duration: 100 }
                    }
                }
            }
        }
        MouseArea {
            id: drag
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onPressed: e => sl.moved(Math.max(0, Math.min(1, e.x / width)))
            onPositionChanged: e => {
                if (pressed)
                    sl.moved(Math.max(0, Math.min(1, e.x / width)));
            }
            onWheel: w => sl.moved(Math.max(0, Math.min(1, sl.value + (w.angleDelta.y > 0 ? 0.05 : -0.05))))
        }
        // H / L by 5%
        NavSpot {
            adjust: d => sl.moved(Math.max(0, Math.min(1, sl.value + d * 0.05)))
        }
    }

    ColumnLayout {
        id: content
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: 10

        Heading { visible: !Theme.icons; text: "Display" }
        SummaryBar {
            Layout.topMargin: 8
            label: "DISPLAY"
            value: root.brightness + "%"
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            BarText {
                text: Theme.glyph(root.brightness < 40 ? 0xf00de : root.brightness < 75 ? 0xf00df : 0xf00e0)
                color: Theme.accentFg
                font.pixelSize: 16
                Layout.preferredWidth: 20
                horizontalAlignment: Text.AlignHCenter
            }
            Slider {
                Layout.fillWidth: true
                value: root.brightness / 100
                fill: Theme.icons ? Theme.soft : Theme.fg
                onMoved: v => root.setBrightness(v * 100)
            }
            BarText {
                text: root.brightness + "%"
                color: Theme.muted
                font.pixelSize: Theme.fontSize - 1
                Layout.preferredWidth: 42
                horizontalAlignment: Text.AlignRight
            }
        }

        // night light: off / sunset to sunrise / always, and how warm
        Row_ {
            icon: Settings.nightMode === "off" ? 0xf0594 : 0xf0f36
            label: "Night light"
            Segmented {
                implicitWidth: 150
                options: [{ id: "off", label: "Off" }, { id: "auto", label: "Auto" }, { id: "on", label: "On" }]
                current: Settings.nightMode
                onPicked: id => Settings.setNightMode(id)
            }
        }
        RowLayout {
            Layout.fillWidth: true
            visible: Settings.nightMode !== "off"
            spacing: 10
            BarText {
                text: Theme.glyph(0xf050f)
                color: Theme.accentFg
                font.pixelSize: 16
                Layout.preferredWidth: 20
                horizontalAlignment: Text.AlignHCenter
            }
            // left = warmest
            Slider {
                Layout.fillWidth: true
                value: (6000 - Settings.nightTemp) / 3500
                fill: Theme.icons ? Theme.caution : Theme.warn
                onMoved: v => Settings.setNightTemp(6000 - v * 3500)
            }
            BarText {
                text: Settings.nightTemp + "K"
                color: Theme.muted
                font.pixelSize: Theme.fontSize - 1
                Layout.preferredWidth: 42
                horizontalAlignment: Text.AlignRight
            }
        }
        BarText {
            visible: Settings.nightMode === "auto" && !Settings.hasLocation
            text: "19:00–07:00 until the weather finds your location"
            color: Theme.muted
            font.pixelSize: Theme.fontSize - 2
            Layout.leftMargin: 30
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
        }
    }
}
