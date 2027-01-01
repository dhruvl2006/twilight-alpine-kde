import QtQuick
import QtQuick.Layouts
import org.kde.plasma.networkmanagement as PlasmaNM

ColumnLayout {
    id: netView
    property string iconBase: ""
    property bool wifiOn: true
    property string wifiSsid: "Connected"
    property var pendingNetwork: null
    property string errorMsg: ""
    property bool showPassword: false

    signal backRequested()
    signal openSettings(string cmd)
    signal wifiStateChanged(bool enabled)

    PlasmaNM.Handler { id: nmHandler }
    PlasmaNM.EnabledConnections {
        id: nmEnabled
        onWirelessEnabledChanged: netView.wifiStateChanged(nmEnabled.wirelessEnabled)
    }
    PlasmaNM.NetworkModel { id: netModel }
    PlasmaNM.AppletProxyModel { id: proxyModel; sourceModel: netModel }

    readonly property bool airplaneActive: !nmEnabled.networkingEnabled || (!nmEnabled.wirelessEnabled && (!nmEnabled.wwanHwEnabled || !nmEnabled.wwanEnabled))

    Connections {
        target: nmHandler
        function onConnectionActivationFailed(path, msg) {
            netView.errorMsg = msg || "Could not connect to network";
        }
    }

    function needsPassword(secType, uuid, type) {
        if (uuid && uuid !== "") return false;
        if (type !== PlasmaNM.Enums.Wireless) return false;
        return secType !== PlasmaNM.Enums.NoneSecurity && secType !== PlasmaNM.Enums.UnknownSecurity;
    }

    function typeLabel(type) {
        if (type === PlasmaNM.Enums.Wired) return "Ethernet";
        if (type === PlasmaNM.Enums.Vpn) return "VPN";
        if (type === PlasmaNM.Enums.Bluetooth) return "Bluetooth";
        return "Wi-Fi";
    }

    spacing: 14

    SubHeader {
        iconBase: netView.iconBase
        titleText: "Networks"
        subtitleText: nmHandler.scanning ? "Scanning nearby networks…" : (nmEnabled.wirelessEnabled ? (netView.wifiSsid || "Wi-Fi on") : (netView.airplaneActive ? "Airplane mode" : "Wi-Fi off"))
        extraRightIcon: "cc-refresh.svg"
        extraRightActive: nmHandler.scanning
        rightIcon: "cc-gear.svg"
        onBackClicked: netView.backRequested()
        onExtraRightClicked: nmHandler.requestScan()
        onRightClicked: netView.openSettings("nohup kcmshell6 kcm_networkmanagement >/dev/null 2>&1 &")
    }

    // Unified bento toggle tiles
    RowLayout {
        Layout.fillWidth: true
        spacing: 10

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 56
            radius: 16
            color: Qt.rgba(1, 1, 1, 0.08)
            RowLayout {
                anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; spacing: 11
                Rectangle {
                    Layout.preferredWidth: 34; Layout.preferredHeight: 34; radius: 17
                    color: nmEnabled.wirelessEnabled ? "#8E5CD9" : Qt.rgba(1, 1, 1, 0.11)
                    Image { anchors.centerIn: parent; source: netView.iconBase + "cc-wifi-light.svg"; width: 17; height: 17; sourceSize.width: 17; sourceSize.height: 17; smooth: true }
                }
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 1
                    Text { text: "Wi-Fi"; color: "#F7F6FC"; font.family: "Adwaita Sans"; font.pixelSize: 13; font.weight: Font.DemiBold; elide: Text.ElideRight; Layout.fillWidth: true }
                    Text { text: nmEnabled.wirelessEnabled ? "On" : "Off"; color: "#9D99B5"; font.family: "Adwaita Sans"; font.pixelSize: 11; elide: Text.ElideRight; Layout.fillWidth: true }
                }
            }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: nmHandler.enableWireless(!nmEnabled.wirelessEnabled) }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 56
            radius: 16
            color: Qt.rgba(1, 1, 1, 0.08)
            RowLayout {
                anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; spacing: 11
                Rectangle {
                    Layout.preferredWidth: 34; Layout.preferredHeight: 34; radius: 17
                    color: netView.airplaneActive ? "#8E5CD9" : Qt.rgba(1, 1, 1, 0.11)
                    Image { anchors.centerIn: parent; source: netView.iconBase + "cc-airplane.svg"; width: 17; height: 17; sourceSize.width: 17; sourceSize.height: 17; smooth: true }
                }
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 1
                    Text { text: "Airplane"; color: "#F7F6FC"; font.family: "Adwaita Sans"; font.pixelSize: 13; font.weight: Font.DemiBold; elide: Text.ElideRight; Layout.fillWidth: true }
                    Text { text: netView.airplaneActive ? "On" : "Off"; color: "#9D99B5"; font.family: "Adwaita Sans"; font.pixelSize: 11; elide: Text.ElideRight; Layout.fillWidth: true }
                }
            }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: nmHandler.enableAirplaneMode(!netView.airplaneActive) }
        }

        Rectangle {
            visible: nmHandler.hotspotSupported
            Layout.fillWidth: true
            Layout.preferredHeight: 56
            radius: 16
            color: nmHandler.hotspotActive ? Qt.rgba(0.56, 0.36, 0.85, 0.22) : Qt.rgba(1, 1, 1, 0.08)
            ColumnLayout {
                anchors.centerIn: parent; spacing: 1
                Text { Layout.alignment: Qt.AlignHCenter; text: "Hotspot"; color: "#F7F6FC"; font.family: "Adwaita Sans"; font.pixelSize: 13; font.weight: Font.DemiBold }
                Text { Layout.alignment: Qt.AlignHCenter; text: nmHandler.hotspotActive ? "Active" : "Off"; color: "#9D99B5"; font.family: "Adwaita Sans"; font.pixelSize: 11 }
            }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: nmHandler.hotspotActive ? nmHandler.stopHotspot() : nmHandler.createHotspot() }
        }
    }

    Rectangle {
        visible: netView.errorMsg !== ""
        Layout.fillWidth: true
        implicitHeight: errRow.implicitHeight + 18
        radius: 14
        color: Qt.rgba(0.95, 0.42, 0.53, 0.16)
        RowLayout {
            id: errRow
            anchors.fill: parent; anchors.margins: 10; spacing: 10
            Text { text: netView.errorMsg; color: "#F7B0C0"; font.family: "Adwaita Sans"; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true }
            Text {
                text: "Dismiss"; color: "#F7F6FC"; font.family: "Adwaita Sans"; font.pixelSize: 12; font.weight: Font.Medium
                MouseArea { anchors.fill: parent; anchors.margins: -5; cursorShape: Qt.PointingHandCursor; onClicked: netView.errorMsg = "" }
            }
        }
    }

    // Inline password card
    Rectangle {
        visible: netView.pendingNetwork !== null
        Layout.fillWidth: true
        implicitHeight: pwCol.implicitHeight + 28
        radius: 18
        color: Qt.rgba(0.56, 0.36, 0.85, 0.16)

        ColumnLayout {
            id: pwCol
            anchors.fill: parent; anchors.margins: 14; spacing: 10
            RowLayout {
                Layout.fillWidth: true; spacing: 8
                Image { source: netView.iconBase + "cc-lock.svg"; Layout.preferredWidth: 14; Layout.preferredHeight: 14; sourceSize.width: 14; sourceSize.height: 14; smooth: true }
                Text { text: netView.pendingNetwork ? ("Join " + netView.pendingNetwork.name) : ""; color: "#F7F6FC"; font.family: "Adwaita Sans"; font.pixelSize: 13; font.weight: Font.DemiBold; elide: Text.ElideRight; Layout.fillWidth: true }
            }
            Rectangle {
                Layout.fillWidth: true; Layout.preferredHeight: 40; radius: 12
                color: Qt.rgba(0, 0, 0, 0.34)
                border.width: 1; border.color: pwInput.activeFocus ? "#8E5CD9" : Qt.rgba(1, 1, 1, 0.10)
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                    TextInput {
                        id: pwInput
                        Layout.fillWidth: true
                        color: "#F7F6FC"; font.family: "Adwaita Sans"; font.pixelSize: 13
                        echoMode: netView.showPassword ? TextInput.Normal : TextInput.Password
                        clip: true
                        onAccepted: {
                            if (netView.pendingNetwork) {
                                netView.errorMsg = "";
                                nmHandler.addAndActivateConnection(netView.pendingNetwork.devicePath, netView.pendingNetwork.specificPath, pwInput.text);
                                pwInput.text = ""; netView.pendingNetwork = null;
                            }
                        }
                    }
                    Text {
                        text: netView.showPassword ? "Hide" : "Show"; color: "#C5B8FF"; font.family: "Adwaita Sans"; font.pixelSize: 12; font.weight: Font.Medium
                        MouseArea { anchors.fill: parent; anchors.margins: -5; cursorShape: Qt.PointingHandCursor; onClicked: netView.showPassword = !netView.showPassword }
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true; spacing: 8
                Item { Layout.fillWidth: true }
                Rectangle {
                    Layout.preferredHeight: 34; Layout.preferredWidth: 76; radius: 17; color: Qt.rgba(1, 1, 1, 0.09)
                    Text { anchors.centerIn: parent; text: "Cancel"; color: "#D2CEE8"; font.family: "Adwaita Sans"; font.pixelSize: 12; font.weight: Font.Medium }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { pwInput.text = ""; netView.pendingNetwork = null; } }
                }
                Rectangle {
                    Layout.preferredHeight: 34; Layout.preferredWidth: 80; radius: 17; color: "#8E5CD9"
                    Text { anchors.centerIn: parent; text: "Join"; color: "#FFFFFF"; font.family: "Adwaita Sans"; font.pixelSize: 12; font.weight: Font.DemiBold }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (netView.pendingNetwork) {
                                netView.errorMsg = "";
                                nmHandler.addAndActivateConnection(netView.pendingNetwork.devicePath, netView.pendingNetwork.specificPath, pwInput.text);
                                pwInput.text = ""; netView.pendingNetwork = null;
                            }
                        }
                    }
                }
            }
        }
    }

    Text { Layout.leftMargin: 4; text: "Available networks"; color: "#9D99B5"; font.family: "Adwaita Sans"; font.pixelSize: 12; font.weight: Font.Medium }

    Rectangle {
        Layout.fillWidth: true
        Layout.fillHeight: true
        radius: 16
        color: Qt.rgba(1, 1, 1, 0.068)
        clip: true

        ListView {
            id: netListView
            anchors.fill: parent
            clip: true
            model: proxyModel

            delegate: Item {
                id: netRow
                readonly property bool isConnected: model.ConnectionState === PlasmaNM.Enums.Activated
                readonly property bool isConnecting: model.ConnectionState === PlasmaNM.Enums.Activating
                readonly property int sig: Number(model.Signal || 0)
                readonly property bool isSecured: model.Type === PlasmaNM.Enums.Wireless && model.SecurityType !== PlasmaNM.Enums.NoneSecurity && model.SecurityType !== PlasmaNM.Enums.UnknownSecurity

                width: ListView.view.width
                height: 56

                Rectangle {
                    visible: index > 0
                    anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
                    anchors.leftMargin: 60; anchors.rightMargin: 16; height: 1
                    color: Qt.rgba(1, 1, 1, 0.06)
                }

                Rectangle {
                    anchors.fill: parent
                    topLeftRadius: index === 0 ? 16 : 0; topRightRadius: index === 0 ? 16 : 0
                    bottomLeftRadius: index === netListView.count - 1 ? 16 : 0; bottomRightRadius: index === netListView.count - 1 ? 16 : 0
                    color: nrMa.containsMouse ? Qt.rgba(1, 1, 1, 0.07) : (netRow.isConnected ? Qt.rgba(0.56, 0.36, 0.85, 0.16) : "transparent")
                }

                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 16; spacing: 12

                    Rectangle {
                        Layout.preferredWidth: 34; Layout.preferredHeight: 34; radius: 17
                        color: netRow.isConnected ? "#8E5CD9" : Qt.rgba(1, 1, 1, 0.10)

                        Row {
                            visible: model.Type === PlasmaNM.Enums.Wireless
                            anchors.centerIn: parent
                            spacing: 2.2
                            Repeater {
                                model: 4
                                Rectangle {
                                    width: 2.6; height: 5 + index * 2.8; radius: 1.3
                                    anchors.bottom: parent.bottom
                                    property bool lit: netRow.sig >= (index * 25 + 1)
                                    color: netRow.isConnected
                                        ? (lit ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.30))
                                        : (lit ? "#E8E5F5" : Qt.rgba(1, 1, 1, 0.18))
                                }
                            }
                        }

                        Image {
                            visible: model.Type !== PlasmaNM.Enums.Wireless
                            anchors.centerIn: parent
                            source: netView.iconBase + "cc-wifi-light.svg"
                            width: 16; height: 16; sourceSize.width: 16; sourceSize.height: 16; smooth: true
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 1
                        Text {
                            text: model.ItemUniqueName || model.Ssid || "Network"
                            color: "#F7F6FC"
                            font.family: "Adwaita Sans"; font.pixelSize: 13
                            font.weight: netRow.isConnected ? Font.DemiBold : Font.Medium
                            elide: Text.ElideRight; Layout.fillWidth: true
                        }
                        Text {
                            text: {
                                if (netRow.isConnected) return model.Type === PlasmaNM.Enums.Wireless ? ("Connected, " + netRow.sig + "%") : "Connected";
                                if (netRow.isConnecting) return "Connecting…";
                                if (model.Type === PlasmaNM.Enums.Wireless) return netRow.sig + "%" + (model.Uuid ? ", saved" : "");
                                return netView.typeLabel(model.Type);
                            }
                            color: netRow.isConnected ? "#C5B8FF" : "#9692AD"
                            font.family: "Adwaita Sans"; font.pixelSize: 11
                        }
                    }

                    Image {
                        visible: netRow.isSecured && !netRow.isConnected
                        source: netView.iconBase + "cc-lock.svg"
                        Layout.preferredWidth: 13; Layout.preferredHeight: 13; sourceSize.width: 13; sourceSize.height: 13; smooth: true
                        opacity: 0.65
                    }

                    Image {
                        visible: netRow.isConnected
                        source: netView.iconBase + "cc-check.svg"
                        Layout.preferredWidth: 15; Layout.preferredHeight: 15; sourceSize.width: 15; sourceSize.height: 15; smooth: true
                    }
                }

                MouseArea {
                    id: nrMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        netView.errorMsg = "";
                        if (netRow.isConnected) {
                            nmHandler.deactivateConnection(model.ConnectionPath, model.DevicePath);
                        } else if (netView.needsPassword(model.SecurityType, model.Uuid, model.Type)) {
                            netView.pendingNetwork = {
                                "name": model.ItemUniqueName || model.Ssid || "Wi-Fi",
                                "devicePath": model.DevicePath,
                                "specificPath": model.SpecificPath
                            };
                            pwInput.text = "";
                            pwInput.forceActiveFocus();
                        } else if (model.Uuid && model.Uuid !== "") {
                            nmHandler.activateConnection(model.ConnectionPath, model.DevicePath, model.SpecificPath);
                        } else {
                            nmHandler.addAndActivateConnection(model.DevicePath, model.SpecificPath);
                        }
                    }
                }
            }
        }
    }
}
