import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore

PlasmoidItem {
    id: root
    preferredRepresentation: fullRepresentation
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    readonly property bool isEditing: !!(Plasmoid.containment && Plasmoid.containment.corona && Plasmoid.containment.corona.editMode)

    property bool use12h: false
    property string timeStr: Qt.formatDateTime(new Date(), "HH:mm")
    property string secStr: Qt.formatDateTime(new Date(), ":ss")
    property string ampmStr: Qt.formatDateTime(new Date(), "AP")
    property string fullDateStr: Qt.formatDateTime(new Date(), "dddd  ·  MMMM d").toUpperCase()

    function refreshClock() {
        var now = new Date();
        root.timeStr = Qt.formatDateTime(now, root.use12h ? "hh:mm" : "HH:mm");
        root.secStr = Qt.formatDateTime(now, ":ss");
        root.ampmStr = Qt.formatDateTime(now, "AP");
        root.fullDateStr = Qt.formatDateTime(now, "dddd  ·  MMMM d").toUpperCase();
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: root.refreshClock()
    }

    fullRepresentation: Item {
        Layout.minimumWidth: 384
        Layout.minimumHeight: 144
        Layout.preferredWidth: 736
        Layout.preferredHeight: 192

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

        Column {
            id: clockCol
            anchors.centerIn: parent
            spacing: 4

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.fullDateStr
                color: Qt.rgba(0.96, 0.95, 1.0, 0.94)
                font.family: "Adwaita Sans"
                font.pixelSize: 14
                font.weight: Font.DemiBold
                font.letterSpacing: 4
                style: Text.Raised
                styleColor: Qt.rgba(0.02, 0.01, 0.06, 0.60)
            }

            Item {
                anchors.horizontalCenter: parent.horizontalCenter
                width: clockMain.implicitWidth
                height: clockMain.implicitHeight

                Text {
                    x: 0
                    y: 2
                    text: root.timeStr
                    color: Qt.rgba(0.02, 0.01, 0.06, 0.52)
                    font.family: "Noto Serif Display"
                    font.pixelSize: 128
                    font.weight: Font.Light
                    font.letterSpacing: 2
                }

                Text {
                    id: clockMain
                    text: root.timeStr
                    color: "#F8F6FE"
                    font.family: "Noto Serif Display"
                    font.pixelSize: 128
                    font.weight: Font.Light
                    font.letterSpacing: 2
                }

                Text {
                    visible: root.use12h && !clkMa.containsMouse
                    anchors.left: clockMain.right
                    anchors.leftMargin: 12
                    anchors.bottom: clockMain.bottom
                    anchors.bottomMargin: 28
                    text: root.ampmStr
                    color: Qt.rgba(0.86, 0.82, 0.98, 0.72)
                    font.family: "Adwaita Sans"
                    font.pixelSize: 16
                    font.weight: Font.Medium
                    font.letterSpacing: 1
                }

                Text {
                    visible: clkMa.containsMouse
                    anchors.left: clockMain.right
                    anchors.leftMargin: 12
                    anchors.bottom: clockMain.bottom
                    anchors.bottomMargin: 28
                    text: root.secStr
                    color: "#C9A6FF"
                    font.family: "Adwaita Mono"
                    font.pixelSize: 20
                }
            }
        }

        MouseArea {
            id: clkMa
            anchors.fill: clockCol
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: { root.use12h = !root.use12h; root.refreshClock(); }
        }
    }
}
