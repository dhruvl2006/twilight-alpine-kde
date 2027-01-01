import QtQuick
import QtQuick.Layouts
import org.kde.bluezqt as BluezQt

ColumnLayout {
    id: btView
    property string iconBase: ""
    property var busyMap: ({})

    signal backRequested()
    signal openSettings(string cmd)

    readonly property var adapter: BluezQt.Manager.usableAdapter
    readonly property bool btPowered: !!(adapter && adapter.powered)
    readonly property bool discovering: !!(adapter && adapter.discovering)

    readonly property var visibleDevices: {
        var list = [];
        var raw = BluezQt.Manager.devices || [];
        for (var i = 0; i < raw.length; i++) {
            var d = raw[i];
            if (!d) continue;
            if (d.connected || d.paired || btView.discovering) list.push(d);
        }
        list.sort(function(a, b) {
            if (a.connected !== b.connected) return a.connected ? -1 : 1;
            if (a.paired !== b.paired) return a.paired ? -1 : 1;
            var na = String(a.friendlyName || a.name || a.address).toLowerCase();
            var nb = String(b.friendlyName || b.name || b.address).toLowerCase();
            return na < nb ? -1 : (na > nb ? 1 : 0);
        });
        return list;
    }

    readonly property int connectedCount: {
        var n = 0;
        var raw = BluezQt.Manager.devices || [];
        for (var i = 0; i < raw.length; i++) {
            if (raw[i] && raw[i].connected) n++;
        }
        return n;
    }

    function setBusy(ubi, val) {
        var m = Object.assign({}, btView.busyMap);
        if (val) m[ubi] = true;
        else delete m[ubi];
        btView.busyMap = m;
    }

    function deviceIcon(dev) {
        if (!dev) return "cc-bt-light.svg";
        var ic = String(dev.icon || "").toLowerCase();
        if (ic.indexOf("headphone") !== -1 || ic.indexOf("headset") !== -1 || ic.indexOf("audio") !== -1) return "cc-headphones.svg";
        if (ic.indexOf("phone") !== -1) return "cc-phone-big.svg";
        if (ic.indexOf("mouse") !== -1) return "cc-mouse.svg";
        if (ic.indexOf("keyboard") !== -1) return "cc-kbd.svg";
        return "cc-bt-light.svg";
    }

    Timer {
        interval: 8000
        repeat: true
        running: Object.keys(btView.busyMap).length > 0
        onTriggered: btView.busyMap = ({})
    }

    spacing: 14

    SubHeader {
        iconBase: btView.iconBase
        titleText: "Bluetooth"
        subtitleText: !btView.adapter ? "No adapter found" : (btView.btPowered ? (btView.connectedCount > 0 ? (btView.connectedCount + " connected") : (btView.discovering ? "Scanning nearby…" : "Ready to connect")) : "Turned off")
        extraRightIcon: btView.btPowered ? "cc-refresh.svg" : ""
        extraRightActive: btView.discovering
        rightIcon: "cc-gear.svg"
        onBackClicked: btView.backRequested()
        onExtraRightClicked: {
            if (!btView.adapter) return;
            if (btView.adapter.discovering) btView.adapter.stopDiscovery();
            else btView.adapter.startDiscovery();
        }
        onRightClicked: btView.openSettings("nohup kcmshell6 kcm_bluetooth >/dev/null 2>&1 &")
    }

    // Radio toggle card
    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 60
        radius: 16
        color: Qt.rgba(1, 1, 1, 0.08)

        RowLayout {
            anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14; spacing: 12
            Rectangle {
                Layout.preferredWidth: 36; Layout.preferredHeight: 36; radius: 18
                color: btView.btPowered ? "#8E5CD9" : Qt.rgba(1, 1, 1, 0.11)
                Image { anchors.centerIn: parent; source: btView.iconBase + "cc-bt-light.svg"; width: 18; height: 18; sourceSize.width: 18; sourceSize.height: 18; smooth: true }
            }
            ColumnLayout {
                Layout.fillWidth: true; spacing: 1
                Text { text: "Bluetooth radio"; color: "#F7F6FC"; font.family: "Adwaita Sans"; font.pixelSize: 14; font.weight: Font.DemiBold; elide: Text.ElideRight; Layout.fillWidth: true }
                Text { text: btView.adapter ? (btView.btPowered ? (btView.adapter.name || "Powered on") : "Off") : "Unavailable"; color: "#9D99B5"; font.family: "Adwaita Sans"; font.pixelSize: 11; elide: Text.ElideRight; Layout.fillWidth: true }
            }
            Rectangle {
                Layout.preferredWidth: 44; Layout.preferredHeight: 26; radius: 13
                color: btView.btPowered ? "#8E5CD9" : Qt.rgba(1, 1, 1, 0.13)
                Behavior on color { ColorAnimation { duration: 140 } }
                Rectangle { width: 20; height: 20; radius: 10; anchors.verticalCenter: parent.verticalCenter; x: btView.btPowered ? 21 : 3; color: "#FFFFFF"; Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } } }
            }
        }
        MouseArea {
            anchors.fill: parent; enabled: btView.adapter !== null
            cursorShape: btView.adapter !== null ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: if (btView.adapter) btView.adapter.powered = !btView.adapter.powered
        }
    }

    Text { Layout.leftMargin: 4; text: btView.discovering ? "Paired & nearby devices" : "Paired devices"; color: "#9D99B5"; font.family: "Adwaita Sans"; font.pixelSize: 12; font.weight: Font.Medium }

    Rectangle {
        Layout.fillWidth: true
        Layout.fillHeight: true
        radius: 16
        color: Qt.rgba(1, 1, 1, 0.068)
        clip: true

        Text {
            visible: btView.visibleDevices.length === 0
            anchors.centerIn: parent
            text: btView.btPowered ? "No paired devices yet" : "Turn on Bluetooth to connect devices"
            color: "#9692AD"
            font.family: "Adwaita Sans"; font.pixelSize: 13
        }

        ListView {
            visible: btView.visibleDevices.length > 0
            anchors.fill: parent
            clip: true
            model: btView.visibleDevices

            delegate: Item {
                id: devRow
                readonly property var dev: modelData
                readonly property bool isConn: !!(dev && dev.connected)
                readonly property bool isPaired: !!(dev && dev.paired)
                readonly property bool isBusy: !!(dev && btView.busyMap[dev.ubi])
                readonly property int batPct: (dev && dev.battery) ? Number(dev.battery.percentage) : -1

                Connections {
                    target: devRow.dev
                    function onConnectedChanged() { if (devRow.dev) btView.setBusy(devRow.dev.ubi, false); }
                    function onPairedChanged() { if (devRow.dev) btView.setBusy(devRow.dev.ubi, false); }
                }

                width: ListView.view.width
                height: 62

                Rectangle {
                    visible: index > 0
                    anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
                    anchors.leftMargin: 62; anchors.rightMargin: 16; height: 1
                    color: Qt.rgba(1, 1, 1, 0.06)
                }

                Rectangle {
                    anchors.fill: parent
                    topLeftRadius: index === 0 ? 16 : 0; topRightRadius: index === 0 ? 16 : 0
                    bottomLeftRadius: index === btView.visibleDevices.length - 1 ? 16 : 0; bottomRightRadius: index === btView.visibleDevices.length - 1 ? 16 : 0
                    color: drMa.containsMouse ? Qt.rgba(1, 1, 1, 0.07) : (devRow.isConn ? Qt.rgba(0.56, 0.36, 0.85, 0.16) : "transparent")
                }

                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 16; spacing: 12

                    Rectangle {
                        Layout.preferredWidth: 36; Layout.preferredHeight: 36; radius: 18
                        color: devRow.isConn ? "#8E5CD9" : Qt.rgba(1, 1, 1, 0.10)
                        Image { anchors.centerIn: parent; source: btView.iconBase + btView.deviceIcon(devRow.dev); width: 18; height: 18; sourceSize.width: 18; sourceSize.height: 18; smooth: true }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 1
                        Text {
                            text: devRow.dev ? (devRow.dev.friendlyName || devRow.dev.name || devRow.dev.address) : "Device"
                            color: "#F7F6FC"
                            font.family: "Adwaita Sans"; font.pixelSize: 13
                            font.weight: devRow.isConn ? Font.DemiBold : Font.Medium
                            elide: Text.ElideRight; Layout.fillWidth: true
                        }
                        Text {
                            text: {
                                if (devRow.isBusy) return devRow.isConn ? "Disconnecting…" : (devRow.isPaired ? "Connecting…" : "Pairing…");
                                if (devRow.isConn) return devRow.batPct >= 0 ? ("Connected, " + devRow.batPct + "%") : "Connected";
                                return devRow.isPaired ? "Not connected" : "Available to pair";
                            }
                            color: devRow.isConn ? "#C5B8FF" : "#9692AD"
                            font.family: "Adwaita Sans"; font.pixelSize: 11
                        }
                    }

                    Text {
                        visible: !devRow.isBusy && (drMa.containsMouse || devRow.isConn || !devRow.isPaired)
                        text: devRow.isConn ? "Disconnect" : (devRow.isPaired ? "Connect" : "Pair")
                        color: devRow.isConn ? "#C8C3E0" : "#C5B8FF"
                        font.family: "Adwaita Sans"; font.pixelSize: 12; font.weight: Font.Medium
                    }
                }

                MouseArea {
                    id: drMa
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: btView.btPowered && !devRow.isBusy && devRow.dev !== null
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: {
                        btView.setBusy(devRow.dev.ubi, true);
                        if (devRow.isConn) devRow.dev.disconnectFromDevice();
                        else if (devRow.isPaired) devRow.dev.connectToDevice();
                        else devRow.dev.pair();
                    }
                }
            }
        }
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 42
        radius: 21
        color: pairMa.containsMouse ? Qt.rgba(1, 1, 1, 0.125) : Qt.rgba(1, 1, 1, 0.08)
        Text { anchors.centerIn: parent; text: "Pair new device"; color: "#F7F6FC"; font.family: "Adwaita Sans"; font.pixelSize: 13; font.weight: Font.Medium }
        MouseArea {
            id: pairMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
            onClicked: btView.openSettings("nohup bluedevil-wizard >/dev/null 2>&1 &")
        }
    }
}
