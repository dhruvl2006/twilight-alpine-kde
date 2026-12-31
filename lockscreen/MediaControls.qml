import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.private.mpris as Mpris

Item {
    id: mediaRoot
    visible: instantiator.count > 0
    implicitHeight: 54
    implicitWidth: 332

    Repeater {
        id: instantiator
        model: Mpris.MultiplexerModel {}

        RowLayout {
            anchors.fill: parent
            spacing: 12
            enabled: model.canControl

            Rectangle {
                Layout.preferredWidth: 46
                Layout.preferredHeight: 46
                Layout.alignment: Qt.AlignVCenter
                radius: 11
                clip: true
                color: Qt.rgba(0.11, 0.09, 0.21, 0.82)
                border.width: 1
                border.color: Qt.rgba(0.94, 0.91, 1.0, 0.22)

                Image {
                    id: albumArt
                    anchors.fill: parent
                    visible: status === Image.Ready
                    asynchronous: true
                    fillMode: Image.PreserveAspectCrop
                    source: model.artUrl
                    sourceSize.height: 92
                }
                Text {
                    anchors.centerIn: parent
                    visible: albumArt.status !== Image.Ready
                    text: "♪"
                    color: "#DFC7FF"
                    font.pixelSize: 20
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 1

                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    color: "#FFFFFF"
                    font.family: "Adwaita Sans"
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    style: Text.Raised
                    styleColor: Qt.rgba(0.02, 0.01, 0.06, 0.72)
                    text: {
                        var t = model.track || "";
                        for (const s of [" | YouTube Music", " - YouTube Music", " | Spotify", " - Spotify"]) {
                            if (t.endsWith(s)) return t.slice(0, t.length - s.length).trim();
                        }
                        return t.length > 0 ? t : "Now Playing";
                    }
                }

                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    color: "#DDD8F0"
                    font.family: "Adwaita Sans"
                    font.pixelSize: 11
                    style: Text.Raised
                    styleColor: Qt.rgba(0.02, 0.01, 0.06, 0.72)
                    text: model.artist || model.identity || (model.playbackStatus === Mpris.PlaybackStatus.Playing ? "Playing" : "Paused")
                }
            }

            Row {
                spacing: 8
                Layout.alignment: Qt.AlignVCenter

                Kirigami.Icon {
                    source: "media-skip-backward-symbolic"
                    width: 16; height: 16
                    color: "#F0ECFC"
                    opacity: model.canGoPrevious ? (prevMa.containsMouse ? 1.0 : 0.80) : 0.35
                    enabled: model.canGoPrevious
                    MouseArea {
                        id: prevMa; anchors.fill: parent; anchors.margins: -5; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        enabled: model.canGoPrevious
                        onClicked: { fadeoutTimer.running = false; model.container.Previous(); }
                    }
                }

                Kirigami.Icon {
                    source: model.playbackStatus === Mpris.PlaybackStatus.Playing ? "media-playback-pause-symbolic" : "media-playback-start-symbolic"
                    width: 20; height: 20
                    color: "#FFFFFF"
                    MouseArea {
                        anchors.fill: parent; anchors.margins: -5; cursorShape: Qt.PointingHandCursor
                        onClicked: { fadeoutTimer.running = false; model.container.PlayPause(); }
                    }
                }

                Kirigami.Icon {
                    source: "media-skip-forward-symbolic"
                    width: 16; height: 16
                    color: "#F0ECFC"
                    opacity: model.canGoNext ? (nextMa.containsMouse ? 1.0 : 0.80) : 0.35
                    enabled: model.canGoNext
                    MouseArea {
                        id: nextMa; anchors.fill: parent; anchors.margins: -5; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        enabled: model.canGoNext
                        onClicked: { fadeoutTimer.running = false; model.container.Next(); }
                    }
                }
            }
        }
    }
}
