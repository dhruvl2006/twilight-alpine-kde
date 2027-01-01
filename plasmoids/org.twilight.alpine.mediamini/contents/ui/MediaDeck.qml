import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import org.kde.plasma.private.mpris as Mpris

// Ambient album-art glass music deck with live blurred artwork tint,
// breathing 4-bar waveform, Pearl Mist Play/Pause disc, interactive scrubber,
// and an expandable Shuffle / Repeat / Player drawer.
Item {
    id: deck
    property string iconBase: ""
    property var mediaModel: null
    property var player: null
    property bool isPlaying: false
    property bool expandedDrawer: false
    property bool popupOpen: false
    property int realPlayerCount: 0

    signal requestClosePopup()
    signal selectPlayerIndex(int idx)

    readonly property bool hasMultiplePlayers: realPlayerCount > 1
    readonly property int currentModelIndex: mediaModel ? Number(mediaModel.currentIndex) : 0

    function recountPlayers() {
        var n = 0;
        for (var i = 0; i < playerRep.count; i++) {
            var it = playerRep.itemAt(i);
            if (it && it.objectName !== "mux") n++;
        }
        deck.realPlayerCount = n;
    }

    function activeDotIndex() {
        var dotIdx = 0;
        var cur = deck.currentModelIndex;
        var activeTag = (deck.player && deck.player.identity) ? ("player:" + String(deck.player.identity)) : "";
        var curItem = (cur >= 0 && cur < playerRep.count) ? playerRep.itemAt(cur) : null;
        var isAuto = curItem && curItem.objectName === "mux";
        for (var i = 0; i < playerRep.count; i++) {
            var it = playerRep.itemAt(i);
            if (!it || it.objectName === "mux") continue;
            if (!isAuto && i === cur) return dotIdx;
            if (isAuto && activeTag !== "" && it.objectName === activeTag) return dotIdx;
            dotIdx++;
        }
        return 0;
    }

    function cycleNextPlayer() {
        if (!deck.hasMultiplePlayers || playerRep.count === 0) return;
        var cur = deck.currentModelIndex;
        for (var step = 1; step <= playerRep.count; step++) {
            var cand = (cur + step) % playerRep.count;
            var it = playerRep.itemAt(cand);
            if (it && it.objectName !== "mux") {
                deck.selectPlayerIndex(cand);
                return;
            }
        }
    }

    readonly property bool hasPlayer: player !== null
    readonly property string artUrl: (player && player.artUrl) ? String(player.artUrl) : ""
    readonly property string trackTitle: (player && player.track) ? String(player.track) : "Nothing playing"
    readonly property string artistText: {
        if (!player) return "Start music to control playback";
        if (player.artist && player.artist !== "") return String(player.artist);
        if (player.album && player.album !== "") return String(player.album);
        return String(player.identity || "Media");
    }
    readonly property string playerIdentity: (player && player.identity) ? String(player.identity) : "Player"
    readonly property real lengthUs: (player && player.length > 0 && isFinite(Number(player.length))) ? Number(player.length) : 0
    readonly property bool canSeek: !!(player && player.canSeek && lengthUs > 0)
    readonly property bool shuffleSupported: !!(player && player.shuffle !== Mpris.ShuffleStatus.Unknown)
    readonly property bool shuffleOn: !!(player && player.shuffle === Mpris.ShuffleStatus.On)
    readonly property int loopState: player ? Number(player.loopStatus) : Mpris.LoopStatus.Unknown
    readonly property bool loopSupported: loopState !== Mpris.LoopStatus.Unknown
    readonly property bool loopActive: loopState === Mpris.LoopStatus.Playlist || loopState === Mpris.LoopStatus.Track

    property real localPosUs: 0
    property bool scrubbing: false
    property real scrubRatio: 0
    readonly property real progress: {
        if (scrubbing) return scrubRatio;
        if (lengthUs <= 0) return 0;
        return Math.max(0, Math.min(1, localPosUs / lengthUs));
    }

    function fmtTime(us) {
        if (!us || us < 0) return "0:00";
        var total = Math.floor(us / 1000000);
        var m = Math.floor(total / 60);
        var s = total % 60;
        return m + ":" + (s < 10 ? "0" : "") + s;
    }

    function syncPosition() {
        if (deck.player && deck.player.position !== undefined) {
            deck.localPosUs = Math.max(0, Number(deck.player.position));
        } else {
            deck.localPosUs = 0;
        }
    }

    function cycleLoop() {
        if (!deck.player || !deck.loopSupported) return;
        if (deck.loopState === Mpris.LoopStatus.None) deck.player.loopStatus = Mpris.LoopStatus.Playlist;
        else if (deck.loopState === Mpris.LoopStatus.Playlist) deck.player.loopStatus = Mpris.LoopStatus.Track;
        else deck.player.loopStatus = Mpris.LoopStatus.None;
    }

    function loopLabel() {
        if (deck.loopState === Mpris.LoopStatus.Track) return "One";
        if (deck.loopState === Mpris.LoopStatus.Playlist) return "All";
        return "Repeat";
    }

    onPlayerChanged: syncPosition()
    onPopupOpenChanged: {
        if (popupOpen) {
            recountPlayers();
            if (player) {
                player.updatePosition();
                syncPosition();
            }
        }
    }

    Connections {
        target: deck.player
        function onPositionChanged() { if (!deck.scrubbing) deck.syncPosition(); }
        function onTrackChanged() { deck.localPosUs = 0; if (deck.player) deck.player.updatePosition(); }
    }

    // Smooth 1s position glide ONLY while popup is visible & playing
    Timer {
        interval: 1000
        repeat: true
        running: deck.popupOpen && deck.isPlaying && deck.hasPlayer && !deck.scrubbing
        onTriggered: {
            if (deck.lengthUs > 0) {
                deck.localPosUs = Math.min(deck.lengthUs, deck.localPosUs + 1000000);
            }
            if (deck.player) deck.player.updatePosition();
        }
    }

    // Subtle organic 4-bar waveform phase ticker (only runs while visible & playing)
    property real wavePhase: 0
    Timer {
        interval: 120
        repeat: true
        running: deck.popupOpen && deck.isPlaying && deck.hasPlayer
        onTriggered: deck.wavePhase = (deck.wavePhase + 0.55) % (Math.PI * 2)
    }

    Layout.fillWidth: true
    Layout.preferredHeight: deck.expandedDrawer ? (deck.hasMultiplePlayers ? 172 : 136) : 94
    implicitHeight: deck.expandedDrawer ? (deck.hasMultiplePlayers ? 172 : 136) : 94
    Behavior on Layout.preferredHeight { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

    // Smooth rounded mask for ambient blurred artwork backdrop
    Rectangle {
        id: cardMask
        anchors.fill: parent
        radius: 16
        visible: false
        layer.enabled: true
        color: "#FFFFFF"
    }

    // Matte slate fallback base
    Rectangle {
        anchors.fill: parent
        radius: 16
        color: Qt.rgba(1, 1, 1, 0.08)
    }

    // Hidden low-res artwork source feeding a silky, uniform ambient gradient
    // (separate from thumbArt so the cover stays razor-sharp).
    Image {
        id: rawArt
        anchors.fill: parent
        visible: false
        source: deck.artUrl
        sourceSize.width: 12
        sourceSize.height: 12
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        smooth: true
    }

    // Uniform ambient album-art tint strictly clipped inside the 16px card
    // (autoPaddingEnabled: false prevents blur bleed past rounded card edges!)
    MultiEffect {
        id: ambientBackdrop
        anchors.fill: parent
        visible: deck.artUrl !== ""
        source: rawArt
        autoPaddingEnabled: false
        blurEnabled: true
        blur: 1.0
        blurMax: 48
        saturation: 0.30
        brightness: -0.22
        maskEnabled: true
        maskSource: cardMask
        opacity: (rawArt.status === Image.Ready) ? (deck.isPlaying ? 0.85 : 0.52) : 0.0
        Behavior on opacity { NumberAnimation { duration: 360 } }
    }

    // Soft glass scrim keeping text & controls crisp over any album cover
    Rectangle {
        anchors.fill: parent
        radius: 16
        color: (rawArt.status === Image.Ready && deck.artUrl !== "")
            ? Qt.rgba(0.06, 0.055, 0.11, 0.54)
            : "transparent"
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 12
        anchors.rightMargin: 10
        anchors.topMargin: 11
        anchors.bottomMargin: 10
        spacing: 8

        // Main Now Playing row
        RowLayout {
            Layout.fillWidth: true
            spacing: 11

            // Rounded album art (gently breathes smaller when paused!)
            Item {
                Layout.preferredWidth: 46
                Layout.preferredHeight: 46
                Layout.alignment: Qt.AlignVCenter
                scale: (!deck.hasPlayer || deck.isPlaying) ? 1.0 : 0.92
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
                    visible: rawArt.status !== Image.Ready || deck.artUrl === ""
                    anchors.fill: parent
                    radius: 10
                    color: Qt.rgba(1, 1, 1, 0.10)
                    Image {
                        anchors.centerIn: parent
                        source: deck.iconBase + "cc-note.svg"
                        width: 20; height: 20; sourceSize.width: 20; sourceSize.height: 20; smooth: true
                    }
                }

                Image {
                    id: thumbArt
                    anchors.fill: parent
                    visible: false
                    source: deck.artUrl
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    smooth: true
                }

                MultiEffect {
                    anchors.fill: parent
                    visible: thumbArt.status === Image.Ready && deck.artUrl !== ""
                    source: thumbArt
                    maskEnabled: true
                    maskSource: artMask
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: (deck.player && deck.player.canRaise) ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: {
                        if (deck.player && deck.player.canRaise) {
                            deck.player.Raise();
                            deck.requestClosePopup();
                        }
                    }
                }
            }

            // Track + artist + subtle live waveform (click toggles drawer)
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 44
                Layout.alignment: Qt.AlignVCenter

                ColumnLayout {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.right: parent.right
                    spacing: 2

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            text: deck.trackTitle
                            color: "#FFFFFF"
                            font.family: "Adwaita Sans"
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }

                        // Quiet multi-player dot switcher (appears only when 2+ players are active)
                        Item {
                            visible: deck.hasMultiplePlayers
                            Layout.preferredWidth: dotsRow.implicitWidth + 10
                            Layout.preferredHeight: 18
                            Layout.alignment: Qt.AlignVCenter
                            Rectangle {
                                anchors.fill: parent
                                radius: 9
                                color: dotsMa.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.08)
                            }
                            Row {
                                id: dotsRow
                                anchors.centerIn: parent
                                spacing: 3
                                Repeater {
                                    model: deck.realPlayerCount
                                    Rectangle {
                                        readonly property bool isSel: index === deck.activeDotIndex()
                                        width: isSel ? 9 : 4
                                        height: 4
                                        radius: 2
                                        color: isSel ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.42)
                                        Behavior on width { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                                    }
                                }
                            }
                            MouseArea {
                                id: dotsMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: deck.cycleNextPlayer()
                            }
                        }

                        // Minimal 4-bar live audio equalizer (alive only while playing)
                        Row {
                            visible: deck.hasPlayer
                            spacing: 2
                            Layout.alignment: Qt.AlignVCenter
                            Repeater {
                                model: 4
                                Rectangle {
                                    width: 2.2
                                    radius: 1.1
                                    height: deck.isPlaying
                                        ? Math.round(4 + 7 * Math.abs(Math.sin(deck.wavePhase + index * 1.15)))
                                        : 3
                                    anchors.verticalCenter: parent.verticalCenter
                                    color: deck.isPlaying ? "#ECEAF4" : Qt.rgba(1, 1, 1, 0.36)
                                    Behavior on height { NumberAnimation { duration: 110; easing.type: Easing.InOutQuad } }
                                }
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 5
                        Text {
                            text: deck.artistText
                            color: Qt.rgba(0.92, 0.91, 0.97, 0.72)
                            font.family: "Adwaita Sans"
                            font.pixelSize: 11
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                        Image {
                            source: deck.iconBase + "cc-chevron.svg"
                            Layout.preferredWidth: 11; Layout.preferredHeight: 11
                            sourceSize.width: 11; sourceSize.height: 11; smooth: true
                            opacity: deck.expandedDrawer ? 0.88 : 0.48
                            rotation: deck.expandedDrawer ? -90 : 90
                            Behavior on rotation { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: deck.expandedDrawer = !deck.expandedDrawer
                }
            }

            // Transport trio: Prev | Pearl Play/Pause disc | Next
            RowLayout {
                spacing: 2
                Layout.alignment: Qt.AlignVCenter

                Item {
                    Layout.preferredWidth: 28; Layout.preferredHeight: 32
                    Rectangle { anchors.centerIn: parent; width: 28; height: 28; radius: 14; color: mpPrevMa.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : "transparent" }
                    Image {
                        anchors.centerIn: parent
                        source: deck.iconBase + "prev.svg"
                        width: 15; height: 15; sourceSize.width: 15; sourceSize.height: 15; smooth: true
                        opacity: (deck.player && deck.player.canGoPrevious) ? 0.92 : 0.35
                    }
                    MouseArea {
                        id: mpPrevMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: { if (deck.player && deck.player.canGoPrevious) deck.player.Previous(); }
                    }
                }

                Item {
                    Layout.preferredWidth: 36; Layout.preferredHeight: 36
                    Rectangle {
                        anchors.fill: parent; radius: 18
                        color: deck.hasPlayer
                            ? (mpPlayMa.pressed ? "#D5D2E4" : (mpPlayMa.containsMouse ? "#FFFFFF" : "#ECEAF4"))
                            : Qt.rgba(1, 1, 1, 0.14)
                        scale: mpPlayMa.pressed ? 0.92 : 1.0
                        Behavior on scale { NumberAnimation { duration: 100 } }
                    }
                    Image {
                        anchors.centerIn: parent
                        anchors.horizontalCenterOffset: deck.isPlaying ? 0 : 1
                        source: deck.iconBase + (deck.hasPlayer
                            ? (deck.isPlaying ? "cc-pause-dark.svg" : "cc-play-dark.svg")
                            : "play.svg")
                        width: 16; height: 16; sourceSize.width: 16; sourceSize.height: 16; smooth: true
                        opacity: deck.hasPlayer ? 1.0 : 0.45
                    }
                    MouseArea {
                        id: mpPlayMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: { if (deck.player && (deck.player.canPlay || deck.player.canPause)) deck.player.PlayPause(); }
                    }
                }

                Item {
                    Layout.preferredWidth: 28; Layout.preferredHeight: 32
                    Rectangle { anchors.centerIn: parent; width: 28; height: 28; radius: 14; color: mpNextMa.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : "transparent" }
                    Image {
                        anchors.centerIn: parent
                        source: deck.iconBase + "next.svg"
                        width: 15; height: 15; sourceSize.width: 15; sourceSize.height: 15; smooth: true
                        opacity: (deck.player && deck.player.canGoNext) ? 0.92 : 0.35
                    }
                    MouseArea {
                        id: mpNextMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: { if (deck.player && deck.player.canGoNext) deck.player.Next(); }
                    }
                }
            }
        }

        // Sleek interactive progress scrubber + tabular timestamps
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 14
            spacing: 8

            Text {
                text: deck.fmtTime(deck.scrubbing ? (deck.scrubRatio * deck.lengthUs) : deck.localPosUs)
                color: Qt.rgba(0.92, 0.91, 0.97, 0.65)
                font.family: "Adwaita Sans"
                font.pixelSize: 10
                Layout.preferredWidth: 28
            }

            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 14

                Rectangle {
                    id: rail
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: (seekMa.containsMouse || deck.scrubbing) ? 5 : 3
                    radius: height / 2
                    color: Qt.rgba(1, 1, 1, 0.22)
                    Behavior on height { NumberAnimation { duration: 110 } }

                    Rectangle {
                        height: parent.height
                        radius: parent.radius
                        width: parent.width * deck.progress
                        color: "#ECEAF4"
                    }
                }

                Rectangle {
                    visible: deck.canSeek && (seekMa.containsMouse || deck.scrubbing)
                    width: 10; height: 10; radius: 5
                    color: "#FFFFFF"
                    anchors.verticalCenter: parent.verticalCenter
                    x: Math.max(0, Math.min(parent.width - width, parent.width * deck.progress - width / 2))
                }

                MouseArea {
                    id: seekMa
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: deck.canSeek
                    cursorShape: deck.canSeek ? Qt.PointingHandCursor : Qt.ArrowCursor

                    function seekTo(mx, commit) {
                        var r = Math.max(0, Math.min(1, mx / Math.max(1, width)));
                        deck.scrubRatio = r;
                        if (commit && deck.player && deck.lengthUs > 0) {
                            var target = Math.round(r * deck.lengthUs);
                            deck.localPosUs = target;
                            deck.player.position = target;
                        }
                    }

                    onPressed: function(m) { deck.scrubbing = true; seekTo(m.x, false); }
                    onPositionChanged: function(m) { if (pressed) seekTo(m.x, false); }
                    onReleased: function(m) { seekTo(m.x, true); deck.scrubbing = false; }
                    onCanceled: deck.scrubbing = false
                }
            }

            Text {
                text: deck.fmtTime(deck.lengthUs)
                color: Qt.rgba(0.92, 0.91, 0.97, 0.65)
                font.family: "Adwaita Sans"
                font.pixelSize: 10
                horizontalAlignment: Text.AlignRight
                Layout.preferredWidth: 28
            }
        }

        // Expandable Shuffle / Repeat / Open Player bar (tap track title to toggle!)
        RowLayout {
            visible: deck.expandedDrawer
            Layout.fillWidth: true
            Layout.topMargin: 2
            spacing: 8

            Rectangle {
                Layout.preferredHeight: 30
                Layout.preferredWidth: shLbl.implicitWidth + 32
                radius: 15
                opacity: deck.shuffleSupported ? 1.0 : 0.42
                color: deck.shuffleOn ? "#8E5CD9" : (shMa.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.10))
                RowLayout {
                    anchors.centerIn: parent; spacing: 5
                    Image { source: deck.iconBase + "cc-shuffle.svg"; width: 13; height: 13; sourceSize.width: 13; sourceSize.height: 13; smooth: true }
                    Text { id: shLbl; text: "Shuffle"; color: "#F7F6FC"; font.family: "Adwaita Sans"; font.pixelSize: 11; font.weight: Font.Medium }
                }
                MouseArea {
                    id: shMa; anchors.fill: parent; hoverEnabled: true; enabled: deck.shuffleSupported; cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: { if (deck.player) deck.player.shuffle = deck.shuffleOn ? Mpris.ShuffleStatus.Off : Mpris.ShuffleStatus.On; }
                }
            }

            Rectangle {
                Layout.preferredHeight: 30
                Layout.preferredWidth: rpLbl.implicitWidth + 32
                radius: 15
                opacity: deck.loopSupported ? 1.0 : 0.42
                color: deck.loopActive ? "#8E5CD9" : (rpMa.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.10))
                RowLayout {
                    anchors.centerIn: parent; spacing: 5
                    Image { source: deck.iconBase + (deck.loopState === Mpris.LoopStatus.Track ? "cc-repeat-one.svg" : "cc-repeat.svg"); width: 13; height: 13; sourceSize.width: 13; sourceSize.height: 13; smooth: true }
                    Text { id: rpLbl; text: deck.loopLabel(); color: "#F7F6FC"; font.family: "Adwaita Sans"; font.pixelSize: 11; font.weight: Font.Medium }
                }
                MouseArea {
                    id: rpMa; anchors.fill: parent; hoverEnabled: true; enabled: deck.loopSupported; cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: deck.cycleLoop()
                }
            }

            Item { Layout.fillWidth: true }

            Rectangle {
                Layout.preferredHeight: 30
                Layout.preferredWidth: Math.min(130, opLbl.implicitWidth + 22)
                radius: 15
                color: opMa.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.10)
                Text {
                    id: opLbl
                    anchors.centerIn: parent
                    width: Math.min(implicitWidth, 108)
                    elide: Text.ElideRight
                    text: deck.hasPlayer ? deck.playerIdentity : "No player"
                    color: "#ECEAF4"; font.family: "Adwaita Sans"; font.pixelSize: 11; font.weight: Font.Medium
                }
                MouseArea {
                    id: opMa; anchors.fill: parent; hoverEnabled: true
                    enabled: !!(deck.player && deck.player.canRaise)
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: {
                        deck.player.Raise();
                        deck.requestClosePopup();
                    }
                }
            }
        }
        // Multi-player switcher chips (appears in expanded drawer whenever 2+ players exist)
        Flickable {
            id: playerFlick
            visible: deck.expandedDrawer && deck.hasMultiplePlayers
            Layout.fillWidth: true
            Layout.preferredHeight: 28
            contentWidth: playersRow.implicitWidth
            contentHeight: 28
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Row {
                id: playersRow
                spacing: 6
                height: 28

                Repeater {
                    id: playerRep
                    model: deck.mediaModel
                    onCountChanged: Qt.callLater(deck.recountPlayers)
                    onItemAdded: Qt.callLater(deck.recountPlayers)
                    onItemRemoved: Qt.callLater(deck.recountPlayers)

                    delegate: Rectangle {
                        id: pChip
                        readonly property bool isMux: !!model.isMultiplexer
                        objectName: isMux ? "mux" : ("player:" + labelText)
                        Accessible.name: labelText
                        readonly property bool isSel: index === deck.currentModelIndex
                        readonly property bool pPlaying: Number(model.playbackStatus) === Mpris.PlaybackStatus.Playing
                        readonly property string labelText: isMux ? "Auto" : (String(model.identity || "").trim() || "Player")

                        height: 28
                        width: Math.min(132, pChipRow.implicitWidth + 18)
                        radius: 14
                        color: isSel ? "#8E5CD9" : (pChipMa.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.09))
                        Behavior on color { ColorAnimation { duration: 110 } }

                        RowLayout {
                            id: pChipRow
                            anchors.centerIn: parent
                            width: Math.min(implicitWidth, 114)
                            spacing: 5
                            Rectangle {
                                visible: !pChip.isMux
                                Layout.preferredWidth: 5
                                Layout.preferredHeight: 5
                                radius: 2.5
                                color: pChip.pPlaying ? "#5CE0A4" : Qt.rgba(1, 1, 1, 0.35)
                            }
                            Text {
                                text: pChip.labelText
                                color: "#F7F6FC"
                                font.family: "Adwaita Sans"
                                font.pixelSize: 11
                                font.weight: pChip.isSel ? Font.DemiBold : Font.Medium
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                        }

                        MouseArea {
                            id: pChipMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: deck.selectPlayerIndex(index)
                        }
                    }
                }
            }
        }
    }
}
