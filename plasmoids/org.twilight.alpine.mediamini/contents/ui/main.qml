import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.plasma.private.clipboard as Clipboard
import org.kde.notificationmanager as NotificationManager

PlasmoidItem {
    id: root
    preferredRepresentation: compactRepresentation
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    toolTipMainText: ""
    toolTipSubText: ""

    // Live native KDE models powering our custom unified Clipboard & Notifications views
    Clipboard.HistoryModel { id: clipModel }

    NotificationManager.Notifications {
        id: notifModel
        showNotifications: true
        showExpired: true
        limit: 25
        groupMode: NotificationManager.Notifications.GroupDisabled
        sortMode: NotificationManager.Notifications.SortByDate
    }

    // Active view: "control" | "weather" | "calendar" | "power" | "connect" | "notifications" | "clipboard"
    property string activeTab: "control"
    property string tempText: "24°C"
    property string feelsText: "24°C"
    property int humidity: 48
    property int windKmh: 9
    property string weatherCond: "Clear Sky"
    property var dailyForecast: []

    property string mediaStatus: "Stopped"
    property bool wifiOn: true
    property string wifiSsid: "Connected"
    property bool btOn: false
    property int volPct: 50
    property bool muted: false
    property int brightPct: 80
    property int brightMax: 100
    property bool nightOn: false
    property bool dndOn: false
    property bool inhibitOn: false
    property string powerProfile: "balanced"
    property int batPct: 100
    property string batStatus: "Full"
    property var connectDevices: []

    readonly property bool anyDeviceReachable: {
        for (var i = 0; i < connectDevices.length; i++) {
            if (connectDevices[i].reachable) return true;
        }
        return false;
    }

    property string clockText: Qt.formatDateTime(new Date(), "ddd, MMM d HH:mm")
    property string fullClockSec: Qt.formatDateTime(new Date(), "HH:mm:ss")
    property string headerDateStr: Qt.formatDateTime(new Date(), "dddd, d MMMM")
    property string fullDateLong: Qt.formatDateTime(new Date(), "dddd, d MMMM yyyy")
    property int calYear: new Date().getFullYear()
    property int calMonth: new Date().getMonth()

    readonly property string lightCmd: "python3 " + Qt.resolvedUrl("../scripts/light_status.py").toString().replace("file://", "")
    readonly property string fullCmd: "python3 " + Qt.resolvedUrl("../scripts/status.py").toString().replace("file://", "")
    readonly property string inhibitScript: "python3 " + Qt.resolvedUrl("../scripts/inhibit_toggle.py").toString().replace("file://", "")
    readonly property string iconBase: "file://" + Qt.resolvedUrl("../icons/").toString().replace("file://", "")

    function openTab(tabName) {
        if (root.expanded && root.activeTab === tabName) {
            root.expanded = false;
        } else {
            root.activeTab = tabName;
            root.expanded = true;
            fullStatusSrc.connectSource(root.fullCmd);
        }
    }

    function batteryLabel(st) {
        if (st === "Full" || st === "Not charging") return "Fully charged";
        if (st === "Charging") return "Charging";
        return "On battery";
    }

    function batteryFillColor() {
        if (root.batStatus === "Charging") return "#5CE0A4";
        if (root.batPct <= 20) return "#F46C88";
        return "#EAEBF8";
    }

    function profileLabel(p) {
        if (p === "power-saver") return "Power Saver";
        if (p === "performance") return "Performance";
        return "Balanced";
    }

    function calendarCells(y, m) {
        var first = new Date(y, m, 1).getDay();
        var daysInMonth = new Date(y, m + 1, 0).getDate();
        var today = new Date();
        var isCur = (today.getFullYear() === y && today.getMonth() === m);
        var cells = [];
        for (var i = 0; i < first; i++) cells.push({"day": "", "today": false});
        for (var d = 1; d <= daysInMonth; d++) cells.push({"day": String(d), "today": isCur && d === today.getDate()});
        return cells;
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: {
            var now = new Date();
            root.clockText = Qt.formatDateTime(now, "ddd, MMM d HH:mm");
            root.fullClockSec = Qt.formatDateTime(now, "HH:mm:ss");
            root.headerDateStr = Qt.formatDateTime(now, "dddd, d MMMM");
            root.fullDateLong = Qt.formatDateTime(now, "dddd, d MMMM yyyy");
        }
    }

    // Permanently hide keep-alive stock applets (notifications & clipboard) so
    // they NEVER pop up a duplicate grey bell when a notification arrives,
    // while keeping org.freedesktop.Notifications and Meta+V Klipper 100% live.
    Timer {
        interval: 500
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            if (Plasmoid.containment && Plasmoid.containment.corona && Plasmoid.containment.corona.editMode) return;
            var p = root.parent;
            while (p && !(p instanceof GridLayout)) {
                p = p.parent;
            }
            if (!p || !p.children) return;
            for (var i = 0; i < p.children.length; i++) {
                var ch = p.children[i];
                var pname = ch && ch.applet && ch.applet.plasmoid ? ch.applet.plasmoid.pluginName : "";
                if (pname === "org.kde.plasma.notifications" || pname === "org.kde.plasma.clipboard") {
                    ch.visible = false;
                    ch.width = 0;
                    if (ch.Layout) {
                        ch.Layout.minimumWidth = 0;
                        ch.Layout.preferredWidth = 0;
                        ch.Layout.maximumWidth = 0;
                    }
                    ch.applet.plasmoid.status = PlasmaCore.Types.HiddenStatus;
                }
            }
        }
    }

    Plasma5Support.DataSource {
        id: lightSrc
        engine: "executable"
        connectedSources: [root.lightCmd]
        interval: 8000
        onNewData: function(src, data) {
            if (!data || !data.stdout) return;
            try {
                var d = JSON.parse(data.stdout.trim());
                root.tempText = d.temp;
                root.mediaStatus = d.media;
                root.batPct = d.bat;
                root.batStatus = d.bat_status;
                root.dndOn = d.dnd;
                if (d.inhibit_on !== undefined) root.inhibitOn = !!d.inhibit_on;
            } catch (e) {}
        }
    }

    Plasma5Support.DataSource {
        id: fullStatusSrc
        engine: "executable"
        onNewData: function(src, data) {
            disconnectSource(src);
            if (!data || !data.stdout) return;
            try {
                var d = JSON.parse(data.stdout.trim());
                if (d.weather) {
                    root.tempText = d.weather.temp;
                    root.feelsText = d.weather.feels;
                    root.humidity = d.weather.humidity;
                    root.windKmh = d.weather.wind;
                    root.weatherCond = d.weather.cond;
                    root.dailyForecast = d.weather.daily || [];
                }
                root.mediaStatus = d.media;
                root.wifiOn = d.wifi_on;
                root.wifiSsid = d.wifi_ssid;
                root.btOn = d.bt_on;
                root.volPct = d.vol;
                root.muted = d.muted;
                root.brightPct = d.bright;
                root.brightMax = d.bright_max;
                root.nightOn = d.night_on;
                root.dndOn = d.dnd;
                if (d.inhibit_on !== undefined) root.inhibitOn = !!d.inhibit_on;
                root.powerProfile = d.power_profile || "balanced";
                root.batPct = d.bat;
                root.batStatus = d.bat_status;
                root.connectDevices = d.devices || [];
            } catch (e) {}
        }
    }

    Plasma5Support.DataSource {
        id: cmdExec
        engine: "executable"
        onNewData: function(src, data) { disconnectSource(src); }
    }

    function run(c) { cmdExec.connectSource(c); }

    // Reusable minimal borderless hover/active feedback for top-bar icons (no bulky box!)
    component BarIconBtn: Item {
        id: bib
        property string iconFile: ""
        property int iconSize: 16
        property bool activeHighlight: false
        property bool mutedIcon: false
        property bool showDot: false
        property color dotColor: "#C494FF"
        signal clicked(int btn)
        signal scrolled(int deltaY)

        implicitWidth: 28
        implicitHeight: 32

        Image {
            anchors.centerIn: parent
            source: root.iconBase + bib.iconFile
            width: bib.iconSize; height: bib.iconSize
            sourceSize.width: bib.iconSize; sourceSize.height: bib.iconSize
            smooth: true
            scale: bibMa.pressed ? 0.94 : (bibMa.containsMouse ? 1.08 : 1.0)
            opacity: bib.mutedIcon ? 0.48 : ((bibMa.containsMouse || (bib.activeHighlight && root.expanded)) ? 1.0 : 0.84)
            Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: 110 } }
        }

        Rectangle {
            visible: bib.activeHighlight && root.expanded
            width: 14; height: 2; radius: 1
            color: "#C9A6FF"
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 2
            anchors.horizontalCenter: parent.horizontalCenter
        }

        Rectangle {
            visible: bib.showDot
            width: 6; height: 6; radius: 3
            color: bib.dotColor
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.topMargin: 4
            anchors.rightMargin: 3
        }

        MouseArea {
            id: bibMa
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: function(m) { bib.clicked(m.button); }
            onWheel: function(w) { bib.scrolled(w.angleDelta.y); }
        }
    }

    // Reusable sleek Control Centre Pill Slider
    component PillSlider: Item {
        id: ps
        property int value: 50
        property int minValue: 0
        property int maxValue: 100
        signal valueChangedByUser(int newVal)

        Layout.fillWidth: true
        Layout.preferredHeight: 28

        Rectangle {
            id: track
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            height: 24
            radius: 12
            color: "#222130"

            Rectangle {
                height: parent.height
                radius: 12
                width: Math.max(24, parent.width * Math.max(0, Math.min(1, (ps.value - ps.minValue) / Math.max(1, ps.maxValue - ps.minValue))))
                color: Qt.rgba(0.76, 0.58, 1.0, 0.24)
            }

            Rectangle {
                width: 24; height: 24; radius: 12
                color: "#FFFFFF"
                x: Math.max(0, Math.min(track.width - width, (track.width - width) * ((ps.value - ps.minValue) / Math.max(1, ps.maxValue - ps.minValue))))
                anchors.verticalCenter: parent.verticalCenter
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            function updateFromX(mx) {
                var ratio = Math.max(0, Math.min(1, (mx - 12) / Math.max(1, width - 24)));
                var nv = Math.round(ps.minValue + ratio * (ps.maxValue - ps.minValue));
                if (nv !== ps.value) {
                    ps.value = nv;
                    ps.valueChangedByUser(nv);
                }
            }
            onPressed: function(m) { updateFromX(m.x); }
            onPositionChanged: function(m) { if (pressed) updateFromX(m.x); }
        }
    }

    // Reusable 2x2 Control Centre Tile
    component FeatureTile: Rectangle {
        id: ft
        property bool active: false
        property string title: ""
        property string subtitle: ""
        property string iconActive: ""
        property string iconInactive: ""
        property bool mutedTitle: false
        signal tileClicked()
        signal chevronClicked()

        Layout.fillWidth: true
        Layout.preferredHeight: 112
        radius: 18
        color: tileMa.containsMouse ? "#201F30" : "#181724"
        border.width: 1
        border.color: tileMa.containsMouse ? Qt.rgba(0.76, 0.58, 1.0, 0.30) : Qt.rgba(1, 1, 1, 0.05)

        MouseArea {
            id: tileMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: ft.tileClicked()
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 16
            spacing: 10

            RowLayout {
                Layout.fillWidth: true

                Rectangle {
                    Layout.preferredWidth: 40
                    Layout.preferredHeight: 40
                    radius: 20
                    color: ft.active ? "#CFA0FF" : "#292838"
                    Behavior on color { ColorAnimation { duration: 150 } }

                    Image {
                        anchors.centerIn: parent
                        source: root.iconBase + (ft.active ? ft.iconActive : ft.iconInactive)
                        width: 20; height: 20; sourceSize.width: 20; sourceSize.height: 20; smooth: true
                    }
                }

                Item { Layout.fillWidth: true }

                Item {
                    Layout.preferredWidth: 22
                    Layout.preferredHeight: 22
                    Image {
                        anchors.centerIn: parent
                        source: root.iconBase + "cc-chevron.svg"
                        width: 16; height: 16; sourceSize.width: 16; sourceSize.height: 16; smooth: true
                        opacity: chevMa.containsMouse ? 1.0 : 0.7
                    }
                    MouseArea {
                        id: chevMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ft.chevronClicked()
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text {
                    text: ft.title
                    color: ft.mutedTitle ? "#A8A4BE" : "#F4F5FC"
                    font.family: "Adwaita Sans"; font.pixelSize: 15
                    font.weight: ft.mutedTitle ? Font.Medium : Font.DemiBold
                    elide: Text.ElideRight; Layout.fillWidth: true
                }
                Text {
                    text: ft.subtitle
                    color: ft.mutedTitle ? "#7D7996" : "#A6A2C0"
                    font.family: "Adwaita Sans"; font.pixelSize: 13
                    elide: Text.ElideRight; Layout.fillWidth: true
                }
            }
        }
    }

    // Reusable compact header for sub-views (Power / Connect / Alerts / Clipboard)
    component SubHeader: RowLayout {
        id: sh
        property string titleText: ""
        property string subtitleText: ""
        property string rightIcon: ""
        signal rightClicked()

        Layout.fillWidth: true
        spacing: 12

        Item {
            Layout.preferredWidth: 32
            Layout.preferredHeight: 32
            Layout.alignment: Qt.AlignVCenter
            Rectangle { anchors.fill: parent; radius: 9; color: backMa.containsMouse ? Qt.rgba(0.80, 0.65, 1.0, 0.16) : "transparent"; Behavior on color { ColorAnimation { duration: 120 } } }
            Image { anchors.centerIn: parent; source: root.iconBase + "cc-back.svg"; width: 16; height: 16; sourceSize.width: 16; sourceSize.height: 16; smooth: true; opacity: backMa.containsMouse ? 1.0 : 0.85 }
            MouseArea { id: backMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.activeTab = "control" }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 1
            Text { text: sh.titleText; color: "#F6F7FD"; font.family: "Adwaita Sans"; font.pixelSize: 19; font.weight: Font.Bold; Layout.fillWidth: true; elide: Text.ElideRight }
            Text { text: sh.subtitleText; color: "#A4A0BE"; font.family: "Adwaita Sans"; font.pixelSize: 12; Layout.fillWidth: true; elide: Text.ElideRight }
        }

        Item {
            visible: sh.rightIcon !== ""
            Layout.preferredWidth: 32
            Layout.preferredHeight: 32
            Layout.alignment: Qt.AlignVCenter
            Rectangle { anchors.fill: parent; radius: 9; color: rMa.containsMouse ? "#242236" : "transparent" }
            Image { anchors.centerIn: parent; source: sh.rightIcon !== "" ? (root.iconBase + sh.rightIcon) : ""; width: 18; height: 18; sourceSize.width: 18; sourceSize.height: 18; smooth: true; opacity: rMa.containsMouse ? 1.0 : 0.8 }
            MouseArea { id: rMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: sh.rightClicked() }
        }
    }

    // =========================================================================
    // UNIFIED TOP-RIGHT BAR (100% matching stroke, size, color, font & rhythm!)
    // =========================================================================
    compactRepresentation: Item {
        Layout.minimumWidth: barRow.implicitWidth + 4
        Layout.preferredWidth: barRow.implicitWidth + 6
        Layout.fillHeight: true

        RowLayout {
            id: barRow
            anchors.centerIn: parent
            spacing: 6

            // Media Trio (21px glyphs)
            RowLayout {
                spacing: 2
                BarIconBtn { iconFile: "prev.svg"; iconSize: 21; implicitWidth: 28; implicitHeight: 36; onClicked: root.run("playerctl previous") }
                BarIconBtn {
                    iconFile: root.mediaStatus === "Playing" ? "pause.svg" : "play.svg"
                    iconSize: 20; implicitWidth: 28; implicitHeight: 36
                    onClicked: {
                        root.mediaStatus = root.mediaStatus === "Playing" ? "Paused" : "Playing";
                        root.run("playerctl play-pause");
                    }
                }
                BarIconBtn { iconFile: "next.svg"; iconSize: 21; implicitWidth: 28; implicitHeight: 36; onClicked: root.run("playerctl next") }
            }

            // Hairline divider
            Item {
                implicitWidth: 8; implicitHeight: 18
                Rectangle { anchors.centerIn: parent; width: 1; height: 17; color: Qt.rgba(0.86, 0.84, 0.96, 0.24) }
            }

            // Weather (Moon + Temp, no box highlight)
            Item {
                implicitWidth: wRow.implicitWidth + 10
                implicitHeight: 36
                RowLayout {
                    id: wRow
                    anchors.centerIn: parent
                    spacing: 6
                    opacity: (wMa.containsMouse || (root.activeTab === "weather" && root.expanded)) ? 1.0 : 0.88
                    Behavior on opacity { NumberAnimation { duration: 110 } }
                    Image { source: root.iconBase + "moon.svg"; width: 22; height: 22; sourceSize.width: 22; sourceSize.height: 22; smooth: true; Layout.alignment: Qt.AlignVCenter }
                    Text {
                        text: root.tempText
                        color: (root.activeTab === "weather" && root.expanded) ? "#DFC7FF" : (wMa.containsMouse ? "#FFFFFF" : "#F0F2FA")
                        font.family: "Adwaita Sans"; font.pixelSize: 17; font.weight: Font.Medium; Layout.alignment: Qt.AlignVCenter
                        Behavior on color { ColorAnimation { duration: 110 } }
                    }
                }
                Rectangle {
                    visible: root.activeTab === "weather" && root.expanded
                    width: wRow.implicitWidth - 4; height: 2; radius: 1
                    color: "#C9A6FF"
                    anchors.bottom: parent.bottom; anchors.bottomMargin: 2; anchors.horizontalCenter: parent.horizontalCenter
                }
                MouseArea { id: wMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.openTab("weather") }
            }

            // Wi-Fi
            BarIconBtn {
                iconFile: "wifi.svg"; iconSize: 22; implicitWidth: 32; implicitHeight: 36
                activeHighlight: root.activeTab === "control"
                mutedIcon: !root.wifiOn
                onClicked: root.openTab("control")
            }

            // Volume
            BarIconBtn {
                iconFile: root.muted ? "vol-mute.svg" : "vol.svg"; iconSize: 22; implicitWidth: 32; implicitHeight: 36
                onClicked: function(btn) {
                    if (btn === Qt.RightButton) {
                        root.muted = !root.muted;
                        root.run("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle");
                    } else {
                        root.openTab("control");
                    }
                }
                onScrolled: function(dy) {
                    if (dy > 0) root.run("wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 5%+");
                    else root.run("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-");
                }
            }

            // Scaled Uniform Outline Battery (26x14 matching 22px icons, no box highlight)
            Item {
                implicitWidth: 36
                implicitHeight: 36
                Row {
                    anchors.centerIn: parent
                    spacing: 2
                    scale: batMa.pressed ? 0.94 : (batMa.containsMouse ? 1.06 : 1.0)
                    opacity: (batMa.containsMouse || (root.activeTab === "power" && root.expanded)) ? 1.0 : 0.88
                    Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                    Behavior on opacity { NumberAnimation { duration: 110 } }
                    Rectangle {
                        width: 26; height: 14; radius: 3.5
                        color: "transparent"
                        border.width: 1.8
                        border.color: root.batStatus === "Charging" ? "#5CE0A4" : (root.batPct <= 20 ? "#F46C88" : "#EAEBF8")
                        Rectangle {
                            anchors.left: parent.left; anchors.leftMargin: 3
                            anchors.verticalCenter: parent.verticalCenter
                            height: 8; radius: 1.4
                            width: Math.max(2, Math.round(20 * Math.max(0, Math.min(100, root.batPct)) / 100))
                            color: root.batteryFillColor()
                        }
                    }
                    Rectangle {
                        width: 2.5; height: 6; radius: 1
                        anchors.verticalCenter: parent.verticalCenter
                        color: root.batStatus === "Charging" ? "#5CE0A4" : (root.batPct <= 20 ? "#F46C88" : "#EAEBF8")
                    }
                }
                Rectangle {
                    visible: root.inhibitOn
                    width: 6; height: 6; radius: 3
                    color: "#CFA0FF"
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.topMargin: 5
                    anchors.rightMargin: 1
                }
                Rectangle {
                    visible: root.activeTab === "power" && root.expanded
                    width: 16; height: 2; radius: 1
                    color: "#C9A6FF"
                    anchors.bottom: parent.bottom; anchors.bottomMargin: 2; anchors.horizontalCenter: parent.horizontalCenter
                }
                MouseArea { id: batMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.openTab("power") }
            }

            // KDE Connect
            BarIconBtn {
                iconFile: "tb-phone.svg"; iconSize: 22; implicitWidth: 30; implicitHeight: 36
                activeHighlight: root.activeTab === "connect"
                showDot: root.anyDeviceReachable
                dotColor: "#5CE0A4"
                onClicked: root.openTab("connect")
            }

            // Notifications
            BarIconBtn {
                iconFile: root.dndOn ? "tb-bell-off.svg" : "tb-bell.svg"; iconSize: 22; implicitWidth: 30; implicitHeight: 36
                activeHighlight: root.activeTab === "notifications"
                showDot: !root.dndOn && notifModel.unreadNotificationsCount > 0
                dotColor: "#C494FF"
                onClicked: function(btn) {
                    if (btn === Qt.RightButton) {
                        root.dndOn = !root.dndOn;
                        root.run("qdbus6 org.kde.kglobalaccel /component/plasmashell invokeShortcut 'toggle do not disturb'");
                    } else {
                        root.openTab("notifications");
                    }
                }
            }

            // Clipboard
            BarIconBtn {
                iconFile: "tb-clip.svg"; iconSize: 22; implicitWidth: 30; implicitHeight: 36
                activeHighlight: root.activeTab === "clipboard"
                onClicked: root.openTab("clipboard")
            }

            // Unified Clock (17px matching 32°C, no box highlight)
            Item {
                implicitWidth: clkLbl.implicitWidth + 10
                implicitHeight: 36
                Text {
                    id: clkLbl
                    anchors.centerIn: parent
                    text: root.clockText
                    color: (root.activeTab === "calendar" && root.expanded) ? "#DFC7FF" : (clkMa.containsMouse ? "#FFFFFF" : "#F0F2FA")
                    Behavior on color { ColorAnimation { duration: 110 } }
                    font.family: "Adwaita Sans"
                    font.pixelSize: 17
                    font.weight: Font.Medium
                }
                Rectangle {
                    visible: root.activeTab === "calendar" && root.expanded
                    width: clkLbl.implicitWidth - 12; height: 2; radius: 1
                    color: "#C9A6FF"
                    anchors.bottom: parent.bottom; anchors.bottomMargin: 2; anchors.horizontalCenter: parent.horizontalCenter
                }
                MouseArea { id: clkMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.openTab("calendar") }
            }
        }
    }

    // =========================================================================
    // UNIFIED POPUP (Sleek #100F19 Twilight Lavender Control Centre System)
    // =========================================================================
    fullRepresentation: Item {
        Layout.minimumWidth: 380
        Layout.minimumHeight: 540
        Layout.preferredWidth: 400
        Layout.preferredHeight: (root.activeTab === "control" || root.activeTab === "weather" || root.activeTab === "calendar" || root.activeTab === "clipboard") ? 580 : 480

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 14
            spacing: 16

            // === SHARED HEADER + TABS FOR Control / Weather / Calendar ===
            ColumnLayout {
                visible: root.activeTab === "control" || root.activeTab === "weather" || root.activeTab === "calendar"
                Layout.fillWidth: true
                spacing: 16

                RowLayout {
                    Layout.fillWidth: true
                    ColumnLayout {
                        spacing: 3
                        Text { text: "Control Centre"; color: "#F6F7FD"; font.family: "Adwaita Sans"; font.pixelSize: 20; font.weight: Font.Bold }
                        Text { text: root.headerDateStr; color: "#A4A0BE"; font.family: "Adwaita Sans"; font.pixelSize: 13 }
                    }
                    Item { Layout.fillWidth: true }
                    Item {
                        Layout.preferredWidth: 32
                        Layout.preferredHeight: 32
                        Image { anchors.centerIn: parent; source: root.iconBase + "cc-sliders.svg"; width: 20; height: 20; sourceSize.width: 20; sourceSize.height: 20; smooth: true; opacity: topSetMa.containsMouse ? 1.0 : 0.78 }
                        MouseArea { id: topSetMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { root.expanded = false; root.run("nohup systemsettings >/dev/null 2>&1 &"); } }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true; Layout.preferredHeight: 44; radius: 13; color: "#090810"
                    RowLayout {
                        anchors.fill: parent; anchors.margins: 4; spacing: 4
                        Repeater {
                            model: [{"id": "control", "label": "Control"}, {"id": "weather", "label": "Weather"}, {"id": "calendar", "label": "Calendar"}]
                            Rectangle {
                                Layout.fillWidth: true; Layout.fillHeight: true; radius: 10
                                color: root.activeTab === modelData.id ? "#252236" : "transparent"
                                Text { anchors.centerIn: parent; text: modelData.label; color: root.activeTab === modelData.id ? "#C494FF" : "#A09CB8"; font.family: "Adwaita Sans"; font.pixelSize: 14; font.weight: Font.Medium }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.activeTab = modelData.id }
                            }
                        }
                    }
                }
            }

            // === TAB: CONTROL CENTRE ===
            ColumnLayout {
                visible: root.activeTab === "control"
                Layout.fillWidth: true; Layout.fillHeight: true; spacing: 16

                GridLayout {
                    Layout.fillWidth: true; columns: 2; columnSpacing: 12; rowSpacing: 12
                    FeatureTile {
                        active: root.wifiOn; title: "Wi-Fi"; subtitle: root.wifiOn ? root.wifiSsid : "Disabled"
                        iconActive: "cc-wifi-dark.svg"; iconInactive: "cc-wifi-light.svg"
                        onTileClicked: { root.wifiOn = !root.wifiOn; root.run("nmcli radio wifi " + (root.wifiOn ? "on" : "off")); }
                        onChevronClicked: { root.expanded = false; root.run("nohup kcmshell6 kcm_networkmanagement >/dev/null 2>&1 &"); }
                    }
                    FeatureTile {
                        active: root.btOn; title: "Bluetooth"; subtitle: root.btOn ? "Active" : "Disabled"
                        iconActive: "cc-bt-dark.svg"; iconInactive: "cc-bt-light.svg"
                        onTileClicked: { root.btOn = !root.btOn; root.run("bluetoothctl power " + (root.btOn ? "on" : "off")); }
                        onChevronClicked: { root.expanded = false; root.run("nohup kcmshell6 kcm_bluetooth >/dev/null 2>&1 &"); }
                    }
                    FeatureTile {
                        active: root.nightOn; title: "Night Light"; subtitle: root.nightOn ? "Enabled" : "Disabled"
                        iconActive: "cc-moon-dark.svg"; iconInactive: "cc-moon-light.svg"
                        onTileClicked: { root.nightOn = !root.nightOn; root.run("qdbus6 org.kde.kglobalaccel /component/kwin invokeShortcut 'Toggle Night Color'"); }
                        onChevronClicked: { root.expanded = false; root.run("nohup kcmshell6 kcm_nightlight >/dev/null 2>&1 &"); }
                    }
                    FeatureTile {
                        active: false; mutedTitle: true; title: "Settings"; subtitle: "System preferences"
                        iconActive: "cc-gear.svg"; iconInactive: "cc-gear.svg"
                        onTileClicked: { root.expanded = false; root.run("nohup systemsettings >/dev/null 2>&1 &"); }
                        onChevronClicked: { root.expanded = false; root.run("nohup systemsettings >/dev/null 2>&1 &"); }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true; spacing: 8
                    RowLayout {
                        Layout.fillWidth: true; spacing: 8
                        Image { source: root.iconBase + "cc-vol.svg"; width: 16; height: 16; sourceSize.width: 16; sourceSize.height: 16; smooth: true }
                        Text { text: root.muted ? "Volume (Muted)" : "Volume"; color: "#EAEBF8"; font.family: "Adwaita Sans"; font.pixelSize: 14; font.weight: Font.Medium; Layout.fillWidth: true }
                        Text { text: root.volPct + "%"; color: "#C494FF"; font.family: "Adwaita Sans"; font.pixelSize: 14; font.weight: Font.Medium }
                    }
                    PillSlider {
                        value: root.volPct; minValue: 0; maxValue: 100
                        onValueChangedByUser: function(v) { root.volPct = v; root.run("wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ " + (v / 100.0).toFixed(2)); }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true; spacing: 8
                    RowLayout {
                        Layout.fillWidth: true; spacing: 8
                        Image { source: root.iconBase + "cc-sun.svg"; width: 16; height: 16; sourceSize.width: 16; sourceSize.height: 16; smooth: true }
                        Text { text: "Brightness"; color: "#EAEBF8"; font.family: "Adwaita Sans"; font.pixelSize: 14; font.weight: Font.Medium; Layout.fillWidth: true }
                        Text { text: root.brightPct + "%"; color: "#C494FF"; font.family: "Adwaita Sans"; font.pixelSize: 14; font.weight: Font.Medium }
                    }
                    PillSlider {
                        value: root.brightPct; minValue: 5; maxValue: 100
                        onValueChangedByUser: function(v) {
                            root.brightPct = v;
                            var target = Math.max(1, Math.round((v / 100.0) * root.brightMax));
                            root.run("qdbus6 org.kde.Solid.PowerManagement /org/kde/Solid/PowerManagement/Actions/BrightnessControl setBrightness " + target);
                        }
                    }
                }

                Item { Layout.fillHeight: true }
                Rectangle { Layout.fillWidth: true; height: 1; color: "#222132" }

                RowLayout {
                    Layout.fillWidth: true; spacing: 12
                    Item {
                        implicitWidth: batFooterRow.implicitWidth; implicitHeight: 36
                        RowLayout {
                            id: batFooterRow; anchors.verticalCenter: parent.verticalCenter; spacing: 12
                            Image { source: root.iconBase + "cc-bat-green.svg"; width: 24; height: 14; sourceSize.width: 24; sourceSize.height: 14; smooth: true }
                            ColumnLayout {
                                spacing: 1
                                Text { text: root.batPct + "%"; color: "#F6F7FD"; font.family: "Adwaita Sans"; font.pixelSize: 15; font.weight: Font.Bold }
                                Text { text: root.batteryLabel(root.batStatus); color: "#9C98B8"; font.family: "Adwaita Sans"; font.pixelSize: 12 }
                            }
                        }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.activeTab = "power" }
                    }
                    Item { Layout.fillWidth: true }
                    Rectangle {
                        Layout.preferredWidth: 38
                        Layout.preferredHeight: 38
                        radius: 11
                        color: root.muted ? "#CFA0FF" : (muteBtnMa.containsMouse ? "#2B293D" : "#222130")
                        Image { anchors.centerIn: parent; source: root.iconBase + (root.muted ? "vol-mute.svg" : "cc-vol.svg"); width: 17; height: 17; sourceSize.width: 17; sourceSize.height: 17; smooth: true }
                        MouseArea { id: muteBtnMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { root.muted = !root.muted; root.run("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"); } }
                    }
                    Item {
                        Layout.preferredWidth: 34
                        Layout.preferredHeight: 34
                        Image { anchors.centerIn: parent; source: root.iconBase + "cc-power.svg"; width: 19; height: 19; sourceSize.width: 19; sourceSize.height: 19; smooth: true; opacity: pwrMa.containsMouse ? 1.0 : 0.78 }
                        MouseArea { id: pwrMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { root.expanded = false; root.run("qdbus6 org.kde.LogoutPrompt /LogoutPrompt promptAll"); } }
                    }
                }
            }

            // === TAB: WEATHER ===
            ColumnLayout {
                visible: root.activeTab === "weather"
                Layout.fillWidth: true; Layout.fillHeight: true; spacing: 16

                Rectangle {
                    Layout.fillWidth: true; Layout.preferredHeight: 132; radius: 18; color: "#181724"
                    border.width: 1; border.color: Qt.rgba(0.76, 0.58, 1.0, 0.25)
                    RowLayout {
                        anchors.fill: parent; anchors.margins: 20; spacing: 14
                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 3
                            Text { text: "LOCAL WEATHER"; color: "#C494FF"; font.family: "Adwaita Sans"; font.pixelSize: 11; font.weight: Font.DemiBold; font.letterSpacing: 2 }
                            Text { text: root.tempText; color: "#F6F7FD"; font.family: "Adwaita Sans"; font.pixelSize: 48; font.weight: Font.Medium }
                            Text { text: root.weatherCond; color: "#D4D0EC"; font.family: "Adwaita Sans"; font.pixelSize: 14 }
                        }
                        ColumnLayout {
                            spacing: 8
                            Text { text: "Feels: " + root.feelsText; color: "#C5C0DE"; font.family: "Adwaita Mono"; font.pixelSize: 13 }
                            Text { text: "Humidity: " + root.humidity + "%"; color: "#C5C0DE"; font.family: "Adwaita Mono"; font.pixelSize: 13 }
                            Text { text: "Wind: " + root.windKmh + " km/h"; color: "#C5C0DE"; font.family: "Adwaita Mono"; font.pixelSize: 13 }
                        }
                    }
                }

                Text { text: "5-DAY FORECAST"; color: "#9C96B8"; font.family: "Adwaita Sans"; font.pixelSize: 12; font.weight: Font.DemiBold; font.letterSpacing: 2 }

                Rectangle {
                    Layout.fillWidth: true; Layout.preferredHeight: 220; radius: 18; color: "#181724"
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 18; spacing: 12
                        Repeater {
                            model: root.dailyForecast
                            RowLayout {
                                Layout.fillWidth: true
                                Text { text: modelData.date; color: "#ECEEFB"; font.family: "Adwaita Mono"; font.pixelSize: 13; Layout.preferredWidth: 62 }
                                Text { text: modelData.cond; color: "#B2ACC8"; font.family: "Adwaita Sans"; font.pixelSize: 13; Layout.fillWidth: true }
                                Text { text: modelData.lo + "° / " + modelData.hi + "°"; color: "#C494FF"; font.family: "Adwaita Mono"; font.pixelSize: 13 }
                            }
                        }
                    }
                }

                Item { Layout.fillHeight: true }
            }

            // === TAB: CALENDAR ===
            ColumnLayout {
                visible: root.activeTab === "calendar"
                Layout.fillWidth: true; Layout.fillHeight: true; spacing: 14

                Rectangle {
                    Layout.fillWidth: true; Layout.preferredHeight: 88; radius: 18; color: "#181724"
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 18; spacing: 3
                        Text { text: root.fullClockSec; color: "#F6F7FD"; font.family: "Adwaita Mono"; font.pixelSize: 32; font.weight: Font.Medium }
                        Text { text: root.fullDateLong; color: "#C494FF"; font.family: "Adwaita Sans"; font.pixelSize: 13; font.weight: Font.Medium }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true; Layout.fillHeight: true; radius: 18; color: "#181724"
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 18; spacing: 12
                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                text: "<"; color: "#C494FF"; font.pixelSize: 18; font.weight: Font.Bold
                                MouseArea { anchors.fill: parent; anchors.margins: -8; cursorShape: Qt.PointingHandCursor; onClicked: { if (root.calMonth === 0) { root.calMonth = 11; root.calYear -= 1; } else root.calMonth -= 1; } }
                            }
                            Text { Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter; text: Qt.formatDate(new Date(root.calYear, root.calMonth, 1), "MMMM yyyy"); color: "#F2F4FC"; font.family: "Adwaita Sans"; font.pixelSize: 15; font.weight: Font.DemiBold }
                            Text {
                                text: ">"; color: "#C494FF"; font.pixelSize: 18; font.weight: Font.Bold
                                MouseArea { anchors.fill: parent; anchors.margins: -8; cursorShape: Qt.PointingHandCursor; onClicked: { if (root.calMonth === 11) { root.calMonth = 0; root.calYear += 1; } else root.calMonth += 1; } }
                            }
                        }
                        GridLayout {
                            Layout.fillWidth: true; columns: 7; columnSpacing: 6; rowSpacing: 6
                            Repeater {
                                model: ["Su", "Mo", "Tu", "We", "Th", "Fr", "Sa"]
                                Text { Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter; text: modelData; color: "#8E88AC"; font.family: "Adwaita Sans"; font.pixelSize: 12; font.weight: Font.DemiBold }
                            }
                            Repeater {
                                model: root.calendarCells(root.calYear, root.calMonth)
                                Rectangle {
                                    Layout.fillWidth: true; Layout.preferredHeight: 34; radius: 10
                                    color: modelData.today ? "#CFA0FF" : "transparent"
                                    Text { anchors.centerIn: parent; text: modelData.day; color: modelData.today ? "#100F19" : "#E6E8F6"; font.family: "Adwaita Mono"; font.pixelSize: 13; font.weight: modelData.today ? Font.Bold : Font.Normal }
                                }
                            }
                        }
                        Item { Layout.fillHeight: true }
                    }
                }
            }

            // === SUB-VIEW: BATTERY & POWER PROFILES ===
            ColumnLayout {
                visible: root.activeTab === "power"
                Layout.fillWidth: true; Layout.fillHeight: true; spacing: 16

                SubHeader {
                    titleText: "Power & Battery"
                    subtitleText: root.profileLabel(root.powerProfile) + " mode"
                    rightIcon: "cc-gear.svg"
                    onRightClicked: { root.expanded = false; root.run("nohup kcmshell6 kcm_powerdevilprofilesconfig >/dev/null 2>&1 &"); }
                }

                // Battery Hero Card
                Rectangle {
                    Layout.fillWidth: true; Layout.preferredHeight: 120; radius: 18; color: "#181724"
                    border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.05)

                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 20; spacing: 14
                        RowLayout {
                            Layout.fillWidth: true; spacing: 12
                            Image { visible: root.batStatus === "Charging"; source: root.iconBase + "cc-bolt.svg"; width: 18; height: 18; sourceSize.width: 18; sourceSize.height: 18; smooth: true }
                            Text { text: root.batPct + "%"; color: "#F6F7FD"; font.family: "Adwaita Sans"; font.pixelSize: 38; font.weight: Font.Bold }
                            ColumnLayout {
                                spacing: 2; Layout.fillWidth: true
                                Text { text: root.batteryLabel(root.batStatus); color: "#D6D2EE"; font.family: "Adwaita Sans"; font.pixelSize: 14; font.weight: Font.Medium }
                                Text { text: root.profileLabel(root.powerProfile); color: "#9C98B8"; font.family: "Adwaita Sans"; font.pixelSize: 12 }
                            }
                        }
                        Rectangle {
                            Layout.fillWidth: true; height: 10; radius: 5; color: "#262538"
                            Rectangle {
                                height: parent.height; radius: 5
                                width: Math.max(12, parent.width * Math.max(0, Math.min(100, root.batPct)) / 100)
                                color: root.batStatus === "Charging" ? "#5CE0A4" : (root.batPct <= 20 ? "#F46C88" : "#C494FF")
                                Behavior on width { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
                            }
                        }
                    }
                }

                Text { text: "POWER PROFILE"; color: "#9C96B8"; font.family: "Adwaita Sans"; font.pixelSize: 11; font.weight: Font.DemiBold; font.letterSpacing: 2 }

                // 3 Interactive Power Profile Cards
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 10
                    Repeater {
                        model: [
                            {"id": "power-saver", "title": "Power Saver", "sub": "Extended battery life", "iOn": "cc-leaf-dark.svg", "iOff": "cc-leaf.svg"},
                            {"id": "balanced", "title": "Balanced", "sub": "Optimal daily performance", "iOn": "cc-gauge-dark.svg", "iOff": "cc-gauge.svg"},
                            {"id": "performance", "title": "Performance", "sub": "Maximum CPU throughput", "iOn": "cc-rocket-dark.svg", "iOff": "cc-rocket.svg"}
                        ]
                        Rectangle {
                            Layout.fillWidth: true; Layout.preferredHeight: 68; radius: 16
                            color: root.powerProfile === modelData.id ? "#241F3A" : (ppMa.containsMouse ? "#201F30" : "#181724")
                            border.width: 1
                            border.color: root.powerProfile === modelData.id ? "#C494FF" : Qt.rgba(1, 1, 1, 0.05)

                            RowLayout {
                                anchors.fill: parent; anchors.margins: 14; spacing: 14
                                Rectangle {
                                    Layout.preferredWidth: 38
                                    Layout.preferredHeight: 38
                                    radius: 19
                                    color: root.powerProfile === modelData.id ? "#CFA0FF" : "#292838"
                                    Image { anchors.centerIn: parent; source: root.iconBase + (root.powerProfile === modelData.id ? modelData.iOn : modelData.iOff); width: 18; height: 18; sourceSize.width: 18; sourceSize.height: 18; smooth: true }
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 2
                                    Text { text: modelData.title; color: "#F4F5FC"; font.family: "Adwaita Sans"; font.pixelSize: 14; font.weight: Font.DemiBold }
                                    Text { text: modelData.sub; color: "#A29EBC"; font.family: "Adwaita Sans"; font.pixelSize: 12 }
                                }
                                Rectangle {
                                    visible: root.powerProfile === modelData.id
                                    Layout.preferredWidth: 8
                                    Layout.preferredHeight: 8
                                    radius: 4; color: "#C494FF"
                                }
                            }
                            MouseArea {
                                id: ppMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.powerProfile = modelData.id;
                                    root.run("powerprofilesctl set " + modelData.id);
                                }
                            }
                        }
                    }
                }

                // Manually Block Sleep & Screen Locking Toggle (matching stock KDE Battery applet!)
                Rectangle {
                    Layout.fillWidth: true; Layout.preferredHeight: 64; radius: 16
                    color: root.inhibitOn ? "#241F3A" : (inhMa.containsMouse ? "#201F30" : "#181724")
                    border.width: 1
                    border.color: root.inhibitOn ? "#C494FF" : Qt.rgba(1, 1, 1, 0.05)

                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14; spacing: 12
                        Rectangle {
                            Layout.preferredWidth: 36
                            Layout.preferredHeight: 36
                            Layout.alignment: Qt.AlignVCenter
                            radius: 18
                            color: root.inhibitOn ? "#CFA0FF" : "#292838"
                            Image { anchors.centerIn: parent; source: root.iconBase + (root.inhibitOn ? "cc-coffee-dark.svg" : "cc-coffee.svg"); width: 17; height: 17; sourceSize.width: 17; sourceSize.height: 17; smooth: true }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            spacing: 1
                            Text { text: "Block Sleep & Lock"; color: "#F6F7FD"; font.family: "Adwaita Sans"; font.pixelSize: 14; font.weight: Font.DemiBold; Layout.fillWidth: true }
                            Text { text: root.inhibitOn ? "Keeping awake & unlocked" : "Allow automatic sleep & lock"; color: "#A29EBC"; font.family: "Adwaita Sans"; font.pixelSize: 12; Layout.fillWidth: true }
                        }
                        Rectangle {
                            Layout.preferredWidth: 44
                            Layout.preferredHeight: 24
                            Layout.alignment: Qt.AlignVCenter
                            radius: 12
                            color: root.inhibitOn ? "#CFA0FF" : "#2E2C42"
                            Behavior on color { ColorAnimation { duration: 150 } }
                            Rectangle {
                                width: 18; height: 18; radius: 9
                                anchors.verticalCenter: parent.verticalCenter
                                x: root.inhibitOn ? 23 : 3
                                color: root.inhibitOn ? "#141122" : "#F4F5FC"
                                Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                            }
                        }
                    }

                    MouseArea {
                        id: inhMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.inhibitOn = !root.inhibitOn;
                            root.run(root.inhibitScript + (root.inhibitOn ? " on" : " off"));
                        }
                    }
                }

                Item { Layout.fillHeight: true }
            }

            // === SUB-VIEW: KDE CONNECT ===
            ColumnLayout {
                visible: root.activeTab === "connect"
                Layout.fillWidth: true; Layout.fillHeight: true; spacing: 16

                SubHeader {
                    titleText: "KDE Connect"
                    subtitleText: root.connectDevices.length + " paired device" + (root.connectDevices.length === 1 ? "" : "s")
                    rightIcon: "cc-refresh.svg"
                    onRightClicked: fullStatusSrc.connectSource(root.fullCmd)
                }

                ListView {
                    Layout.fillWidth: true; Layout.fillHeight: true; clip: true; spacing: 12
                    model: root.connectDevices

                    delegate: Rectangle {
                        width: ListView.view.width; height: 132; radius: 18; color: "#181724"
                        border.width: 1; border.color: modelData.reachable ? Qt.rgba(0.76, 0.58, 1.0, 0.40) : Qt.rgba(1, 1, 1, 0.05)

                        ColumnLayout {
                            anchors.fill: parent; anchors.margins: 16; spacing: 14
                            RowLayout {
                                Layout.fillWidth: true; spacing: 12
                                Rectangle {
                                    Layout.preferredWidth: 42
                                    Layout.preferredHeight: 42
                                    radius: 21
                                    color: modelData.reachable ? "#CFA0FF" : "#292838"
                                    Image { anchors.centerIn: parent; source: root.iconBase + (modelData.reachable ? "cc-phone-dark.svg" : "cc-phone-big.svg"); width: 20; height: 20; sourceSize.width: 20; sourceSize.height: 20; smooth: true }
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 2
                                    Text { text: modelData.name; color: "#F6F7FD"; font.family: "Adwaita Sans"; font.pixelSize: 15; font.weight: Font.DemiBold; elide: Text.ElideRight; Layout.fillWidth: true }
                                    RowLayout {
                                        spacing: 6
                                        Rectangle { Layout.preferredWidth: 7; Layout.preferredHeight: 7; radius: 4; color: modelData.reachable ? "#5CE0A4" : "#7A7696" }
                                        Text {
                                            text: modelData.reachable ? (modelData.battery >= 0 ? ("Connected  ·  " + modelData.battery + "%") : "Connected") : "Offline"
                                            color: modelData.reachable ? "#B9E8D4" : "#9C98B8"
                                            font.family: "Adwaita Sans"; font.pixelSize: 12
                                        }
                                    }
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true; spacing: 10
                                Rectangle {
                                    Layout.fillWidth: true; Layout.preferredHeight: 38; radius: 11
                                    color: modelData.reachable ? (rgMa.containsMouse ? "#DFBCFF" : "#CFA0FF") : "#232232"
                                    opacity: modelData.reachable ? 1.0 : 0.5
                                    RowLayout {
                                        anchors.centerIn: parent; spacing: 6
                                        Image { visible: modelData.reachable; source: root.iconBase + "cc-ring.svg"; width: 15; height: 15; sourceSize.width: 15; sourceSize.height: 15; smooth: true }
                                        Text { text: "Ring"; color: modelData.reachable ? "#100F19" : "#9C98B8"; font.family: "Adwaita Sans"; font.pixelSize: 13; font.weight: Font.DemiBold }
                                    }
                                    MouseArea { id: rgMa; anchors.fill: parent; enabled: modelData.reachable; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.run("kdeconnect-cli -d " + modelData.id + " --ring") }
                                }
                                Rectangle {
                                    Layout.fillWidth: true; Layout.preferredHeight: 38; radius: 11
                                    color: sdMa.containsMouse ? "#2B293E" : "#232232"
                                    opacity: modelData.reachable ? 1.0 : 0.5
                                    RowLayout {
                                        anchors.centerIn: parent; spacing: 6
                                        Image { source: root.iconBase + "cc-send.svg"; width: 14; height: 14; sourceSize.width: 14; sourceSize.height: 14; smooth: true }
                                        Text { text: "Send Clip"; color: "#EAEBF8"; font.family: "Adwaita Sans"; font.pixelSize: 13; font.weight: Font.Medium }
                                    }
                                    MouseArea { id: sdMa; anchors.fill: parent; enabled: modelData.reachable; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.run("kdeconnect-cli -d " + modelData.id + " --send-clipboard") }
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true; Layout.preferredHeight: 42; radius: 12
                    color: kcAppMa.containsMouse ? "#252236" : "#181724"
                    border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.05)
                    Text { anchors.centerIn: parent; text: "Open KDE Connect"; color: "#C494FF"; font.family: "Adwaita Sans"; font.pixelSize: 13; font.weight: Font.DemiBold }
                    MouseArea { id: kcAppMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { root.expanded = false; root.run("nohup kdeconnect-app >/dev/null 2>&1 &"); } }
                }
            }

            // === SUB-VIEW: NOTIFICATIONS & DND ===
            ColumnLayout {
                visible: root.activeTab === "notifications"
                Layout.fillWidth: true; Layout.fillHeight: true; spacing: 14

                SubHeader {
                    titleText: "Notifications"
                    subtitleText: root.dndOn ? "Do Not Disturb active" : (notifModel.count === 0 ? "All caught up" : notifModel.count + " alerts")
                    rightIcon: "cc-trash.svg"
                    onRightClicked: notifModel.clear(NotificationManager.Notifications.ClearExpired)
                }

                // DND Toggle Card
                Rectangle {
                    Layout.fillWidth: true; Layout.preferredHeight: 62; radius: 16
                    color: root.dndOn ? "#241F3A" : "#181724"
                    border.width: 1; border.color: root.dndOn ? "#C494FF" : Qt.rgba(1, 1, 1, 0.05)

                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14; spacing: 12
                        Rectangle {
                            Layout.preferredWidth: 36
                            Layout.preferredHeight: 36
                            Layout.alignment: Qt.AlignVCenter
                            radius: 18
                            color: root.dndOn ? "#CFA0FF" : "#292838"
                            Image { anchors.centerIn: parent; source: root.iconBase + (root.dndOn ? "cc-moon-dark.svg" : "tb-bell.svg"); width: 17; height: 17; sourceSize.width: 17; sourceSize.height: 17; smooth: true }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            spacing: 1
                            Text { text: "Do Not Disturb"; color: "#F6F7FD"; font.family: "Adwaita Sans"; font.pixelSize: 14; font.weight: Font.DemiBold; Layout.fillWidth: true }
                            Text { text: root.dndOn ? "Alerts muted" : "Popups enabled"; color: "#A29EBC"; font.family: "Adwaita Sans"; font.pixelSize: 12; Layout.fillWidth: true }
                        }
                        // Clean toggle pill
                        Rectangle {
                            Layout.preferredWidth: 44
                            Layout.preferredHeight: 24
                            Layout.alignment: Qt.AlignVCenter
                            radius: 12
                            color: root.dndOn ? "#CFA0FF" : "#2E2C40"
                            Rectangle {
                                width: 18; height: 18; radius: 9; color: root.dndOn ? "#100F19" : "#EAEBF8"
                                anchors.verticalCenter: parent.verticalCenter
                                x: root.dndOn ? 23 : 3
                                Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                            }
                        }
                    }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.dndOn = !root.dndOn;
                            root.run("qdbus6 org.kde.kglobalaccel /component/plasmashell invokeShortcut 'toggle do not disturb'");
                        }
                    }
                }

                // Live Notification Feed
                Item {
                    Layout.fillWidth: true; Layout.fillHeight: true

                    Text {
                        visible: notifModel.count === 0
                        anchors.centerIn: parent
                        text: "No notifications"
                        color: "#7E7A9A"
                        font.family: "Adwaita Sans"; font.pixelSize: 14
                    }

                    ListView {
                        visible: notifModel.count > 0
                        anchors.fill: parent; clip: true; spacing: 8
                        model: notifModel

                        delegate: Rectangle {
                            width: ListView.view.width; height: 74; radius: 14; color: "#181724"
                            border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.04)

                            RowLayout {
                                anchors.fill: parent; anchors.margins: 12; spacing: 10
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 2
                                    Text { text: String(model.applicationName || "System"); color: "#C494FF"; font.family: "Adwaita Sans"; font.pixelSize: 11; font.weight: Font.DemiBold; elide: Text.ElideRight; Layout.fillWidth: true }
                                    Text { text: String(model.summary || ""); color: "#F4F5FC"; font.family: "Adwaita Sans"; font.pixelSize: 13; font.weight: Font.DemiBold; elide: Text.ElideRight; Layout.fillWidth: true }
                                    Text { visible: String(model.body || "") !== ""; text: String(model.body || ""); color: "#A4A0BE"; font.family: "Adwaita Sans"; font.pixelSize: 11; elide: Text.ElideRight; Layout.fillWidth: true }
                                }
                                Item {
                                    Layout.preferredWidth: 26
                                    Layout.preferredHeight: 26
                                    Layout.alignment: Qt.AlignVCenter
                                    Image { anchors.centerIn: parent; source: root.iconBase + "cc-x.svg"; width: 14; height: 14; sourceSize.width: 14; sourceSize.height: 14; smooth: true; opacity: xMa.containsMouse ? 1.0 : 0.65 }
                                    MouseArea { id: xMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: notifModel.close(notifModel.index(index, 0)) }
                                }
                            }
                        }
                    }
                }
            }

            // === SUB-VIEW: CLIPBOARD ===
            ColumnLayout {
                visible: root.activeTab === "clipboard"
                Layout.fillWidth: true; Layout.fillHeight: true; spacing: 14

                SubHeader {
                    titleText: "Clipboard"
                    subtitleText: "Press Meta + V anywhere"
                    rightIcon: "cc-trash.svg"
                    onRightClicked: clipModel.clearHistory()
                }

                Item {
                    Layout.fillWidth: true; Layout.fillHeight: true

                    Text {
                        visible: clipModel.count === 0
                        anchors.centerIn: parent
                        text: "Clipboard is empty"
                        color: "#7E7A9A"
                        font.family: "Adwaita Sans"; font.pixelSize: 14
                    }

                    ListView {
                        visible: clipModel.count > 0
                        anchors.fill: parent; clip: true; spacing: 8
                        model: clipModel

                        delegate: Rectangle {
                            id: clipCard
                            readonly property int itemType: Number(model.type || 2)
                            readonly property bool isImage: itemType === 4
                            readonly property bool isUrl: itemType === 8
                            readonly property var urlList: isUrl ? String(model.display || "").trim().split(/\s+/).filter(function(u) { return u.length > 0; }) : []
                            readonly property string imgDimText: {
                                var sz = model.imageSize;
                                if (sz && sz.width > 0 && sz.height > 0) return sz.width + "×" + sz.height;
                                return String(model.display || "Image").trim();
                            }

                            width: ListView.view.width
                            height: isImage ? 108 : (isUrl ? 86 : Math.max(52, Math.min(88, clipTxt.implicitHeight + 24)))
                            radius: 14
                            color: cMa.containsMouse ? "#222034" : "#181724"
                            border.width: 1
                            border.color: index === 0 ? Qt.rgba(0.76, 0.58, 1.0, 0.40) : Qt.rgba(1, 1, 1, 0.04)

                            MouseArea {
                                id: cMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: { clipModel.moveToTop(model.uuid); root.expanded = false; }
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 10
                                anchors.topMargin: 10
                                anchors.bottomMargin: 10
                                spacing: 10

                                Rectangle {
                                    Layout.alignment: Qt.AlignVCenter
                                    Layout.preferredWidth: 6
                                    Layout.preferredHeight: 6
                                    radius: 3
                                    color: index === 0 ? "#C494FF" : "#44415A"
                                }

                                // Text preview (up to 3 lines)
                                Text {
                                    id: clipTxt
                                    visible: !clipCard.isImage && !clipCard.isUrl
                                    text: String(model.display || "").trim()
                                    color: index === 0 ? "#F6F7FD" : "#D2CEE8"
                                    font.family: "Adwaita Mono"; font.pixelSize: 12
                                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                                    maximumLineCount: 3
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                    Layout.alignment: Qt.AlignVCenter
                                }

                                // Live Image Thumbnail Preview (type === 4)
                                RowLayout {
                                    visible: clipCard.isImage
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    spacing: 12

                                    Rectangle {
                                        Layout.preferredWidth: 150
                                        Layout.fillHeight: true
                                        radius: 10
                                        clip: true
                                        color: "#100F19"
                                        border.width: 1
                                        border.color: Qt.rgba(0.80, 0.75, 0.96, 0.16)

                                        Image {
                                            anchors.fill: parent
                                            anchors.margins: 2
                                            cache: false
                                            smooth: true
                                            fillMode: Image.PreserveAspectFit
                                            source: clipCard.isImage ? model.decoration : ""
                                        }
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        Layout.alignment: Qt.AlignVCenter
                                        spacing: 3
                                        Text { text: "Image"; color: "#F6F7FD"; font.family: "Adwaita Sans"; font.pixelSize: 13; font.weight: Font.DemiBold }
                                        Text { text: clipCard.imgDimText; color: "#A4A0BE"; font.family: "Adwaita Mono"; font.pixelSize: 11; elide: Text.ElideRight; Layout.fillWidth: true }
                                    }
                                }

                                // URL / File Thumbnail Preview (type === 8)
                                RowLayout {
                                    visible: clipCard.isUrl
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    spacing: 8

                                    Repeater {
                                        model: clipCard.urlList.slice(0, 3)
                                        Rectangle {
                                            id: urlTile
                                            required property string modelData
                                            Layout.preferredWidth: 60
                                            Layout.preferredHeight: 60
                                            radius: 9; clip: true
                                            color: "#100F19"
                                            border.width: 1; border.color: Qt.rgba(0.80, 0.75, 0.96, 0.16)

                                            Image {
                                                anchors.fill: parent
                                                asynchronous: true
                                                fillMode: Image.PreserveAspectCrop
                                                sourceSize.width: 120
                                                sourceSize.height: 120
                                                source: "image://klipperpreview/" + urlTile.modelData
                                            }

                                            Rectangle {
                                                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                                                height: 16; color: Qt.rgba(0.05, 0.04, 0.10, 0.78)
                                                Text {
                                                    anchors.fill: parent; anchors.leftMargin: 3; anchors.rightMargin: 3
                                                    verticalAlignment: Text.AlignVCenter
                                                    horizontalAlignment: Text.AlignHCenter
                                                    elide: Text.ElideRight
                                                    color: "#ECEEFB"
                                                    font.family: "Adwaita Mono"; font.pixelSize: 9
                                                    text: {
                                                        var parts = urlTile.modelData.split("/");
                                                        return decodeURIComponent(parts[parts.length - 1] || urlTile.modelData);
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    Text {
                                        visible: clipCard.urlList.length > 3
                                        text: "+" + (clipCard.urlList.length - 3)
                                        color: "#C494FF"
                                        font.family: "Adwaita Mono"; font.pixelSize: 12; font.weight: Font.Bold
                                    }

                                    Item { Layout.fillWidth: true }
                                }

                                Item {
                                    Layout.alignment: Qt.AlignTop
                                    Layout.preferredWidth: 26
                                    Layout.preferredHeight: 26
                                    Image { anchors.centerIn: parent; source: root.iconBase + "cc-x.svg"; width: 13; height: 13; sourceSize.width: 13; sourceSize.height: 13; smooth: true; opacity: cdMa.containsMouse ? 1.0 : 0.6 }
                                    MouseArea { id: cdMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: clipModel.remove(model.uuid) }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
