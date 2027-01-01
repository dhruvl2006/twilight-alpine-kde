import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.private.mpris as Mpris

// Serene floating desktop music widget powered natively by Mpris2Model (zero polling).
// - Borderless & airy over the wallpaper at rest, matching the desktop widgets.
// - Smoothly reveals an ambient blurred album-art glass tint, Shuffle, Repeat,
//   and multi-player switcher dots on hover.
PlasmoidItem {
    id: root
    preferredRepresentation: fullRepresentation
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    readonly property bool isEditing: !!(Plasmoid.containment && Plasmoid.containment.corona && Plasmoid.containment.corona.editMode)
    readonly property string iconBase: "file://" + Qt.resolvedUrl("../icons/").toString().replace("file://", "")

    Mpris.Mpris2Model { id: mprisModel }

    readonly property var curPlayer: mprisModel.currentPlayer
    readonly property bool hasPlayer: curPlayer !== null
    readonly property bool isPlaying: !!(curPlayer && curPlayer.playbackStatus === Mpris.PlaybackStatus.Playing)
    readonly property string artUrl: (curPlayer && curPlayer.artUrl) ? String(curPlayer.artUrl) : ""
    readonly property string rawTitle: (curPlayer && curPlayer.track) ? String(curPlayer.track).trim() : ""
    readonly property string rawArtist: (curPlayer && curPlayer.artist) ? String(curPlayer.artist).trim() : ""

    readonly property string mediaTitle: {
        if (!hasPlayer || rawTitle === "") return "Nothing playing";
        var t = rawTitle;
        var suffixes = [" | YouTube Music", " - YouTube Music", " | Spotify", " - Spotify"];
        for (var i = 0; i < suffixes.length; i++) {
            if (t.endsWith(suffixes[i])) return t.slice(0, -suffixes[i].length).trim();
        }
        return t;
    }

    readonly property string mediaArtist: {
        if (!hasPlayer) return "Start music to control playback";
        if (rawArtist !== "") return rawArtist;
        if (curPlayer && curPlayer.album && String(curPlayer.album).trim() !== "") return String(curPlayer.album).trim();
        if (curPlayer && curPlayer.identity) return String(curPlayer.identity);
        return isPlaying ? "Now playing" : "Paused";
    }

    readonly property real lengthUs: (curPlayer && curPlayer.length > 0 && isFinite(Number(curPlayer.length))) ? Number(curPlayer.length) : 0
    readonly property bool canSeek: !!(curPlayer && curPlayer.canSeek && lengthUs > 0)
    readonly property bool shuffleSupported: !!(curPlayer && curPlayer.shuffle !== Mpris.ShuffleStatus.Unknown)
    readonly property bool shuffleOn: !!(curPlayer && curPlayer.shuffle === Mpris.ShuffleStatus.On)
    readonly property int loopState: curPlayer ? Number(curPlayer.loopStatus) : Mpris.LoopStatus.Unknown
    readonly property bool loopSupported: loopState !== Mpris.LoopStatus.Unknown
    readonly property bool loopActive: loopState === Mpris.LoopStatus.Playlist || loopState === Mpris.LoopStatus.Track

    property real localPosUs: 0
    property bool scrubbing: false
    property real scrubRatio: 0
    property real wavePhase: 0
    property int realPlayerCount: 0
    readonly property bool hasMultiplePlayers: realPlayerCount > 1
    readonly property int currentModelIndex: Number(mprisModel.currentIndex)
    readonly property real progress: scrubbing ? scrubRatio : (lengthUs > 0 ? Math.max(0, Math.min(1, localPosUs / lengthUs)) : 0)

    function fmtTime(us) {
        if (!us || us < 0) return "0:00";
        var total = Math.floor(us / 1000000);
        var m = Math.floor(total / 60);
        var s = total % 60;
        return m + ":" + (s < 10 ? "0" : "") + s;
    }

    function syncPosition() {
        if (root.curPlayer && root.curPlayer.position !== undefined) {
            root.localPosUs = Math.max(0, Number(root.curPlayer.position));
        } else {
            root.localPosUs = 0;
        }
    }

    function cycleLoop() {
        if (!root.curPlayer || !root.loopSupported) return;
        if (root.loopState === Mpris.LoopStatus.None) root.curPlayer.loopStatus = Mpris.LoopStatus.Playlist;
        else if (root.loopState === Mpris.LoopStatus.Playlist) root.curPlayer.loopStatus = Mpris.LoopStatus.Track;
        else root.curPlayer.loopStatus = Mpris.LoopStatus.None;
    }

    onCurPlayerChanged: {
        syncPosition();
        if (curPlayer) curPlayer.updatePosition();
    }

    Connections {
        target: root.curPlayer
        function onPositionChanged() { if (!root.scrubbing) root.syncPosition(); }
        function onTrackChanged() { root.localPosUs = 0; if (root.curPlayer) root.curPlayer.updatePosition(); }
    }

    // Only ticks while actually playing
    Timer {
        interval: 1000
        repeat: true
        running: root.isPlaying && root.hasPlayer && !root.scrubbing
        onTriggered: {
            if (root.lengthUs > 0) {
                root.localPosUs = Math.min(root.lengthUs, root.localPosUs + 1000000);
            }
            if (root.curPlayer) root.curPlayer.updatePosition();
        }
    }

    Timer {
        interval: 130
        repeat: true
        running: root.isPlaying && root.hasPlayer
        onTriggered: root.wavePhase = (root.wavePhase + 0.52) % (Math.PI * 2)
    }

    // Reactive player-list tracker (invisible — drives multi-player dot switcher)
    Item {
        visible: false
        Repeater {
            id: playerTracker
            model: mprisModel
            onCountChanged: Qt.callLater(root.recountPlayers)
            onItemAdded: Qt.callLater(root.recountPlayers)
            onItemRemoved: Qt.callLater(root.recountPlayers)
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
        root.realPlayerCount = n;
    }

    function activeDotIndex() {
        var dotIdx = 0;
        var cur = root.currentModelIndex;
        var activeTag = (root.curPlayer && root.curPlayer.identity) ? ("player:" + String(root.curPlayer.identity)) : "";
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
        if (!root.hasMultiplePlayers || playerTracker.count === 0) return;
        var cur = root.currentModelIndex;
        for (var step = 1; step <= playerTracker.count; step++) {
            var cand = (cur + step) % playerTracker.count;
            var it = playerTracker.itemAt(cand);
            if (it && it.objectName !== "mux") {
                mprisModel.currentIndex = cand;
                return;
            }
        }
    }

    fullRepresentation: Item {
        Layout.minimumWidth: 280
        Layout.minimumHeight: 72
        Layout.preferredWidth: 368
        Layout.preferredHeight: 88

        HoverHandler { id: cardHover }

        // Edit-mode grid frame
        Rectangle {
            anchors.fill: parent
            radius: 18
            color: Qt.rgba(0.56, 0.36, 0.85, 0.08)
            border.width: 1
            border.color: Qt.rgba(0.56, 0.36, 0.85, 0.65)
            visible: root.isEditing

            Text {
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.margins: 8
                text: Math.round(parent.width / 16) + "×" + Math.round(parent.height / 16) + " GRID"
                color: "#C5B8FF"
                font.family: "Adwaita Mono"
                font.pixelSize: 10
            }
        }

        // Hover-only ambient blurred album-art glass tint (keeps resting desktop serene!)
        Rectangle {
            id: cardMask
            anchors.fill: parent
            radius: 18
            visible: false
            layer.enabled: true
            color: "#FFFFFF"
        }

        Image {
            id: bgArt
            anchors.fill: parent
            visible: false
            source: root.artUrl
            sourceSize.width: 12
            sourceSize.height: 12
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            smooth: true
        }

        MultiEffect {
            anchors.fill: parent
            visible: root.artUrl !== ""
            source: bgArt
            autoPaddingEnabled: false
            blurEnabled: true
            blur: 1.0
            blurMax: 48
            saturation: 0.30
            brightness: -0.22
            maskEnabled: true
            maskSource: cardMask
            opacity: (cardHover.hovered && bgArt.status === Image.Ready) ? 0.65 : 0.0
            Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
        }

        Rectangle {
            anchors.fill: parent
            radius: 18
            color: Qt.rgba(0.08, 0.075, 0.14, cardHover.hovered ? (root.artUrl !== "" ? 0.42 : 0.34) : 0.0)
            Behavior on color { ColorAnimation { duration: 220 } }
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            spacing: 13

            // True rounded 58x58 album art (click to raise player; gently shrinks when paused)
            Item {
                Layout.preferredWidth: 58
                Layout.preferredHeight: 58
                Layout.alignment: Qt.AlignVCenter
                scale: (!root.hasPlayer || root.isPlaying) ? 1.0 : 0.92
                Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

                Rectangle {
                    id: artMask
                    anchors.fill: parent
                    radius: 13
                    visible: false
                    layer.enabled: true
                    color: "#FFFFFF"
                }

                Rectangle {
                    visible: thumbArt.status !== Image.Ready || root.artUrl === ""
                    anchors.fill: parent
                    radius: 13
                    color: Qt.rgba(0.10, 0.09, 0.19, 0.68)
                    Image {
                        anchors.centerIn: parent
                        source: root.iconBase + "m-note.svg"
                        width: 24; height: 24; sourceSize.width: 24; sourceSize.height: 24; smooth: true
                    }
                }

                Image {
                    id: thumbArt
                    anchors.fill: parent
                    visible: false
                    source: root.artUrl
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    smooth: true
                }

                MultiEffect {
                    anchors.fill: parent
                    visible: thumbArt.status === Image.Ready && root.artUrl !== ""
                    source: thumbArt
                    maskEnabled: true
                    maskSource: artMask
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: (root.curPlayer && root.curPlayer.canRaise) ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: {
                        if (root.curPlayer && root.curPlayer.canRaise) root.curPlayer.Raise();
                    }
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

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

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

                            // Subtle 4-bar equalizer (moves only while playing)
                            Row {
                                visible: root.hasPlayer
                                spacing: 2
                                Layout.alignment: Qt.AlignVCenter
                                Repeater {
                                    model: 4
                                    Rectangle {
                                        width: 2.2
                                        radius: 1.1
                                        height: root.isPlaying
                                            ? Math.round(4 + 8 * Math.abs(Math.sin(root.wavePhase + index * 1.15)))
                                            : 3
                                        anchors.verticalCenter: parent.verticalCenter
                                        color: root.isPlaying ? "#ECEAF4" : Qt.rgba(1, 1, 1, 0.40)
                                        Behavior on height { NumberAnimation { duration: 110; easing.type: Easing.InOutQuad } }
                                    }
                                }
                            }
                        }

                        Text {
                            text: root.mediaArtist
                            color: Qt.rgba(0.93, 0.91, 0.98, 0.82)
                            font.family: "Adwaita Sans"
                            font.pixelSize: 12
                            style: Text.Raised
                            styleColor: Qt.rgba(0.02, 0.01, 0.06, 0.72)
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                    }

                    // Transport trio: Prev | Pearl Play/Pause disc | Next
                    RowLayout {
                        spacing: 4
                        Layout.alignment: Qt.AlignVCenter

                        Item {
                            Layout.preferredWidth: 26; Layout.preferredHeight: 30
                            Rectangle { anchors.centerIn: parent; width: 26; height: 26; radius: 13; color: prevM.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : "transparent" }
                            Image {
                                anchors.centerIn: parent
                                source: root.iconBase + "m-prev.svg"
                                width: 14; height: 14; sourceSize.width: 14; sourceSize.height: 14; smooth: true
                                opacity: (root.curPlayer && root.curPlayer.canGoPrevious) ? 0.94 : 0.35
                            }
                            MouseArea {
                                id: prevM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: { if (root.curPlayer && root.curPlayer.canGoPrevious) root.curPlayer.Previous(); }
                            }
                        }

                        Item {
                            Layout.preferredWidth: 32; Layout.preferredHeight: 32
                            Rectangle {
                                anchors.fill: parent; radius: 16
                                color: root.hasPlayer
                                    ? (playM.pressed ? "#D5D2E4" : (playM.containsMouse ? "#FFFFFF" : "#ECEAF4"))
                                    : Qt.rgba(1, 1, 1, 0.18)
                                scale: playM.pressed ? 0.92 : 1.0
                                Behavior on scale { NumberAnimation { duration: 100 } }
                            }
                            Image {
                                anchors.centerIn: parent
                                anchors.horizontalCenterOffset: root.isPlaying ? 0 : 1
                                source: root.iconBase + (root.hasPlayer
                                    ? (root.isPlaying ? "m-pause-dark.svg" : "m-play-dark.svg")
                                    : "m-play.svg")
                                width: 15; height: 15; sourceSize.width: 15; sourceSize.height: 15; smooth: true
                                opacity: root.hasPlayer ? 1.0 : 0.50
                            }
                            MouseArea {
                                id: playM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: { if (root.curPlayer && (root.curPlayer.canPlay || root.curPlayer.canPause)) root.curPlayer.PlayPause(); }
                            }
                        }

                        Item {
                            Layout.preferredWidth: 26; Layout.preferredHeight: 30
                            Rectangle { anchors.centerIn: parent; width: 26; height: 26; radius: 13; color: nextM.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : "transparent" }
                            Image {
                                anchors.centerIn: parent
                                source: root.iconBase + "m-next.svg"
                                width: 14; height: 14; sourceSize.width: 14; sourceSize.height: 14; smooth: true
                                opacity: (root.curPlayer && root.curPlayer.canGoNext) ? 0.94 : 0.35
                            }
                            MouseArea {
                                id: nextM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: { if (root.curPlayer && root.curPlayer.canGoNext) root.curPlayer.Next(); }
                            }
                        }
                    }
                }

                // Interactive drag-scrubbing Pearl Mist progress bar
                Item {
                    Layout.fillWidth: true
                    Layout.topMargin: 2
                    height: 12

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        height: (seekMa.containsMouse || root.scrubbing) ? 5 : 3
                        radius: height / 2
                        color: Qt.rgba(0.95, 0.94, 0.99, 0.24)
                        Behavior on height { NumberAnimation { duration: 110 } }

                        Rectangle {
                            width: parent.width * root.progress
                            height: parent.height
                            radius: parent.radius
                            color: "#ECEAF4"
                        }
                    }

                    Rectangle {
                        visible: root.canSeek && (seekMa.containsMouse || root.scrubbing)
                        width: 10; height: 10; radius: 5
                        color: "#FFFFFF"
                        anchors.verticalCenter: parent.verticalCenter
                        x: Math.max(0, Math.min(parent.width - width, parent.width * root.progress - width / 2))
                    }

                    MouseArea {
                        id: seekMa
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: root.canSeek
                        cursorShape: root.canSeek ? Qt.PointingHandCursor : Qt.ArrowCursor

                        function seekTo(mx, commit) {
                            var r = Math.max(0, Math.min(1, mx / Math.max(1, width)));
                            root.scrubRatio = r;
                            if (commit && root.curPlayer && root.lengthUs > 0) {
                                var target = Math.round(r * root.lengthUs);
                                root.localPosUs = target;
                                root.curPlayer.position = target;
                            }
                        }

                        onPressed: function(m) { root.scrubbing = true; seekTo(m.x, false); }
                        onPositionChanged: function(m) { if (pressed) seekTo(m.x, false); }
                        onReleased: function(m) { seekTo(m.x, true); root.scrubbing = false; }
                        onCanceled: root.scrubbing = false
                    }
                }

                // Bottom meta row: timestamps + hover-revealed Shuffle / Repeat / Player switcher dots
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: root.fmtTime(root.scrubbing ? (root.scrubRatio * root.lengthUs) : root.localPosUs)
                        color: "#ECE8F9"
                        font.family: "Adwaita Sans"
                        font.pixelSize: 10
                        style: Text.Raised
                        styleColor: Qt.rgba(0.02, 0.01, 0.06, 0.72)
                    }

                    Item { Layout.fillWidth: true }

                    // Multi-player dot switcher (visible when 2+ players exist)
                    Item {
                        visible: root.hasMultiplePlayers
                        Layout.preferredWidth: dotsRow.implicitWidth + 10
                        Layout.preferredHeight: 16
                        Rectangle {
                            anchors.fill: parent; radius: 8
                            color: dotsMa.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.08)
                            opacity: cardHover.hovered ? 1.0 : 0.70
                        }
                        Row {
                            id: dotsRow
                            anchors.centerIn: parent
                            spacing: 3
                            Repeater {
                                model: root.realPlayerCount
                                Rectangle {
                                    readonly property bool isSel: index === root.activeDotIndex()
                                    width: isSel ? 9 : 4
                                    height: 4
                                    radius: 2
                                    color: isSel ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.45)
                                    Behavior on width { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                                }
                            }
                        }
                        MouseArea {
                            id: dotsMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: root.cycleNextPlayer()
                        }
                    }

                    // Hover-revealed Shuffle & Repeat buttons
                    Row {
                        spacing: 6
                        opacity: (cardHover.hovered || root.shuffleOn || root.loopActive) ? 1.0 : 0.0
                        Behavior on opacity { NumberAnimation { duration: 160 } }

                        Item {
                            width: 18; height: 16
                            opacity: root.shuffleSupported ? (root.shuffleOn ? 1.0 : (shM.containsMouse ? 0.95 : 0.58)) : 0.25
                            Rectangle { visible: root.shuffleOn; width: 4; height: 4; radius: 2; color: "#8E5CD9"; anchors.top: parent.bottom; anchors.topMargin: -1; anchors.horizontalCenter: parent.horizontalCenter }
                            Image { anchors.centerIn: parent; source: root.iconBase + "m-shuffle.svg"; width: 12; height: 12; sourceSize.width: 12; sourceSize.height: 12; smooth: true }
                            MouseArea {
                                id: shM; anchors.fill: parent; anchors.margins: -3; hoverEnabled: true
                                enabled: root.shuffleSupported; cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: { if (root.curPlayer) root.curPlayer.shuffle = root.shuffleOn ? Mpris.ShuffleStatus.Off : Mpris.ShuffleStatus.On; }
                            }
                        }

                        Item {
                            width: 18; height: 16
                            opacity: root.loopSupported ? (root.loopActive ? 1.0 : (rpM.containsMouse ? 0.95 : 0.58)) : 0.25
                            Rectangle { visible: root.loopActive; width: 4; height: 4; radius: 2; color: "#8E5CD9"; anchors.top: parent.bottom; anchors.topMargin: -1; anchors.horizontalCenter: parent.horizontalCenter }
                            Image {
                                anchors.centerIn: parent
                                source: root.iconBase + (root.loopState === Mpris.LoopStatus.Track ? "m-repeat-one.svg" : "m-repeat.svg")
                                width: 12; height: 12; sourceSize.width: 12; sourceSize.height: 12; smooth: true
                            }
                            MouseArea {
                                id: rpM; anchors.fill: parent; anchors.margins: -3; hoverEnabled: true
                                enabled: root.loopSupported; cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: root.cycleLoop()
                            }
                        }
                    }

                    Item { Layout.fillWidth: true }

                    Text {
                        text: root.fmtTime(root.lengthUs)
                        color: "#ECE8F9"
                        font.family: "Adwaita Sans"
                        font.pixelSize: 10
                        style: Text.Raised
                        styleColor: Qt.rgba(0.02, 0.01, 0.06, 0.72)
                    }
                }
            }
        }
    }
}
