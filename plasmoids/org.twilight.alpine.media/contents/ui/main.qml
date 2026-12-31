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

    property string mediaStatus: "Stopped"
    property string mediaTitle: "Nothing Playing"
    property string mediaArtist: "Start Music or Spotify"
    property string mediaArt: ""
    property int mediaPos: 0
    property int mediaLen: 1
    property string mediaPosStr: "0:00"
    property string mediaLenStr: "0:00"
    property bool mediaShuffle: false
    property string mediaLoop: "None"

    readonly property string pollCmd: "python3 " + Qt.resolvedUrl("../scripts/media_data.py").toString().replace("file://", "")
    readonly property string iconBase: "file://" + Qt.resolvedUrl("../icons/").toString().replace("file://", "")

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: {
            if (root.mediaStatus === "Playing" && root.mediaPos < root.mediaLen) {
                root.mediaPos += 1;
                var m = Math.floor(root.mediaPos / 60);
                var s = root.mediaPos % 60;
                root.mediaPosStr = m + ":" + (s < 10 ? "0" : "") + s;
            }
        }
    }

    Plasma5Support.DataSource {
        id: dataSource
        engine: "executable"
        connectedSources: [root.pollCmd]
        interval: 4000
        onNewData: function(src, data) {
            if (!data || !data.stdout) return;
            try {
                var d = JSON.parse(data.stdout.trim());
                root.mediaStatus = d.status;
                root.mediaTitle = d.title;
                root.mediaArtist = d.artist;
                root.mediaArt = d.art;
                root.mediaPos = d.pos;
                root.mediaLen = d.len;
                root.mediaPosStr = d.pos_str;
                root.mediaLenStr = d.len_str;
            } catch (e) {}
        }
    }

    Plasma5Support.DataSource {
        id: actionExec
        engine: "executable"
        onNewData: function(src, data) { disconnectSource(src); }
    }

    function runCmd(c) { actionExec.connectSource(c); }

    fullRepresentation: Item {
        Layout.minimumWidth: 272
        Layout.minimumHeight: 64
        Layout.preferredWidth: 352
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

        HoverHandler { id: cardHover }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 4
            anchors.rightMargin: 4
            spacing: 14

            Rectangle {
                Layout.preferredWidth: 56
                Layout.preferredHeight: 56
                Layout.alignment: Qt.AlignVCenter
                radius: 13
                clip: true
                color: Qt.rgba(0.11, 0.09, 0.21, 0.84)
                border.width: 1
                border.color: Qt.rgba(0.94, 0.91, 1.0, 0.26)

                Image {
                    anchors.fill: parent
                    source: root.mediaArt
                    fillMode: Image.PreserveAspectCrop
                    visible: root.mediaArt !== ""
                    smooth: true
                }
                Text {
                    anchors.centerIn: parent
                    text: "♪"
                    color: "#DFC7FF"
                    font.pixelSize: 24
                    visible: root.mediaArt === ""
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 4

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1

                        Text {
                            text: root.mediaTitle
                            color: "#FFFFFF"
                            font.family: "Adwaita Sans"
                            font.pixelSize: 15
                            font.weight: Font.DemiBold
                            style: Text.Raised
                            styleColor: Qt.rgba(0.02, 0.01, 0.06, 0.78)
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                        Text {
                            text: root.mediaArtist
                            color: "#EAE5F8"
                            font.family: "Adwaita Sans"
                            font.pixelSize: 12
                            style: Text.Raised
                            styleColor: Qt.rgba(0.02, 0.01, 0.06, 0.75)
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                    }

                    Row {
                        spacing: 12
                        Layout.alignment: Qt.AlignVCenter

                        Image {
                            source: root.iconBase + "m-prev.svg"
                            width: 15; height: 15; sourceSize.width: 15; sourceSize.height: 15; smooth: true
                            anchors.verticalCenter: parent.verticalCenter
                            opacity: prevM.containsMouse ? 1.0 : 0.88
                            MouseArea { id: prevM; anchors.fill: parent; anchors.margins: -6; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.runCmd("playerctl previous") }
                        }

                        Image {
                            source: root.iconBase + (root.mediaStatus === "Playing" ? "m-pause.svg" : "m-play.svg")
                            width: 18; height: 18; sourceSize.width: 18; sourceSize.height: 18; smooth: true
                            anchors.verticalCenter: parent.verticalCenter
                            opacity: 1.0
                            MouseArea {
                                id: playM; anchors.fill: parent; anchors.margins: -6; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.mediaStatus = (root.mediaStatus === "Playing") ? "Paused" : "Playing";
                                    root.runCmd("playerctl play-pause");
                                }
                            }
                        }

                        Image {
                            source: root.iconBase + "m-next.svg"
                            width: 15; height: 15; sourceSize.width: 15; sourceSize.height: 15; smooth: true
                            anchors.verticalCenter: parent.verticalCenter
                            opacity: nextM.containsMouse ? 1.0 : 0.88
                            MouseArea { id: nextM; anchors.fill: parent; anchors.margins: -6; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.runCmd("playerctl next") }
                        }
                    }
                }

                Item {
                    Layout.fillWidth: true
                    Layout.topMargin: 2
                    height: 10

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        height: seekMa.containsMouse ? 5 : 3
                        radius: 2
                        color: Qt.rgba(0.95, 0.92, 1.0, 0.28)
                        Behavior on height { NumberAnimation { duration: 120 } }

                        Rectangle {
                            width: Math.max(5, parent.width * Math.min(1, root.mediaPos / Math.max(1, root.mediaLen)))
                            height: parent.height
                            radius: 2
                            color: "#CFA0FF"
                        }
                    }

                    MouseArea {
                        id: seekMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: function(m) {
                            if (root.mediaLen > 1) {
                                var ratio = Math.max(0, Math.min(1, m.x / width));
                                var sec = Math.round(ratio * root.mediaLen);
                                root.mediaPos = sec;
                                root.runCmd("playerctl position " + sec);
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true

                    Text { text: root.mediaPosStr; color: "#ECE8F9"; font.family: "Adwaita Mono"; font.pixelSize: 11; style: Text.Raised; styleColor: Qt.rgba(0.02, 0.01, 0.06, 0.72) }
                    Item { Layout.fillWidth: true }
                    Text { text: root.mediaLenStr; color: "#ECE8F9"; font.family: "Adwaita Mono"; font.pixelSize: 11; style: Text.Raised; styleColor: Qt.rgba(0.02, 0.01, 0.06, 0.72) }
                }
            }
        }
    }
}
