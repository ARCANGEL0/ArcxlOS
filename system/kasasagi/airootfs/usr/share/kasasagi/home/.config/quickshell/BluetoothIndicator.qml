import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth

// Bar Bluetooth readout: BT OFF / ON / n connected. Click: BluetoothPanel; hover lists the devices.
Item {
    id: bt
    property bool onAccent: false
    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property var persist: BtPower   // loads the singleton that restores the on/off switch
    readonly property var connected: adapter ? [...adapter.devices.values].filter(d => d.connected) : []

    readonly property color tone: !adapter?.enabled ? Theme.muted : connected.length ? Theme.green : Theme.fg

    visible: adapter !== null
    implicitWidth: row.implicitWidth
    implicitHeight: row.implicitHeight

    RowLayout {
        id: row
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6

        BarText {
            color: bt.tone
            text: Theme.icons
                ? Theme.ico(!bt.adapter?.enabled ? 0xf00b2 : bt.connected.length ? 0xf00b1 : 0xf00af, bt.connected.length ? String(bt.connected.length) : "")
                : !bt.adapter?.enabled ? "BT OFF" : bt.connected.length ? "BT " + bt.connected.length : "BT ON"
        }
    }

    HitArea {
        id: area
        onClicked: panel.open = !panel.open
    }

    BluetoothPanel {
        id: panel
        screen: bt.QsWindow.window?.screen ?? null
    }

    // `qs ipc call bluetooth toggle` (Panels.qml): opens on the focused screen, closes elsewhere
    Connections {
        target: Panels
        function onBluetooth(action) {
            const here = bt.QsWindow.window?.screen?.name === Theme.focusedScreen?.name;
            panel.open = here && !panel.open;
        }
    }

    // covert: hover tooltip
    HoverTip {
        suppress: panel.open
        target: area
        text: "Bluetooth · " + (!bt.adapter?.enabled ? "OFF" : bt.connected.length ? bt.connected.map(d => d.name).join(", ") : "ON")
        hints: [["CLICK", "Devices"]]
    }
}
