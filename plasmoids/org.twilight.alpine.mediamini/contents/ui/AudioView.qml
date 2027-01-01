import QtQuick
import QtQuick.Layouts
import org.kde.plasma.private.volume as PA

ColumnLayout {
    id: audioView
    property string iconBase: ""
    property var sinkModel: null
    property var sourceModel: null
    property var sinkInputModel: null
    property var sourceOutputModel: null
    property var cardModel: null
    property var defaultSink: null
    property var defaultSource: null
    property bool boostVolume: false
    property bool showInactiveDevices: false
    property string subTab: "devices"
    property bool profilesExpanded: false
    property int expandedStreamIndex: -1

    signal backRequested()
    signal openSettings(string cmd)
    signal boostToggled()
    signal showInactiveToggled()
    signal subTabRequested(string tab)
    signal outputMuteRequested()
    signal outputUnmuteRequested()
    signal micMuteRequested()
    signal micUnmuteRequested()

    readonly property real paNorm: 65536.0
    readonly property int maxPct: boostVolume ? 150 : 100

    function volToPct(obj) {
        if (!obj || obj.volume === undefined) return 0;
        return Math.max(0, Math.min(150, Math.round(Number(obj.volume) * 100 / paNorm)));
    }

    function setObjPct(obj, pct) {
        if (!obj) return;
        obj.volume = Math.max(0, Math.round(pct * paNorm / 100));
    }

    function streamLabel(obj) {
        if (!obj) return "Application";
        if (obj.client && obj.client.name) return obj.client.name;
        if (obj.properties && obj.properties["application.name"]) return obj.properties["application.name"];
        return obj.description || obj.name || "Application";
    }

    function streamSubLabel(obj) {
        if (!obj) return "";
        var app = streamLabel(obj);
        var media = obj.properties ? (obj.properties["media.name"] || "") : "";
        return (media && media !== app) ? media : "";
    }

    function sinkNameByIndex(idx) {
        if (!audioView.sinkModel || !audioView.sinkModel.sourceModel) return "";
        try {
            var r = audioView.sinkModel.sourceModel.role("PulseObject");
            for (var i = 0; i < audioView.sinkModel.count; i++) {
                var o = audioView.sinkModel.data(audioView.sinkModel.index(i, 0), r);
                if (o && Number(o.index) === Number(idx)) return o.description || o.name;
            }
        } catch (e) {}
        return "";
    }

    function outputIcon(obj) {
        var ff = obj && obj.formFactor ? String(obj.formFactor).toLowerCase() : "";
        var nm = obj && obj.name ? String(obj.name).toLowerCase() : "";
        if (ff.indexOf("head") !== -1 || nm.indexOf("bluez") !== -1 || nm.indexOf("headset") !== -1 || nm.indexOf("headphone") !== -1) {
            return "cc-headphones.svg";
        }
        return "cc-speaker.svg";
    }

    PA.VolumeMonitor {
        id: micMonitor
        target: (audioView.visible && audioView.subTab === "devices" && audioView.defaultSource && !audioView.defaultSource.muted)
            ? audioView.defaultSource : null
    }

    spacing: 14

    SubHeader {
        iconBase: audioView.iconBase
        titleText: "Sound & Mic"
        subtitleText: audioView.defaultSink ? (audioView.defaultSink.description || "Output active") : "No output device"
        rightIcon: "cc-gear.svg"
        onBackClicked: audioView.backRequested()
        onRightClicked: audioView.openSettings("nohup kcmshell6 kcm_pulseaudio >/dev/null 2>&1 &")
    }

    // Segmented pill switcher + 150% boost toggle
    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 38
            radius: 19
            color: Qt.rgba(0, 0, 0, 0.28)

            RowLayout {
                anchors.fill: parent
                anchors.margins: 3
                spacing: 3
                Repeater {
                    model: [{"id": "devices", "label": "Devices"}, {"id": "apps", "label": "Applications"}]
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 16
                        color: audioView.subTab === modelData.id ? Qt.rgba(1, 1, 1, 0.14) : "transparent"
                        Text {
                            anchors.centerIn: parent
                            text: modelData.label
                            color: audioView.subTab === modelData.id ? "#F7F6FC" : "#9D99B5"
                            font.family: "Adwaita Sans"
                            font.pixelSize: 13
                            font.weight: audioView.subTab === modelData.id ? Font.DemiBold : Font.Normal
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: audioView.subTabRequested(modelData.id)
                        }
                    }
                }
            }
        }

        Rectangle {
            Layout.preferredHeight: 38
            Layout.preferredWidth: boostLbl.implicitWidth + 24
            radius: 19
            color: audioView.boostVolume ? "#8E5CD9" : Qt.rgba(1, 1, 1, 0.085)
            Text {
                id: boostLbl
                anchors.centerIn: parent
                text: audioView.boostVolume ? "150%" : "100%"
                color: audioView.boostVolume ? "#FFFFFF" : "#C6C2DC"
                font.family: "Adwaita Sans"
                font.pixelSize: 12
                font.weight: Font.DemiBold
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: audioView.boostToggled()
            }
        }
    }

    // === DEVICES ===
    Flickable {
        visible: audioView.subTab === "devices"
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        contentWidth: width
        contentHeight: devCol.implicitHeight + 8
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: devCol
            width: parent.width
            spacing: 16

            // --- OUTPUT SECTION ---
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: 4
                    Layout.rightMargin: 4
                    Text {
                        text: "Output"
                        color: "#9D99B5"
                        font.family: "Adwaita Sans"
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        Layout.fillWidth: true
                    }
                    Text {
                        text: audioView.showInactiveDevices ? "Hide unplugged" : "Show all"
                        color: "#C5B8FF"
                        font.family: "Adwaita Sans"
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        MouseArea {
                            anchors.fill: parent; anchors.margins: -5; cursorShape: Qt.PointingHandCursor
                            onClicked: audioView.showInactiveToggled()
                        }
                    }
                }

                // Hero Output Capsule Slider
                PillSlider {
                    visible: audioView.defaultSink !== null
                    barHeight: 44
                    fontSize: 13
                    iconSource: audioView.iconBase + ((audioView.defaultSink && audioView.defaultSink.muted) ? "vol-mute.svg" : "cc-vol.svg")
                    iconSourceDark: audioView.iconBase + "cc-vol-dark.svg"
                    label: audioView.defaultSink ? (audioView.defaultSink.description || "Output") : "Output"
                    value: Math.min(audioView.maxPct, audioView.volToPct(audioView.defaultSink))
                    valueText: (audioView.defaultSink && audioView.defaultSink.muted) ? "Muted" : (audioView.volToPct(audioView.defaultSink) + "%")
                    minValue: 0
                    maxValue: audioView.maxPct
                    boostMark: audioView.boostVolume ? 100 : -1
                    muted: !!(audioView.defaultSink && audioView.defaultSink.muted)
                    onIconClicked: audioView.outputMuteRequested()
                    onValueChangedByUser: function(v) {
                        if (!audioView.defaultSink) return;
                        audioView.setObjPct(audioView.defaultSink, v);
                        if (v > 0) audioView.outputUnmuteRequested();
                    }
                }

                // Output port selector
                Flow {
                    visible: audioView.defaultSink && audioView.defaultSink.ports && audioView.defaultSink.ports.length > 1
                    Layout.fillWidth: true
                    spacing: 6
                    Repeater {
                        model: (audioView.defaultSink && audioView.defaultSink.ports) ? audioView.defaultSink.ports.length : 0
                        delegate: Rectangle {
                            readonly property var portObj: audioView.defaultSink.ports[index]
                            readonly property bool isAct: Number(audioView.defaultSink.activePortIndex) === index
                            readonly property bool isUnavail: portObj && portObj.availability === PA.Port.Unavailable
                            visible: !isUnavail || isAct || audioView.showInactiveDevices
                            height: 28
                            width: pLbl.implicitWidth + 22
                            radius: 14
                            color: isAct ? "#8E5CD9" : Qt.rgba(1, 1, 1, 0.08)
                            Text {
                                id: pLbl
                                anchors.centerIn: parent
                                text: portObj ? (portObj.description || portObj.name) : ""
                                color: isAct ? "#FFFFFF" : "#B5B0CE"
                                font.family: "Adwaita Sans"
                                font.pixelSize: 11
                                font.weight: isAct ? Font.DemiBold : Font.Normal
                            }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: audioView.defaultSink.activePortIndex = index
                            }
                        }
                    }
                }

                // Output device picker rows
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: outListCol.implicitHeight
                    radius: 16
                    color: Qt.rgba(1, 1, 1, 0.068)

                    ColumnLayout {
                        id: outListCol
                        width: parent.width
                        spacing: 0

                        Repeater {
                            model: audioView.sinkModel
                            delegate: Item {
                                id: sRow
                                readonly property var obj: model.PulseObject
                                readonly property bool isDef: obj ? !!obj.default : false
                                Layout.fillWidth: true
                                Layout.preferredHeight: 52

                                Rectangle {
                                    visible: index > 0
                                    anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
                                    anchors.leftMargin: 58; anchors.rightMargin: 16; height: 1
                                    color: Qt.rgba(1, 1, 1, 0.06)
                                }

                                Rectangle {
                                    anchors.fill: parent
                                    topLeftRadius: index === 0 ? 16 : 0; topRightRadius: index === 0 ? 16 : 0
                                    bottomLeftRadius: audioView.sinkModel && index === audioView.sinkModel.count - 1 ? 16 : 0
                                    bottomRightRadius: audioView.sinkModel && index === audioView.sinkModel.count - 1 ? 16 : 0
                                    color: sRowMa.containsMouse ? Qt.rgba(1, 1, 1, 0.07) : (sRow.isDef ? Qt.rgba(0.56, 0.36, 0.85, 0.16) : "transparent")
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12; anchors.rightMargin: 14
                                    spacing: 12

                                    Rectangle {
                                        Layout.preferredWidth: 34; Layout.preferredHeight: 34; radius: 17
                                        color: sRow.isDef ? "#8E5CD9" : Qt.rgba(1, 1, 1, 0.10)
                                        Image {
                                            anchors.centerIn: parent
                                            source: audioView.iconBase + audioView.outputIcon(sRow.obj)
                                            width: 17; height: 17; sourceSize.width: 17; sourceSize.height: 17; smooth: true
                                        }
                                    }

                                    Text {
                                        text: sRow.obj ? (sRow.obj.description || sRow.obj.name) : "Output"
                                        color: sRow.isDef ? "#F7F6FC" : "#C6C1DE"
                                        font.family: "Adwaita Sans"
                                        font.pixelSize: 13
                                        font.weight: sRow.isDef ? Font.DemiBold : Font.Normal
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }

                                    Text {
                                        text: (sRow.obj && sRow.obj.muted) ? "Muted" : (audioView.volToPct(sRow.obj) + "%")
                                        color: (sRow.obj && sRow.obj.muted) ? "#F7A2B4" : "#9A95B5"
                                        font.family: "Adwaita Sans"
                                        font.pixelSize: 12
                                    }

                                    Image {
                                        visible: sRow.isDef
                                        source: audioView.iconBase + "cc-check.svg"
                                        Layout.preferredWidth: 15; Layout.preferredHeight: 15
                                        sourceSize.width: 15; sourceSize.height: 15; smooth: true
                                    }
                                }

                                MouseArea {
                                    id: sRowMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: if (sRow.obj) sRow.obj.default = true
                                }
                            }
                        }
                    }
                }
            }

            // --- MICROPHONE SECTION ---
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: 4
                    Layout.rightMargin: 4
                    Text {
                        text: "Microphone"
                        color: "#9D99B5"
                        font.family: "Adwaita Sans"
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        Layout.fillWidth: true
                    }
                    Text {
                        visible: audioView.defaultSource !== null
                        text: (audioView.defaultSource && audioView.defaultSource.muted) ? "Muted" : (micMonitor.available ? "Listening" : "Ready")
                        color: (audioView.defaultSource && audioView.defaultSource.muted) ? "#F7A2B4" : "#5CE0A4"
                        font.family: "Adwaita Sans"
                        font.pixelSize: 12
                    }
                }

                // Hero Microphone Capsule Slider
                PillSlider {
                    visible: audioView.defaultSource !== null
                    barHeight: 44
                    fontSize: 13
                    iconSource: audioView.iconBase + ((audioView.defaultSource && audioView.defaultSource.muted) ? "cc-mic-mute.svg" : "cc-mic.svg")
                    iconSourceDark: audioView.iconBase + "cc-mic-dark.svg"
                    label: audioView.defaultSource ? (audioView.defaultSource.description || "Microphone") : "Microphone"
                    value: Math.min(audioView.maxPct, audioView.volToPct(audioView.defaultSource))
                    valueText: (audioView.defaultSource && audioView.defaultSource.muted) ? "Muted" : (audioView.volToPct(audioView.defaultSource) + "%")
                    minValue: 0
                    maxValue: audioView.maxPct
                    boostMark: audioView.boostVolume ? 100 : -1
                    muted: !!(audioView.defaultSource && audioView.defaultSource.muted)
                    onIconClicked: audioView.micMuteRequested()
                    onValueChangedByUser: function(v) {
                        if (!audioView.defaultSource) return;
                        audioView.setObjPct(audioView.defaultSource, v);
                        if (v > 0) audioView.micUnmuteRequested();
                    }
                }

                // Live input meter bar
                Rectangle {
                    visible: audioView.defaultSource !== null
                    Layout.fillWidth: true
                    Layout.preferredHeight: 5
                    radius: 2.5
                    color: Qt.rgba(1, 1, 1, 0.08)
                    Rectangle {
                        height: parent.height
                        radius: 2.5
                        readonly property real lvl: (audioView.defaultSource && !audioView.defaultSource.muted && micMonitor.available)
                            ? Math.max(0, Math.min(1, Number(micMonitor.volume))) : 0
                        width: parent.width * lvl
                        color: lvl > 0.85 ? "#F46C88" : "#5CE0A4"
                        Behavior on width { NumberAnimation { duration: 60 } }
                    }
                }

                // Input device picker rows
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: micListCol.implicitHeight
                    radius: 16
                    color: Qt.rgba(1, 1, 1, 0.068)

                    ColumnLayout {
                        id: micListCol
                        width: parent.width
                        spacing: 0

                        Repeater {
                            model: audioView.sourceModel
                            delegate: Item {
                                id: mRow
                                readonly property var obj: model.PulseObject
                                readonly property bool isDef: obj ? !!obj.default : false
                                Layout.fillWidth: true
                                Layout.preferredHeight: 52

                                Rectangle {
                                    visible: index > 0
                                    anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
                                    anchors.leftMargin: 58; anchors.rightMargin: 16; height: 1
                                    color: Qt.rgba(1, 1, 1, 0.06)
                                }

                                Rectangle {
                                    anchors.fill: parent
                                    topLeftRadius: index === 0 ? 16 : 0; topRightRadius: index === 0 ? 16 : 0
                                    bottomLeftRadius: audioView.sourceModel && index === audioView.sourceModel.count - 1 ? 16 : 0
                                    bottomRightRadius: audioView.sourceModel && index === audioView.sourceModel.count - 1 ? 16 : 0
                                    color: mRowMa.containsMouse ? Qt.rgba(1, 1, 1, 0.07) : (mRow.isDef ? Qt.rgba(0.56, 0.36, 0.85, 0.16) : "transparent")
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12; anchors.rightMargin: 14
                                    spacing: 12

                                    Rectangle {
                                        Layout.preferredWidth: 34; Layout.preferredHeight: 34; radius: 17
                                        color: mRow.isDef ? "#8E5CD9" : Qt.rgba(1, 1, 1, 0.10)
                                        Image {
                                            anchors.centerIn: parent
                                            source: audioView.iconBase + "cc-mic.svg"
                                            width: 17; height: 17; sourceSize.width: 17; sourceSize.height: 17; smooth: true
                                        }
                                    }

                                    Text {
                                        text: mRow.obj ? (mRow.obj.description || mRow.obj.name) : "Microphone"
                                        color: mRow.isDef ? "#F7F6FC" : "#C6C1DE"
                                        font.family: "Adwaita Sans"
                                        font.pixelSize: 13
                                        font.weight: mRow.isDef ? Font.DemiBold : Font.Normal
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }

                                    Text {
                                        text: (mRow.obj && mRow.obj.muted) ? "Muted" : (audioView.volToPct(mRow.obj) + "%")
                                        color: (mRow.obj && mRow.obj.muted) ? "#F7A2B4" : "#9A95B5"
                                        font.family: "Adwaita Sans"
                                        font.pixelSize: 12
                                    }

                                    Image {
                                        visible: mRow.isDef
                                        source: audioView.iconBase + "cc-check.svg"
                                        Layout.preferredWidth: 15; Layout.preferredHeight: 15
                                        sourceSize.width: 15; sourceSize.height: 15; smooth: true
                                    }
                                }

                                MouseArea {
                                    id: mRowMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: if (mRow.obj) mRow.obj.default = true
                                }
                            }
                        }
                    }
                }
            }

            // --- COLLAPSIBLE HARDWARE PROFILES ---
            ColumnLayout {
                visible: audioView.cardModel && audioView.cardModel.count > 0
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 44
                    radius: 16
                    color: profHeadMa.containsMouse ? Qt.rgba(1, 1, 1, 0.11) : Qt.rgba(1, 1, 1, 0.07)
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 16
                        Text { text: "Hardware profiles"; color: "#D8D3EE"; font.family: "Adwaita Sans"; font.pixelSize: 13; font.weight: Font.Medium; Layout.fillWidth: true }
                        Image {
                            source: audioView.iconBase + "cc-chevron.svg"
                            Layout.preferredWidth: 14; Layout.preferredHeight: 14; sourceSize.width: 14; sourceSize.height: 14; smooth: true
                            rotation: audioView.profilesExpanded ? 90 : 0
                            Behavior on rotation { NumberAnimation { duration: 150 } }
                        }
                    }
                    MouseArea { id: profHeadMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: audioView.profilesExpanded = !audioView.profilesExpanded }
                }

                Rectangle {
                    visible: audioView.profilesExpanded
                    Layout.fillWidth: true
                    implicitHeight: profGroup.implicitHeight
                    radius: 16
                    color: Qt.rgba(1, 1, 1, 0.065)
                    clip: true

                    ColumnLayout {
                        id: profGroup
                        width: parent.width
                        spacing: 0
                        Repeater {
                            model: audioView.cardModel
                            delegate: ColumnLayout {
                                id: cardItem
                                readonly property var cardObj: model.PulseObject
                                readonly property var profiles: (cardObj && cardObj.profiles) ? cardObj.profiles : []
                                readonly property string cardLabel: {
                                    if (!cardObj) return "Device";
                                    if (cardObj.properties && cardObj.properties["device.description"]) return cardObj.properties["device.description"];
                                    if (cardObj.properties && cardObj.properties["device.product.name"]) return cardObj.properties["device.product.name"];
                                    return cardObj.name || "Device";
                                }
                                visible: profiles.length > 1
                                Layout.fillWidth: true
                                spacing: 0
                                Rectangle { visible: index > 0; Layout.fillWidth: true; Layout.leftMargin: 14; Layout.rightMargin: 14; Layout.preferredHeight: 1; color: Qt.rgba(1, 1, 1, 0.06) }
                                ColumnLayout {
                                    Layout.fillWidth: true; Layout.margins: 14; spacing: 8
                                    Text { text: cardItem.cardLabel; color: "#F7F6FC"; font.family: "Adwaita Sans"; font.pixelSize: 13; font.weight: Font.Medium; elide: Text.ElideRight; Layout.fillWidth: true }
                                    Repeater {
                                        model: cardItem.profiles.length
                                        delegate: Item {
                                            readonly property var prof: cardItem.profiles[index]
                                            readonly property bool isAct: cardItem.cardObj && Number(cardItem.cardObj.activeProfileIndex) === index
                                            readonly property bool isUnavail: prof && prof.availability === PA.Profile.Unavailable
                                            visible: !isUnavail || isAct
                                            Layout.fillWidth: true; Layout.preferredHeight: 32
                                            RowLayout {
                                                anchors.fill: parent
                                                Text { text: prof ? (prof.description || prof.name) : ""; color: isAct ? "#C5B8FF" : "#9D99B5"; font.family: "Adwaita Sans"; font.pixelSize: 12; elide: Text.ElideRight; Layout.fillWidth: true }
                                                Image { visible: isAct; source: audioView.iconBase + "cc-check.svg"; Layout.preferredWidth: 14; Layout.preferredHeight: 14; sourceSize.width: 14; sourceSize.height: 14; smooth: true }
                                            }
                                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: if (cardItem.cardObj) cardItem.cardObj.activeProfileIndex = index }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // === APPLICATIONS ===
    Flickable {
        visible: audioView.subTab === "apps"
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        contentWidth: width
        contentHeight: appsCol.implicitHeight + 8
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: appsCol
            width: parent.width
            spacing: 16

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8
                Text { Layout.leftMargin: 4; text: "Playback"; color: "#9D99B5"; font.family: "Adwaita Sans"; font.pixelSize: 12; font.weight: Font.Medium }

                Rectangle {
                    visible: !audioView.sinkInputModel || audioView.sinkInputModel.count === 0
                    Layout.fillWidth: true; Layout.preferredHeight: 68; radius: 16
                    color: Qt.rgba(1, 1, 1, 0.065)
                    Text { anchors.centerIn: parent; text: "No apps playing audio"; color: "#9692AD"; font.family: "Adwaita Sans"; font.pixelSize: 13 }
                }

                Repeater {
                    model: audioView.sinkInputModel
                    delegate: Rectangle {
                        id: siCard
                        readonly property var obj: model.PulseObject
                        readonly property int pct: audioView.volToPct(obj)
                        readonly property bool isMuted: obj ? !!obj.muted : false
                        readonly property int sIdx: obj ? Number(obj.index) : -1
                        readonly property bool pickerOpen: audioView.expandedStreamIndex === sIdx

                        Layout.fillWidth: true
                        implicitHeight: siInner.implicitHeight + 28
                        radius: 16
                        color: Qt.rgba(1, 1, 1, 0.075)

                        ColumnLayout {
                            id: siInner
                            anchors.fill: parent; anchors.margins: 14; spacing: 10

                            RowLayout {
                                Layout.fillWidth: true; spacing: 10
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 1
                                    Text { text: audioView.streamLabel(siCard.obj); color: "#F7F6FC"; font.family: "Adwaita Sans"; font.pixelSize: 13; font.weight: Font.DemiBold; elide: Text.ElideRight; Layout.fillWidth: true }
                                    Text { visible: audioView.streamSubLabel(siCard.obj) !== ""; text: audioView.streamSubLabel(siCard.obj); color: "#9A95B5"; font.family: "Adwaita Sans"; font.pixelSize: 11; elide: Text.ElideRight; Layout.fillWidth: true }
                                }
                                Rectangle {
                                    visible: audioView.sinkModel && audioView.sinkModel.count > 1
                                    height: 26; width: Math.min(144, rtLbl.implicitWidth + 18); radius: 13
                                    color: Qt.rgba(1, 1, 1, 0.09)
                                    Text { id: rtLbl; anchors.centerIn: parent; width: Math.min(implicitWidth, 126); elide: Text.ElideRight; text: audioView.sinkNameByIndex(siCard.obj ? siCard.obj.deviceIndex : -1) || "Output"; color: "#D2CEE8"; font.family: "Adwaita Sans"; font.pixelSize: 11 }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: audioView.expandedStreamIndex = siCard.pickerOpen ? -1 : siCard.sIdx }
                                }
                            }

                            PillSlider {
                                barHeight: 38
                                alwaysShowValue: true
                                iconSource: audioView.iconBase + (siCard.isMuted ? "vol-mute.svg" : "cc-vol.svg")
                                iconSourceDark: audioView.iconBase + "cc-vol-dark.svg"
                                value: Math.min(audioView.maxPct, siCard.pct)
                                valueText: siCard.isMuted ? "Muted" : (siCard.pct + "%")
                                minValue: 0; maxValue: audioView.maxPct
                                boostMark: audioView.boostVolume ? 100 : -1
                                muted: siCard.isMuted
                                onIconClicked: if (siCard.obj) siCard.obj.muted = !siCard.obj.muted
                                onValueChangedByUser: function(v) {
                                    if (!siCard.obj) return;
                                    audioView.setObjPct(siCard.obj, v);
                                    if (v > 0 && siCard.obj.muted) siCard.obj.muted = false;
                                }
                            }

                            ColumnLayout {
                                visible: siCard.pickerOpen
                                Layout.fillWidth: true; spacing: 2
                                Repeater {
                                    model: audioView.sinkModel
                                    delegate: Item {
                                        readonly property var ts: model.PulseObject
                                        readonly property bool act: siCard.obj && ts && Number(siCard.obj.deviceIndex) === Number(ts.index)
                                        Layout.fillWidth: true; Layout.preferredHeight: 32
                                        RowLayout {
                                            anchors.fill: parent
                                            Text { text: ts ? (ts.description || ts.name) : ""; color: act ? "#C5B8FF" : "#C6C1DE"; font.family: "Adwaita Sans"; font.pixelSize: 12; elide: Text.ElideRight; Layout.fillWidth: true }
                                            Image { visible: act; source: audioView.iconBase + "cc-check.svg"; Layout.preferredWidth: 14; Layout.preferredHeight: 14; sourceSize.width: 14; sourceSize.height: 14; smooth: true }
                                        }
                                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { if (siCard.obj && ts) siCard.obj.deviceIndex = ts.index; audioView.expandedStreamIndex = -1; } }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8
                Text { Layout.leftMargin: 4; text: "Recording"; color: "#9D99B5"; font.family: "Adwaita Sans"; font.pixelSize: 12; font.weight: Font.Medium }

                Rectangle {
                    visible: !audioView.sourceOutputModel || audioView.sourceOutputModel.count === 0
                    Layout.fillWidth: true; Layout.preferredHeight: 68; radius: 16
                    color: Qt.rgba(1, 1, 1, 0.065)
                    Text { anchors.centerIn: parent; text: "No apps using the microphone"; color: "#9692AD"; font.family: "Adwaita Sans"; font.pixelSize: 13 }
                }

                Repeater {
                    model: audioView.sourceOutputModel
                    delegate: Rectangle {
                        id: soCard
                        readonly property var obj: model.PulseObject
                        readonly property int pct: audioView.volToPct(obj)
                        readonly property bool isMuted: obj ? !!obj.muted : false

                        Layout.fillWidth: true
                        implicitHeight: soInner.implicitHeight + 28
                        radius: 18
                        color: Qt.rgba(0.95, 0.42, 0.53, 0.12)

                        ColumnLayout {
                            id: soInner
                            anchors.fill: parent; anchors.margins: 14; spacing: 10
                            RowLayout {
                                Layout.fillWidth: true; spacing: 8
                                Rectangle { Layout.preferredWidth: 8; Layout.preferredHeight: 8; radius: 4; color: soCard.isMuted ? "#8B86A6" : "#F46C88" }
                                Text { text: audioView.streamLabel(soCard.obj); color: "#F7F6FC"; font.family: "Adwaita Sans"; font.pixelSize: 13; font.weight: Font.DemiBold; elide: Text.ElideRight; Layout.fillWidth: true }
                            }
                            PillSlider {
                                barHeight: 38
                                alwaysShowValue: true
                                iconSource: audioView.iconBase + (soCard.isMuted ? "cc-mic-mute.svg" : "cc-mic.svg")
                                iconSourceDark: audioView.iconBase + "cc-mic-dark.svg"
                                value: Math.min(audioView.maxPct, soCard.pct)
                                valueText: soCard.isMuted ? "Muted" : (soCard.pct + "%")
                                minValue: 0; maxValue: audioView.maxPct
                                muted: soCard.isMuted
                                onIconClicked: if (soCard.obj) soCard.obj.muted = !soCard.obj.muted
                                onValueChangedByUser: function(v) {
                                    if (!soCard.obj) return;
                                    audioView.setObjPct(soCard.obj, v);
                                    if (v > 0 && soCard.obj.muted) soCard.obj.muted = false;
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
