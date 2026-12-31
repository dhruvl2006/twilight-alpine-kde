import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore

PlasmoidItem {
    id: root
    preferredRepresentation: fullRepresentation
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    readonly property bool isEditing: !!(Plasmoid.containment && Plasmoid.containment.corona && Plasmoid.containment.corona.editMode)

    property string greetingText: "Good afternoon"
    property int lineIndex: 0
    readonly property var quietLines: [
        "build quietly, ship cleanly",
        "less noise, deeper focus",
        "one thing at a time",
        "make something worth keeping",
        "stillness before momentum"
    ]

    function refreshGreeting() {
        var h = new Date().getHours();
        if (h >= 5 && h < 12) root.greetingText = "Good morning";
        else if (h >= 12 && h < 17) root.greetingText = "Good afternoon";
        else if (h >= 17 && h < 22) root.greetingText = "Good evening";
        else root.greetingText = "Quiet hours";
    }

    Component.onCompleted: refreshGreeting()

    Timer {
        interval: 60000
        running: true
        repeat: true
        onTriggered: root.refreshGreeting()
    }

    fullRepresentation: Item {
        Layout.minimumWidth: 384
        Layout.minimumHeight: 80
        Layout.preferredWidth: 704
        Layout.preferredHeight: 96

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

        ColumnLayout {
            anchors.centerIn: parent
            spacing: 10

            Text {
                Layout.alignment: Qt.AlignHCenter
                text: root.greetingText
                color: "#FFFFFF"
                font.family: "Adwaita Sans"
                font.pixelSize: 24
                font.weight: Font.Normal
                font.letterSpacing: 1.4
                style: Text.Raised
                styleColor: Qt.rgba(0.02, 0.01, 0.06, 0.62)
            }

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                width: 44
                height: 1
                color: Qt.rgba(0.84, 0.72, 1.0, 0.76)
            }

            Text {
                id: subText
                Layout.alignment: Qt.AlignHCenter
                text: root.quietLines[root.lineIndex]
                color: subMa.containsMouse ? "#FFFFFF" : Qt.rgba(0.96, 0.94, 1.0, 0.92)
                font.family: "Adwaita Sans"
                font.pixelSize: 13
                font.weight: Font.Medium
                font.letterSpacing: 2.2
                style: Text.Raised
                styleColor: Qt.rgba(0.02, 0.01, 0.06, 0.62)
                Behavior on color { ColorAnimation { duration: 180 } }

                MouseArea {
                    id: subMa
                    anchors.fill: parent
                    anchors.margins: -6
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.lineIndex = (root.lineIndex + 1) % root.quietLines.length
                }
            }
        }
    }
}
