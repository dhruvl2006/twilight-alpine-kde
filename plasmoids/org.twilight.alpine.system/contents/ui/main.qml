import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as Plasma5Support

PlasmoidItem {
    id: root
    preferredRepresentation: fullRepresentation
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    readonly property bool isEditing: !!(Plasmoid.containment && Plasmoid.containment.corona && Plasmoid.containment.corona.editMode)

    property int cpuPct: 6
    property int ramPct: 24
    property string ramDetail: ""
    property int ssdPct: 80
    property string ssdDetail: ""

    readonly property string pollCmd: "python3 " + Qt.resolvedUrl("../scripts/system_data.py").toString().replace("file://", "")
    readonly property string iconBase: "file://" + Qt.resolvedUrl("../icons/").toString().replace("file://", "")

    Plasma5Support.DataSource {
        id: dataSource
        engine: "executable"
        connectedSources: [root.pollCmd]
        interval: 4000
        onNewData: function(src, data) {
            if (!data || !data.stdout) return;
            try {
                var d = JSON.parse(data.stdout.trim());
                root.cpuPct = d.cpu;
                root.ramPct = d.ram;
                root.ramDetail = d.ram_detail || "";
                root.ssdPct = d.ssd;
                root.ssdDetail = d.ssd_detail || "";
            } catch (e) {}
        }
    }

    Plasma5Support.DataSource {
        id: actionExec
        engine: "executable"
        onNewData: function(src, data) { disconnectSource(src); }
    }

    component StatColumn: ColumnLayout {
        property string labelText: ""
        property int pctValue: 0
        property string valueText: ""
        property string subText: ""
        property bool showSub: false

        Layout.fillWidth: true
        Layout.preferredWidth: 1
        spacing: 4

        Text {
            text: labelText
            color: "#EFEBF9"
            font.family: "Adwaita Sans"
            font.pixelSize: 11
            font.weight: Font.DemiBold
            font.letterSpacing: 2.4
            style: Text.Raised
            styleColor: Qt.rgba(0.02, 0.01, 0.06, 0.78)
        }

        Text {
            text: valueText
            color: "#FFFFFF"
            font.family: "Adwaita Sans"
            font.pixelSize: 27
            font.weight: Font.Normal
            style: Text.Raised
            styleColor: Qt.rgba(0.02, 0.01, 0.06, 0.78)
        }

        Rectangle {
            Layout.fillWidth: true
            height: 3
            radius: 2
            color: Qt.rgba(0.95, 0.92, 1.0, 0.26)

            Rectangle {
                width: Math.max(5, parent.width * Math.min(100, pctValue) / 100)
                height: parent.height
                radius: 2
                color: pctValue >= 88 ? "#F48C7A" : "#CFA0FF"
                Behavior on width { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
            }
        }

        Text {
            text: subText !== "" ? subText : " "
            color: "#ECE8F9"
            font.family: "Adwaita Mono"
            font.pixelSize: 11
            style: Text.Raised
            styleColor: Qt.rgba(0.02, 0.01, 0.06, 0.72)
            opacity: showSub && subText !== "" ? 0.95 : 0.0
            Behavior on opacity { NumberAnimation { duration: 150 } }
        }
    }

    fullRepresentation: Item {
        Layout.minimumWidth: 256
        Layout.minimumHeight: 80
        Layout.preferredWidth: 336
        Layout.preferredHeight: 80

        Rectangle {
            anchors.fill: parent
            radius: 16
            color: root.isEditing ? Qt.rgba(0.725, 0.51, 1.0, 0.06) : "transparent"
            border.width: root.isEditing ? 1 : 0
            border.color: Qt.rgba(0.725, 0.51, 1.0, 0.65)
            visible: root.isEditing

            Text {
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.margins: 8
                text: Math.round(parent.width / 16) + "×" + Math.round(parent.height / 16) + " GRID"
                color: "#CFA0FF"
                font.family: "Adwaita Mono"
                font.pixelSize: 10
            }
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 4
            anchors.rightMargin: 4
            spacing: 24

            StatColumn {
                labelText: "CPU"
                pctValue: root.cpuPct
                valueText: root.cpuPct + "%"
                subText: "Monitor"
                showSub: sysCardMa.containsMouse
            }
            StatColumn {
                labelText: "RAM"
                pctValue: root.ramPct
                valueText: root.ramPct + "%"
                subText: root.ramDetail
                showSub: sysCardMa.containsMouse
            }
            StatColumn {
                labelText: "SSD"
                pctValue: root.ssdPct
                valueText: root.ssdPct + "%"
                subText: root.ssdDetail
                showSub: sysCardMa.containsMouse
            }
        }

        MouseArea {
            id: sysCardMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: actionExec.connectSource("nohup plasma-systemmonitor >/dev/null 2>&1 &")
        }
    }
}
