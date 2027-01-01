import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import org.kde.kirigami as Kirigami
import org.kde.plasma.private.mpris as Mpris

// Ambient album-art glass music card matching the Control Centre and desktop widget.
// Uses Mpris2Model directly for instant artwork, seeking, equalizer, and multi-player switching.
Item {
    id: mediaRoot

    Mpris.Mpris2Model { id: mprisModel }

    readonly property var curPlayer: mprisModel.currentPlayer
    readonly property bool hasPlayer: curPlayer !== null
    readonly property bool isPlaying: !!(curPlayer && curPlayer.playbackStatus === Mpris.PlaybackStatus.Playing)
    readonly property string artUrl: (curPlayer && curPlayer.artUrl) ? String(curPlayer.artUrl) : ""
    readonly property string rawTitle: (curPlayer && curPlayer.track) ? String(curPlayer.track).trim() : ""
    readonly property string rawArtist: (curPlayer && curPlayer.artist) ? String(curPlayer.artist).trim() : ""

    readonly property string mediaTitle: {
        if (!hasPlayer || rawTitle === "") return "Now playing";
        var t = rawTitle;
        var suffixes = [" | YouTube Music", " - YouTube Music", " | Spotify", " - Spotify"];
        for (var i = 0; i < suffixes.length; i++) {
            if (t.endsWith(suffixes[i])) return t.slice(0, -suffixes[i].length).trim();
        }
        return t;
    }

    readonly property string mediaArtist: {
        if (!hasPlayer) return "";
        if (rawArtist !== "") return rawArtist;
        if (curPlayer && curPlayer.album && String(curPlayer.album).trim() !== "") return String(curPlayer.album).trim();
        if (curPlayer && curPlayer.identity) return String(curPlayer.identity);
        return isPlaying ? "Playing" : "Paused";
    }

    readonly property real lengthUs: (curPlayer && curPlayer.length > 0 && isFinite(Number(curPlayer.length))) ? Number(curPlayer.length) : 0
    readonly property bool canSeek: !!(curPlayer && curPlayer.canSeek && lengthUs > 0)

    property real localPosUs: 0
    property bool scrubbing: false
    property real scrubRatio: 0
    property real wavePhase: 0
    property int realPlayerCount: 0
    readonly property bool hasMultiplePlayers: realPlayerCount > 1
    readonly property int currentModelIndex: Number(mprisModel.currentIndex)
    readonly property real progress: scrubbing ? scrubRatio : (lengthUs > 0 ? Math.max(0, Math.min(1, localPosUs / lengthUs)) : 0)

    visible: hasPlayer
    implicitHeight: 88
    implicitWidth: 348

    function keepUiAwake() {
        try {
            if (typeof fadeoutTimer !== "undefined" && fadeoutTimer) {
                fadeoutTimer.running = false;
            }
        } catch (e) {}
    }

    function fmtTime(us) {
        if (!us || us < 0) return "0:00";
        var total = Math.floor(us / 1000000);
        var m = Math.floor(total / 60);
        var s = total % 60;
        return m + ":" + (s < 10 ? "0" : "") + s;
    }

    function syncPosition() {
        if (mediaRoot.curPlayer && mediaRoot.curPlayer.position !== undefined) {
            mediaRoot.localPosUs = Math.max(0, Number(mediaRoot.curPlayer.position));
        } else {
            mediaRoot.localPosUs = 0;
        }
    }

    onCurPlayerChanged: {
        syncPosition();
        if (curPlayer) curPlayer.updatePosition();
    }

    Connections {
        target: mediaRoot.curPlayer
        function onPositionChanged() { if (!mediaRoot.scrubbing) mediaRoot.syncPosition(); }
        function onTrackChanged() { mediaRoot.localPosUs = 0; if (mediaRoot.curPlayer) mediaRoot.curPlayer.updatePosition(); }
    }

    Timer {
        interval: 1000
        repeat: true
        running: mediaRoot.visible && mediaRoot.isPlaying && !mediaRoot.scrubbing
        onTriggered: {
            if (mediaRoot.lengthUs > 0) {
                mediaRoot.localPosUs = Math.min(mediaRoot.lengthUs, mediaRoot.localPosUs + 1000000);
            }
            if (mediaRoot.curPlayer) mediaRoot.curPlayer.updatePosition();
        }
    }

    Timer {
        interval: 130
        repeat: true
        running: mediaRoot.visible && mediaRoot.isPlaying
        onTriggered: mediaRoot.wavePhase = (mediaRoot.wavePhase + 0.52) % (Math.PI * 2)
    }

    // Reactive player-list tracker driving multi-player switcher dots
    Item {
        visible: false
        Repeater {
            id: playerTracker
            model: mprisModel
            onCountChanged: Qt.callLater(mediaRoot.recountPlayers)
            onItemAdded: Qt.callLater(mediaRoot.recountPlayers)
            onItemRemoved: Qt.callLater(mediaRoot.recountPlayers)
            delegate: Item {
                readonly property bool isMux: !!model.isMultiplexer
                readonly property string ident: String(model.identity || "").trim() || "Player"
                objectName: isMux ? "mux" : ("player:" + ident)
            }
        }
    }

    function recountPlayers() {
        var n = 0;
        for (var i = 0; i < playerTracker.count; i++) {
            var it = playerTracker.itemAt(i);
            if (it && it.objectName !== "mux") n++;
        }
        mediaRoot.realPlayerCount = n;
    }

    function activeDotIndex() {
        var dotIdx = 0;
        var cur = mediaRoot.currentModelIndex;
        var activeTag = (mediaRoot.curPlayer && mediaRoot.curPlayer.identity) ? ("player:" + String(mediaRoot.curPlayer.identity)) : "";
        var curItem = (cur >= 0 && cur < playerTracker.count) ? playerTracker.itemAt(cur) : null;
        var isAuto = curItem && curItem.objectName === "mux";
        for (var i = 0; i < playerTracker.count; i++) {
            var it = playerTracker.itemAt(i);
            if (!it || it.objectName === "mux") continue;
            if (!isAuto && i === cur) return dotIdx;
            if (isAuto && activeTag !== "" && it.objectName === activeTag) return dotIdx;
            dotIdx++;
        }
        return 0;
    }

    function cycleNextPlayer() {
        if (!mediaRoot.hasMultiplePlayers || playerTracker.count === 0) return;
        mediaRoot.keepUiAwake();
        var cur = mediaRoot.currentModelIndex;
        for (var step = 1; step <= playerTracker.count; step++) {
            var cand = (cur + step) % playerTracker.count;
            var it = playerTracker.itemAt(cand);
            if (it && it.objectName !== "mux") {
                mprisModel.currentIndex = cand;
                return;
            }
        }
    }

    // Smooth rounded mask for uniform ambient artwork wash
    Rectangle {
        id: cardMask
        anchors.fill: parent
        radius: 16
        visible: false
        layer.enabled: true
        color: "#FFFFFF"
    }

    // Borderless frosted glass fallback base
    Rectangle {
        anchors.fill: parent
        radius: 16
        color: Qt.rgba(0.08, 0.075, 0.14, 0.56)
    }

    // Low-res artwork source feeding a smooth, uniform ambient tint
    Image {
        id: bgArt
        anchors.fill: parent
        visible: false
        source: mediaRoot.artUrl
        sourceSize.width: 12
        sourceSize.height: 12
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        smooth: true
    }

    MultiEffect {
        anchors.fill: parent
        visible: mediaRoot.artUrl !== ""
        source: bgArt
        autoPaddingEnabled: false
        blurEnabled: true
        blur: 1.0
        blurMax: 48
        saturation: 0.30
        brightness: -0.22
        maskEnabled: true
        maskSource: cardMask
        opacity: (bgArt.status === Image.Ready) ? (mediaRoot.isPlaying ? 0.85 : 0.54) : 0.0
        Behavior on opacity { NumberAnimation { duration: 360 } }
    }

    // Soft scrim keeping text and transport controls crisp over any cover
    Rectangle {
        anchors.fill: parent
        radius: 16
        color: (bgArt.status === Image.Ready && mediaRoot.artUrl !== "")
            ? Qt.rgba(0.06, 0.055, 0.11, 0.52)
            : "transparent"
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 11
        anchors.rightMargin: 11
        anchors.topMargin: 10
        anchors.bottomMargin: 9
        spacing: 7

        RowLayout {
            Layout.fillWidth: true
            spacing: 11
            enabled: !!(mediaRoot.curPlayer && mediaRoot.curPlayer.canControl)

            // Truly rounded 46x46 album cover (scales gently when paused)
            Item {
                Layout.preferredWidth: 46
                Layout.preferredHeight: 46
                Layout.alignment: Qt.AlignVCenter
                scale: mediaRoot.isPlaying ? 1.0 : 0.92
                Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

                Rectangle {
                    id: artMask
                    anchors.fill: parent
                    radius: 10
                    visible: false
                    layer.enabled: true
                    color: "#FFFFFF"
                }

                Rectangle {
                    visible: thumbArt.status !== Image.Ready || mediaRoot.artUrl === ""
                    anchors.fill: parent
                    radius: 10
                    color: Qt.rgba(1, 1, 1, 0.12)
                    Text {
                        anchors.centerIn: parent
                        text: "♪"
                        color: "#ECEAF4"
                        font.pixelSize: 20
                    }
                }

                Image {
                    id: thumbArt
                    anchors.fill: parent
                    visible: false
                    source: mediaRoot.artUrl
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    smooth: true
                }

                MultiEffect {
                    anchors.fill: parent
                    visible: thumbArt.status === Image.Ready && mediaRoot.artUrl !== ""
                    source: thumbArt
                    maskEnabled: true
                    maskSource: artMask
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 2

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        color: "#FFFFFF"
                        font.family: "Adwaita Sans"
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        style: Text.Raised
                        styleColor: Qt.rgba(0.02, 0.01, 0.06, 0.70)
                        text: mediaRoot.mediaTitle
                    }

                    // Minimal 4-bar equalizer (moves only while playing)
                    Row {
                        spacing: 2
                        Layout.alignment: Qt.AlignVCenter
                        Repeater {
                            model: 4
                            Rectangle {
                                width: 2
                                radius: 1
                                height: mediaRoot.isPlaying
                                    ? Math.round(4 + 7 * Math.abs(Math.sin(mediaRoot.wavePhase + index * 1.15)))
                                    : 3
                                anchors.verticalCenter: parent.verticalCenter
                                color: mediaRoot.isPlaying ? "#ECEAF4" : Qt.rgba(1, 1, 1, 0.38)
                                Behavior on height { NumberAnimation { duration: 110; easing.type: Easing.InOutQuad } }
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        color: Qt.rgba(0.93, 0.92, 0.98, 0.76)
                        font.family: "Adwaita Sans"
                        font.pixelSize: 11
                        style: Text.Raised
                        styleColor: Qt.rgba(0.02, 0.01, 0.06, 0.68)
                        text: mediaRoot.mediaArtist
                    }

                    // Quiet multi-player dot switcher (only when 2+ players exist)
                    Item {
                        visible: mediaRoot.hasMultiplePlayers
                        Layout.preferredWidth: dotsRow.implicitWidth + 8
                        Layout.preferredHeight: 14
                        Rectangle {
                            anchors.fill: parent; radius: 7
                            color: dotsMa.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.10)
                        }
                        Row {
                            id: dotsRow
                            anchors.centerIn: parent
                            spacing: 3
                            Repeater {
                                model: mediaRoot.realPlayerCount
                                Rectangle {
                                    readonly property bool isSel: index === mediaRoot.activeDotIndex()
                                    width: isSel ? 8 : 3.5
                                    height: 3.5
                                    radius: 1.75
                                    color: isSel ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.45)
                                    Behavior on width { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                                }
                            }
                        }
                        MouseArea {
                            id: dotsMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: mediaRoot.cycleNextPlayer()
                        }
                    }
                }
            }

            // Transport trio: Prev | Pearl Play/Pause disc | Next
            RowLayout {
                spacing: 3
                Layout.alignment: Qt.AlignVCenter

                Item {
                    Layout.preferredWidth: 26; Layout.preferredHeight: 30
                    Rectangle { anchors.centerIn: parent; width: 26; height: 26; radius: 13; color: prevMa.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : "transparent" }
                    Kirigami.Icon {
                        anchors.centerIn: parent
                        source: "media-skip-backward-symbolic"
                        width: 15; height: 15
                        color: "#F0ECFC"
                        opacity: (mediaRoot.curPlayer && mediaRoot.curPlayer.canGoPrevious) ? 0.92 : 0.35
                    }
                    MouseArea {
                        id: prevMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        enabled: !!(mediaRoot.curPlayer && mediaRoot.curPlayer.canGoPrevious)
                        onClicked: { mediaRoot.keepUiAwake(); mediaRoot.curPlayer.Previous(); }
                    }
                }

                Item {
                    Layout.preferredWidth: 32; Layout.preferredHeight: 32
                    Rectangle {
                        anchors.fill: parent; radius: 16
                        color: playMa.pressed ? "#D5D2E4" : (playMa.containsMouse ? "#FFFFFF" : "#ECEAF4")
                        scale: playMa.pressed ? 0.92 : 1.0
                        Behavior on scale { NumberAnimation { duration: 100 } }
                    }
                    Kirigami.Icon {
                        anchors.centerIn: parent
                        anchors.horizontalCenterOffset: mediaRoot.isPlaying ? 0 : 1
                        source: mediaRoot.isPlaying ? "media-playback-pause-symbolic" : "media-playback-start-symbolic"
                        width: 16; height: 16
                        color: "#141122"
                    }
                    MouseArea {
                        id: playMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: { mediaRoot.keepUiAwake(); if (mediaRoot.curPlayer) mediaRoot.curPlayer.PlayPause(); }
                    }
                }

                Item {
                    Layout.preferredWidth: 26; Layout.preferredHeight: 30
                    Rectangle { anchors.centerIn: parent; width: 26; height: 26; radius: 13; color: nextMa.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : "transparent" }
                    Kirigami.Icon {
                        anchors.centerIn: parent
                        source: "media-skip-forward-symbolic"
                        width: 15; height: 15
                        color: "#F0ECFC"
                        opacity: (mediaRoot.curPlayer && mediaRoot.curPlayer.canGoNext) ? 0.92 : 0.35
                    }
                    MouseArea {
                        id: nextMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        enabled: !!(mediaRoot.curPlayer && mediaRoot.curPlayer.canGoNext)
                        onClicked: { mediaRoot.keepUiAwake(); mediaRoot.curPlayer.Next(); }
                    }
                }
            }
        }

        // Interactive drag-scrubbing Pearl Mist progress rail + tabular times
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 13
            spacing: 8

            Text {
                text: mediaRoot.fmtTime(mediaRoot.scrubbing ? (mediaRoot.scrubRatio * mediaRoot.lengthUs) : mediaRoot.localPosUs)
                color: Qt.rgba(0.92, 0.91, 0.97, 0.72)
                font.family: "Adwaita Sans"
                font.pixelSize: 10
                Layout.preferredWidth: 28
            }

            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 13

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: (seekMa.containsMouse || mediaRoot.scrubbing) ? 5 : 3
                    radius: height / 2
                    color: Qt.rgba(1, 1, 1, 0.22)
                    Behavior on height { NumberAnimation { duration: 110 } }

                    Rectangle {
                        height: parent.height
                        radius: parent.radius
                        width: parent.width * mediaRoot.progress
                        color: "#ECEAF4"
                    }
                }

                Rectangle {
                    visible: mediaRoot.canSeek && (seekMa.containsMouse || mediaRoot.scrubbing)
                    width: 10; height: 10; radius: 5
                    color: "#FFFFFF"
                    anchors.verticalCenter: parent.verticalCenter
                    x: Math.max(0, Math.min(parent.width - width, parent.width * mediaRoot.progress - width / 2))
                }

                MouseArea {
                    id: seekMa
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: mediaRoot.canSeek
                    cursorShape: mediaRoot.canSeek ? Qt.PointingHandCursor : Qt.ArrowCursor

                    function seekTo(mx, commit) {
                        var r = Math.max(0, Math.min(1, mx / Math.max(1, width)));
                        mediaRoot.scrubRatio = r;
                        if (commit && mediaRoot.curPlayer && mediaRoot.lengthUs > 0) {
                            var target = Math.round(r * mediaRoot.lengthUs);
                            mediaRoot.localPosUs = target;
                            mediaRoot.curPlayer.position = target;
                        }
                    }

                    onPressed: function(m) { mediaRoot.keepUiAwake(); mediaRoot.scrubbing = true; seekTo(m.x, false); }
                    onPositionChanged: function(m) { if (pressed) seekTo(m.x, false); }
                    onReleased: function(m) { seekTo(m.x, true); mediaRoot.scrubbing = false; }
                    onCanceled: mediaRoot.scrubbing = false
                }
            }

            Text {
                text: mediaRoot.fmtTime(mediaRoot.lengthUs)
                color: Qt.rgba(0.92, 0.91, 0.97, 0.72)
                font.family: "Adwaita Sans"
                font.pixelSize: 10
                horizontalAlignment: Text.AlignRight
                Layout.preferredWidth: 28
            }
        }
    }
}
