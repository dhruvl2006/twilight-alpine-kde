import QtQuick
import QtQuick.Layouts
import org.kde.bluezqt as BluezQt
import org.kde.plasma.plasma5support as Plasma5Support

ColumnLayout {
    id: devView
    property string iconBase: ""
    property var storageDevices: []
    property var portableDevices: []
    property var usbDevices: []
    property var connectDevices: []
    property bool showInternalStorage: false
    property bool showInternalUsb: false
    property string errorMsg: ""
    property string busyPath: ""

    signal backRequested()
    signal refreshRequested()
    signal openSubView(string tab)
    signal openSettings(string cmd)

    readonly property var btConnected: {
        var out = [];
        var raw = BluezQt.Manager.devices || [];
        for (var i = 0; i < raw.length; i++) {
            if (raw[i] && raw[i].connected) out.push(raw[i]);
        }
        return out;
    }

    readonly property var visibleStorage: {
        var out = [];
        for (var i = 0; i < storageDevices.length; i++) {
            if (storageDevices[i].removable || devView.showInternalStorage) out.push(storageDevices[i]);
        }
        return out;
    }

    readonly property var visibleUsb: {
        var out = [];
        for (var i = 0; i < usbDevices.length; i++) {
            if (!usbDevices[i].internal || devView.showInternalUsb) out.push(usbDevices[i]);
        }
        return out;
    }

    function shQuote(s) {
        return "'" + String(s).replace(/'/g, "'\\''") + "'";
    }

    Plasma5Support.DataSource {
        id: actionRunner
        engine: "executable"
        onNewData: function(src, data) {
            disconnectSource(src);
            devView.busyPath = "";
            var code = data && data["exit code"] !== undefined ? Number(data["exit code"]) : 0;
            var err = data && data.stderr ? String(data.stderr).trim() : "";
            if (code !== 0) {
                devView.errorMsg = err !== "" ? err : "Device action failed (exit " + code + ")";
            } else {
                devView.errorMsg = "";
            }
            devView.refreshRequested();
        }
    }

    function runAction(key, cmd) {
        devView.errorMsg = "";
        devView.busyPath = key;
        actionRunner.connectSource(cmd);
    }

    spacing: 12

    SubHeader {
        iconBase: devView.iconBase
        titleText: "Devices"
        subtitleText: {
            var parts = [];
            if (devView.portableDevices.length > 0) parts.push(devView.portableDevices.length + (devView.portableDevices.length === 1 ? " phone/cam" : " phones/cams"));
            var rem = 0;
            for (var i = 0; i < devView.storageDevices.length; i++) if (devView.storageDevices[i].removable) rem++;
            if (rem > 0) parts.push(rem + (rem === 1 ? " drive" : " drives"));
            if (devView.btConnected.length > 0) parts.push(devView.btConnected.length + " BT");
            return parts.length > 0 ? parts.join(", ") : "Storage, phones & peripherals";
        }
        extraRightIcon: "cc-refresh.svg"
        rightIcon: "cc-gear.svg"
        onBackClicked: devView.backRequested()
        onExtraRightClicked: devView.refreshRequested()
        onRightClicked: devView.openSettings("nohup kcmshell6 kcm_device_automounter >/dev/null 2>&1 &")
    }

    // Dismissible error banner
    Rectangle {
        visible: devView.errorMsg !== ""
        Layout.fillWidth: true
        implicitHeight: errRow.implicitHeight + 16
        radius: 14
        color: Qt.rgba(0.95, 0.42, 0.53, 0.16)
        RowLayout {
            id: errRow
            anchors.fill: parent; anchors.margins: 10; spacing: 10
            Text { text: devView.errorMsg; color: "#F7B0C0"; font.family: "Adwaita Sans"; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true }
            Text {
                text: "Dismiss"; color: "#F7F6FC"; font.family: "Adwaita Sans"; font.pixelSize: 12; font.weight: Font.Medium
                MouseArea { anchors.fill: parent; anchors.margins: -5; cursorShape: Qt.PointingHandCursor; onClicked: devView.errorMsg = "" }
            }
        }
    }

    Flickable {
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        contentWidth: width
        contentHeight: devCol.implicitHeight + 8
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: devCol
            width: parent.width
            spacing: 14

            // === PHONES & CAMERAS (USB MTP / PTP) ===
            ColumnLayout {
                visible: devView.portableDevices.length > 0
                Layout.fillWidth: true
                spacing: 8
                Text { Layout.leftMargin: 4; text: "Phones & cameras"; color: "#9D99B5"; font.family: "Adwaita Sans"; font.pixelSize: 12; font.weight: Font.Medium }

                Repeater {
                    model: devView.portableDevices
                    delegate: Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 62
                        radius: 16
                        color: Qt.rgba(1, 1, 1, 0.08)

                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; spacing: 11

                            Rectangle {
                                Layout.preferredWidth: 36; Layout.preferredHeight: 36; radius: 18
                                color: "#8E5CD9"
                                Image { anchors.centerIn: parent; source: devView.iconBase + "cc-phone-big.svg"; width: 17; height: 17; sourceSize.width: 17; sourceSize.height: 17; smooth: true }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true; spacing: 1
                                Text { text: modelData.title; color: "#F7F6FC"; font.family: "Adwaita Sans"; font.pixelSize: 13; font.weight: Font.DemiBold; elide: Text.ElideRight; Layout.fillWidth: true }
                                Text { text: modelData.protocols + " over USB"; color: "#D2B8FF"; font.family: "Adwaita Sans"; font.pixelSize: 11; elide: Text.ElideRight; Layout.fillWidth: true }
                            }

                            Rectangle {
                                visible: modelData.mtp
                                Layout.preferredHeight: 28; Layout.preferredWidth: pfLbl.implicitWidth + 20; radius: 14
                                color: pfMa.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.11)
                                Text { id: pfLbl; anchors.centerIn: parent; text: "Files"; color: "#F7F6FC"; font.family: "Adwaita Sans"; font.pixelSize: 11; font.weight: Font.Medium }
                                MouseArea {
                                    id: pfMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: devView.openSettings("nohup kioclient exec mtp:/ >/dev/null 2>&1 &")
                                }
                            }

                            Rectangle {
                                visible: !modelData.mtp && modelData.ptp
                                Layout.preferredHeight: 28; Layout.preferredWidth: pcLbl.implicitWidth + 20; radius: 14
                                color: pcMa.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.11)
                                Text { id: pcLbl; anchors.centerIn: parent; text: "Photos"; color: "#F7F6FC"; font.family: "Adwaita Sans"; font.pixelSize: 11; font.weight: Font.Medium }
                                MouseArea {
                                    id: pcMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: devView.openSettings("nohup kioclient exec camera:/ >/dev/null 2>&1 &")
                                }
                            }
                        }
                    }
                }
            }

            // === STORAGE & DRIVES ===
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true; Layout.leftMargin: 4; Layout.rightMargin: 4
                    Text { text: "Storage & drives"; color: "#9D99B5"; font.family: "Adwaita Sans"; font.pixelSize: 12; font.weight: Font.Medium; Layout.fillWidth: true }
                    Text {
                        text: devView.showInternalStorage ? "Hide internal" : "Show internal"
                        color: "#D2B8FF"; font.family: "Adwaita Sans"; font.pixelSize: 11; font.weight: Font.Medium
                        MouseArea { anchors.fill: parent; anchors.margins: -5; cursorShape: Qt.PointingHandCursor; onClicked: devView.showInternalStorage = !devView.showInternalStorage }
                    }
                }

                Rectangle {
                    visible: devView.visibleStorage.length === 0
                    Layout.fillWidth: true; Layout.preferredHeight: 54; radius: 16
                    color: Qt.rgba(1, 1, 1, 0.06)
                    Text { anchors.centerIn: parent; text: "No removable drives connected"; color: "#9A97B0"; font.family: "Adwaita Sans"; font.pixelSize: 12 }
                }

                Repeater {
                    model: devView.visibleStorage
                    delegate: Rectangle {
                        id: stCard
                        readonly property bool isBusy: devView.busyPath === modelData.path
                        Layout.fillWidth: true
                        implicitHeight: stCol.implicitHeight + 22
                        radius: 16
                        color: Qt.rgba(1, 1, 1, 0.08)

                        ColumnLayout {
                            id: stCol
                            anchors.fill: parent; anchors.margins: 11; spacing: 8

                            RowLayout {
                                Layout.fillWidth: true; spacing: 11

                                Rectangle {
                                    Layout.preferredWidth: 36; Layout.preferredHeight: 36; radius: 18
                                    color: modelData.mounted ? "#8E5CD9" : Qt.rgba(1, 1, 1, 0.11)
                                    Image { anchors.centerIn: parent; source: devView.iconBase + "cc-drive.svg"; width: 17; height: 17; sourceSize.width: 17; sourceSize.height: 17; smooth: true }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 1
                                    Text { text: modelData.title; color: "#F7F6FC"; font.family: "Adwaita Sans"; font.pixelSize: 13; font.weight: Font.DemiBold; elide: Text.ElideRight; Layout.fillWidth: true }
                                    Text {
                                        text: {
                                            if (stCard.isBusy) return "Working…";
                                            var bits = [];
                                            if (modelData.size_text) bits.push(modelData.size_text);
                                            if (modelData.fstype) bits.push(modelData.fstype);
                                            if (modelData.mounted && modelData.avail_text) bits.push(modelData.avail_text + " free");
                                            else if (modelData.mounted) bits.push("Mounted");
                                            else bits.push(modelData.bus);
                                            return bits.join(", ");
                                        }
                                        color: modelData.mounted ? "#D2B8FF" : "#9A97B0"
                                        font.family: "Adwaita Sans"; font.pixelSize: 11; elide: Text.ElideRight; Layout.fillWidth: true
                                    }
                                }
                            }

                            // Usage bar when mounted
                            Rectangle {
                                visible: modelData.mounted && modelData.used_pct >= 0
                                Layout.fillWidth: true; Layout.preferredHeight: 4; radius: 2
                                color: Qt.rgba(1, 1, 1, 0.10)
                                Rectangle {
                                    height: parent.height; radius: 2
                                    width: Math.max(4, parent.width * Math.max(0, Math.min(100, modelData.used_pct)) / 100)
                                    color: modelData.used_pct >= 90 ? "#F46C88" : "#ECEAF4"
                                }
                            }

                            // Actions row
                            RowLayout {
                                Layout.fillWidth: true; spacing: 6

                                Rectangle {
                                    visible: !modelData.mounted
                                    Layout.preferredHeight: 28; Layout.preferredWidth: mtLbl.implicitWidth + 22; radius: 14
                                    color: mtMa.containsMouse ? "#A374EA" : "#8E5CD9"
                                    Text { id: mtLbl; anchors.centerIn: parent; text: "Mount"; color: "#FFFFFF"; font.family: "Adwaita Sans"; font.pixelSize: 11; font.weight: Font.DemiBold }
                                    MouseArea {
                                        id: mtMa; anchors.fill: parent; enabled: !stCard.isBusy; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: devView.runAction(modelData.path, "udisksctl mount -b " + devView.shQuote(modelData.path))
                                    }
                                }

                                Rectangle {
                                    visible: modelData.mounted
                                    Layout.preferredHeight: 28; Layout.preferredWidth: opLbl.implicitWidth + 22; radius: 14
                                    color: opMa.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.11)
                                    Text { id: opLbl; anchors.centerIn: parent; text: "Open"; color: "#F7F6FC"; font.family: "Adwaita Sans"; font.pixelSize: 11; font.weight: Font.Medium }
                                    MouseArea {
                                        id: opMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: devView.openSettings("nohup kioclient exec " + devView.shQuote(modelData.mountpoint) + " >/dev/null 2>&1 &")
                                    }
                                }

                                Rectangle {
                                    visible: modelData.mounted && !modelData.system_mount
                                    Layout.preferredHeight: 28; Layout.preferredWidth: umLbl.implicitWidth + 22; radius: 14
                                    color: umMa.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.11)
                                    Text { id: umLbl; anchors.centerIn: parent; text: "Unmount"; color: "#F7F6FC"; font.family: "Adwaita Sans"; font.pixelSize: 11; font.weight: Font.Medium }
                                    MouseArea {
                                        id: umMa; anchors.fill: parent; enabled: !stCard.isBusy; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: devView.runAction(modelData.path, "udisksctl unmount -b " + devView.shQuote(modelData.path))
                                    }
                                }

                                Rectangle {
                                    visible: modelData.removable && !modelData.system_mount
                                    Layout.preferredHeight: 28; Layout.preferredWidth: ejLbl.implicitWidth + 22; radius: 14
                                    color: ejMa.containsMouse ? Qt.rgba(0.95, 0.42, 0.53, 0.28) : Qt.rgba(1, 1, 1, 0.11)
                                    Text { id: ejLbl; anchors.centerIn: parent; text: "Eject"; color: "#F7F6FC"; font.family: "Adwaita Sans"; font.pixelSize: 11; font.weight: Font.Medium }
                                    MouseArea {
                                        id: ejMa; anchors.fill: parent; enabled: !stCard.isBusy; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            var qp = devView.shQuote(modelData.path);
                                            var qd = devView.shQuote(modelData.parent_disk);
                                            if (modelData.is_rom) {
                                                devView.runAction(modelData.path, (modelData.mounted ? ("udisksctl unmount -b " + qp + " && ") : "") + "eject " + qp);
                                            } else {
                                                devView.runAction(modelData.path, (modelData.mounted ? ("udisksctl unmount -b " + qp + " && ") : "") + "udisksctl power-off -b " + qd);
                                            }
                                        }
                                    }
                                }

                                Item { Layout.fillWidth: true }

                                Text {
                                    visible: modelData.mounted
                                    text: modelData.mountpoint
                                    color: "#8E8AA6"; font.family: "Adwaita Sans"; font.pixelSize: 10
                                    elide: Text.ElideLeft; Layout.maximumWidth: 130
                                }
                            }
                        }
                    }
                }
            }

            // === WIRELESS & PAIRED (quick jumps to Bluetooth & KDE Connect) ===
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8
                Text { Layout.leftMargin: 4; text: "Wireless & paired"; color: "#9D99B5"; font.family: "Adwaita Sans"; font.pixelSize: 12; font.weight: Font.Medium }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 104
                    radius: 16
                    color: Qt.rgba(1, 1, 1, 0.08)

                    ColumnLayout {
                        anchors.fill: parent; spacing: 0

                        Item {
                            Layout.fillWidth: true; Layout.fillHeight: true
                            Rectangle { anchors.fill: parent; topLeftRadius: 16; topRightRadius: 16; color: btRowMa.containsMouse ? Qt.rgba(1, 1, 1, 0.065) : "transparent" }
                            RowLayout {
                                anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 14; spacing: 11
                                Rectangle {
                                    Layout.preferredWidth: 34; Layout.preferredHeight: 34; radius: 17
                                    color: devView.btConnected.length > 0 ? "#8E5CD9" : Qt.rgba(1, 1, 1, 0.11)
                                    Image { anchors.centerIn: parent; source: devView.iconBase + "cc-bt-light.svg"; width: 16; height: 16; sourceSize.width: 16; sourceSize.height: 16; smooth: true }
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 1
                                    Text { text: "Bluetooth devices"; color: "#F7F6FC"; font.family: "Adwaita Sans"; font.pixelSize: 13; font.weight: Font.DemiBold; elide: Text.ElideRight; Layout.fillWidth: true }
                                    Text {
                                        text: devView.btConnected.length > 0 ? (devView.btConnected.length + " connected") : "Manage paired devices"
                                        color: devView.btConnected.length > 0 ? "#D2B8FF" : "#9A97B0"
                                        font.family: "Adwaita Sans"; font.pixelSize: 11
                                        elide: Text.ElideRight; Layout.fillWidth: true
                                    }
                                }
                                Image { source: devView.iconBase + "cc-chevron.svg"; Layout.preferredWidth: 13; Layout.preferredHeight: 13; sourceSize.width: 13; sourceSize.height: 13; smooth: true; opacity: 0.55 }
                            }
                            MouseArea { id: btRowMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: devView.openSubView("bluetooth") }
                        }

                        Rectangle { Layout.fillWidth: true; Layout.leftMargin: 57; Layout.rightMargin: 12; Layout.preferredHeight: 1; color: Qt.rgba(1, 1, 1, 0.065) }

                        Item {
                            Layout.fillWidth: true; Layout.fillHeight: true
                            Rectangle { anchors.fill: parent; bottomLeftRadius: 16; bottomRightRadius: 16; color: kcRowMa.containsMouse ? Qt.rgba(1, 1, 1, 0.065) : "transparent" }
                            RowLayout {
                                anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 14; spacing: 11
                                Rectangle {
                                    Layout.preferredWidth: 34; Layout.preferredHeight: 34; radius: 17
                                    color: {
                                        for (var i = 0; i < devView.connectDevices.length; i++) if (devView.connectDevices[i].reachable) return "#8E5CD9";
                                        return Qt.rgba(1, 1, 1, 0.11);
                                    }
                                    Image { anchors.centerIn: parent; source: devView.iconBase + "cc-phone-big.svg"; width: 16; height: 16; sourceSize.width: 16; sourceSize.height: 16; smooth: true }
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 1
                                    Text { text: "KDE Connect"; color: "#F7F6FC"; font.family: "Adwaita Sans"; font.pixelSize: 13; font.weight: Font.DemiBold; elide: Text.ElideRight; Layout.fillWidth: true }
                                    Text {
                                        text: {
                                            var reach = 0;
                                            for (var i = 0; i < devView.connectDevices.length; i++) if (devView.connectDevices[i].reachable) reach++;
                                            if (reach > 0) return reach + " online";
                                            return devView.connectDevices.length > 0 ? (devView.connectDevices.length + " paired, offline") : "Pair a phone";
                                        }
                                        color: "#9A97B0"; font.family: "Adwaita Sans"; font.pixelSize: 11
                                        elide: Text.ElideRight; Layout.fillWidth: true
                                    }
                                }
                                Image { source: devView.iconBase + "cc-chevron.svg"; Layout.preferredWidth: 13; Layout.preferredHeight: 13; sourceSize.width: 13; sourceSize.height: 13; smooth: true; opacity: 0.55 }
                            }
                            MouseArea { id: kcRowMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: devView.openSubView("connect") }
                        }
                    }
                }
            }

            // === USB PERIPHERALS ===
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true; Layout.leftMargin: 4; Layout.rightMargin: 4
                    Text { text: "USB peripherals"; color: "#9D99B5"; font.family: "Adwaita Sans"; font.pixelSize: 12; font.weight: Font.Medium; Layout.fillWidth: true }
                    Text {
                        text: devView.showInternalUsb ? "Hide internal" : "Show all"
                        color: "#D2B8FF"; font.family: "Adwaita Sans"; font.pixelSize: 11; font.weight: Font.Medium
                        MouseArea { anchors.fill: parent; anchors.margins: -5; cursorShape: Qt.PointingHandCursor; onClicked: devView.showInternalUsb = !devView.showInternalUsb }
                    }
                }

                Rectangle {
                    visible: devView.visibleUsb.length === 0
                    Layout.fillWidth: true; Layout.preferredHeight: 46; radius: 16
                    color: Qt.rgba(1, 1, 1, 0.06)
                    Text { anchors.centerIn: parent; text: "No external USB devices"; color: "#9A97B0"; font.family: "Adwaita Sans"; font.pixelSize: 12 }
                }

                Rectangle {
                    visible: devView.visibleUsb.length > 0
                    Layout.fillWidth: true
                    implicitHeight: usbCol.implicitHeight
                    radius: 16
                    color: Qt.rgba(1, 1, 1, 0.068)

                    ColumnLayout {
                        id: usbCol
                        width: parent.width; spacing: 0
                        Repeater {
                            model: devView.visibleUsb
                            delegate: Item {
                                Layout.fillWidth: true; Layout.preferredHeight: 48
                                Rectangle { visible: index > 0; anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right; anchors.leftMargin: 53; anchors.rightMargin: 14; height: 1; color: Qt.rgba(1, 1, 1, 0.06) }
                                RowLayout {
                                    anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 14; spacing: 11
                                    Rectangle {
                                        Layout.preferredWidth: 30; Layout.preferredHeight: 30; radius: 15
                                        color: Qt.rgba(1, 1, 1, 0.10)
                                        Image { anchors.centerIn: parent; source: devView.iconBase + "cc-usb.svg"; width: 15; height: 15; sourceSize.width: 15; sourceSize.height: 15; smooth: true }
                                    }
                                    Text { text: modelData.title; color: "#ECEAF5"; font.family: "Adwaita Sans"; font.pixelSize: 12; font.weight: Font.Medium; elide: Text.ElideRight; Layout.fillWidth: true }
                                    Text { text: modelData.id; color: "#8E8AA6"; font.family: "Adwaita Mono"; font.pixelSize: 10 }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Native KDE management shortcuts
    GridLayout {
        Layout.fillWidth: true
        columns: 4
        columnSpacing: 6
        Repeater {
            model: [
                {"label": "Auto-mount", "cmd": "nohup kcmshell6 kcm_device_automounter >/dev/null 2>&1 &"},
                {"label": "Thunderbolt", "cmd": "nohup kcmshell6 kcm_bolt >/dev/null 2>&1 &"},
                {"label": "Disks", "cmd": "nohup kcmshell6 kcm_disks >/dev/null 2>&1 &"},
                {"label": "USB Info", "cmd": "nohup kcmshell6 kcm_usb >/dev/null 2>&1 &"}
            ]
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredWidth: 0
                Layout.preferredHeight: 34
                radius: 17
                color: kcmMa.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.08)
                Text { anchors.centerIn: parent; text: modelData.label; color: "#ECEAF5"; font.family: "Adwaita Sans"; font.pixelSize: 11; font.weight: Font.Medium; elide: Text.ElideRight }
                MouseArea {
                    id: kcmMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: devView.openSettings(modelData.cmd)
                }
            }
        }
    }
}
