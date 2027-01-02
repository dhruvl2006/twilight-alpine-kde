import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.plasma.private.clipboard as Clipboard
import org.kde.notificationmanager as NotificationManager
import org.kde.plasma.private.volume as PA
import org.kde.bluezqt as BluezQt
import org.kde.plasma.private.brightnesscontrolplugin as Brightness
import org.kde.plasma.private.mpris as Mpris
import org.kde.coreaddons as KCoreAddons
import org.kde.plasma.private.batterymonitor as BatteryMonitor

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

    // Live native KDE Audio (PipeWire / PulseAudio), Bluetooth & Brightness backends
    PA.GlobalConfig { id: paConfig }
    PA.SinkModel { id: paSinkModel }
    PA.SourceModel { id: paSourceModel }
    PA.SinkInputModel { id: paSinkInputModel }
    PA.SourceOutputModel { id: paSourceOutputModel }
    PA.CardModel { id: paCardModel }

    PA.PulseObjectFilterModel {
        id: sinkFilter
        sourceModel: paSinkModel
        filterOutInactiveDevices: !root.showInactiveAudio
        filterVirtualDevices: !root.showInactiveAudio
    }

    PA.PulseObjectFilterModel {
        id: sourceFilter
        sourceModel: paSourceModel
        filterOutInactiveDevices: !root.showInactiveAudio
        filterVirtualDevices: !root.showInactiveAudio
        filters: [{
            role: "PulseObject",
            value: function(o) { return o ? (String(o.name || "").indexOf(".monitor") === -1) : false; }
        }]
    }

    PA.PulseObjectFilterModel {
        id: sinkInputFilter
        sourceModel: paSinkInputModel
        filters: [{
            role: "PulseObject",
            value: function(o) { return o ? !o.virtualStream : false; }
        }]
    }

    PA.PulseObjectFilterModel {
        id: sourceOutputFilter
        sourceModel: paSourceOutputModel
        filters: [{
            role: "PulseObject",
            value: function(o) { return o ? !o.virtualStream : false; }
        }]
    }

    Brightness.ScreenBrightnessControl { id: screenBright }
    Brightness.KeyboardBrightnessControl { id: kbdBright }
    Mpris.Mpris2Model { id: mprisModel }
    KCoreAddons.KUser { id: sysUser }
    BatteryMonitor.PowerProfilesControl { id: ppControl }

    readonly property string livePowerProfile: (ppControl.isPowerProfileDaemonInstalled && ppControl.activeProfile !== "")
        ? String(ppControl.activeProfile) : root.powerProfile

    function setPowerProfile(id) {
        if (ppControl.isPowerProfileDaemonInstalled) {
            ppControl.setProfile(id);
        } else {
            root.powerProfile = id;
            root.run("powerprofilesctl set " + id);
        }
    }

    readonly property var curPlayer: mprisModel.currentPlayer
    readonly property bool mediaPlaying: curPlayer ? (curPlayer.playbackStatus === Mpris.PlaybackStatus.Playing) : (root.mediaStatus === "Playing")
    readonly property string mediaTitleText: (curPlayer && curPlayer.track) ? String(curPlayer.track) : "Nothing playing"
    readonly property string mediaSubtitleText: {
        if (!curPlayer) return "No active media";
        if (curPlayer.artist && curPlayer.artist !== "") return String(curPlayer.artist);
        if (curPlayer.album && curPlayer.album !== "") return String(curPlayer.album);
        return String(curPlayer.identity || "Media");
    }
    readonly property string mediaArtUrl: (curPlayer && curPlayer.artUrl) ? String(curPlayer.artUrl) : ""

    readonly property string userDisplayName: {
        var fn = String(sysUser.fullName || "").trim();
        if (fn !== "") return fn;
        var ln = String(sysUser.loginName || "").trim();
        if (ln !== "") return ln.charAt(0).toUpperCase() + ln.slice(1);
        return "User";
    }
    readonly property string userInitials: {
        var parts = userDisplayName.trim().split(/\s+/);
        if (parts.length >= 2) return String(parts[0].charAt(0) + parts[parts.length - 1].charAt(0)).toUpperCase();
        return userDisplayName.charAt(0).toUpperCase() || "U";
    }
    readonly property string userSubtitle: {
        if (root.batStatus === "Charging") return "Charging, " + root.batPct + "%" + (root.batTime !== "" ? (" (" + root.batTime + ")") : "");
        if (root.batTime !== "") return root.batPct + "%, " + root.batTime + " left";
        return root.batPct + "%, " + root.profileLabel(root.livePowerProfile);
    }
    readonly property string activeOutputIcon: {
        if (!root.defaultSink) return "cc-speaker.svg";
        var ff = root.defaultSink.formFactor ? String(root.defaultSink.formFactor).toLowerCase() : "";
        var nm = root.defaultSink.name ? String(root.defaultSink.name).toLowerCase() : "";
        if (ff.indexOf("head") !== -1 || nm.indexOf("bluez") !== -1 || nm.indexOf("headset") !== -1 || nm.indexOf("headphone") !== -1) {
            return "cc-headphones.svg";
        }
        return "cc-speaker.svg";
    }

    readonly property real paNorm: 65536.0
    readonly property var defaultSink: PA.PreferredDevice.sink
    readonly property var defaultSource: PA.PreferredDevice.source
    readonly property bool boostVolume: !!paConfig.raiseMaximumVolume
    property bool showInactiveAudio: false

    readonly property int liveVolPct: defaultSink ? Math.max(0, Math.min(150, Math.round(Number(defaultSink.volume) * 100 / paNorm))) : root.volPct
    readonly property bool liveMuted: !!paConfig.globalMuteSinks || (defaultSink ? !!defaultSink.muted : root.muted)
    readonly property int liveMicPct: defaultSource ? Math.max(0, Math.min(150, Math.round(Number(defaultSource.volume) * 100 / paNorm))) : root.micPct
    readonly property bool liveMicMuted: !!paConfig.globalMuteSources || (defaultSource ? !!defaultSource.muted : root.micMuted)
    readonly property bool micInUse: sourceOutputFilter.count > 0

    function toggleOutputMute() {
        PA.GlobalService.globalMuteSinks();
    }

    function unmuteOutputIfNeeded() {
        if (paConfig.globalMuteSinks) PA.GlobalService.globalMuteSinks();
        else if (root.defaultSink && root.defaultSink.muted) root.defaultSink.muted = false;
    }

    function toggleMicMute() {
        PA.GlobalService.globalMuteSources();
    }

    function unmuteMicIfNeeded() {
        if (paConfig.globalMuteSources) PA.GlobalService.globalMuteSources();
        else if (root.defaultSource && root.defaultSource.muted) root.defaultSource.muted = false;
    }

    readonly property var btAdapter: BluezQt.Manager.usableAdapter
    readonly property bool liveBtOn: btAdapter ? !!btAdapter.powered : root.btOn
    readonly property var connectedBtDevices: {
        var out = [];
        var raw = BluezQt.Manager.devices || [];
        for (var i = 0; i < raw.length; i++) {
            if (raw[i] && raw[i].connected) out.push(raw[i]);
        }
        return out;
    }

    readonly property string btTileSubtitle: {
        if (!liveBtOn) return "Off";
        if (connectedBtDevices.length === 1) {
            var d = connectedBtDevices[0];
            var nm = d.friendlyName || d.name || "Connected";
            var bp = d.battery ? Number(d.battery.percentage) : -1;
            return bp >= 0 ? (nm + ", " + bp + "%") : nm;
        }
        if (connectedBtDevices.length > 1) return connectedBtDevices.length + " connected";
        return "On";
    }

    readonly property bool nightPaused: !!Brightness.NightLightInhibitor.inhibited
    readonly property bool nightWarm: root.nightOn && !root.nightPaused && root.nightTemp < 6500

    readonly property string nightTileSubtitle: {
        if (root.nightPaused) return "Paused";
        if (root.nightWarm) return root.nightTemp + "K";
        if (root.nightOn) return "Auto";
        return "Off";
    }

    // Active view: "control" | "weather" | "calendar" | "audio" | "wifi" | "bluetooth" | "devices" | "nightlight" | "power" | "connect" | "notifications" | "clipboard"
    property string activeTab: "control"
    property string audioSubTab: "devices"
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
    property int micPct: 100
    property bool micMuted: false
    property int brightPct: 80
    property int brightMax: 100
    property bool nightOn: false
    property int nightTemp: 6500
    property int nightTarget: 4500
    property bool dndOn: false
    property bool inhibitOn: false
    property string powerProfile: "balanced"
    property int batPct: 100
    property string batStatus: "Full"
    property real batWatts: 0.0
    property string batTime: ""
    property int batHealth: -1
    property int batCycles: -1
    property var connectDevices: []
    property var storageDevices: []
    property var portableDevices: []
    property var usbDevices: []
    property var devicesSummary: ({ "removable_count": 0, "mounted_removable": 0, "portable_count": 0, "external_usb_count": 0 })

    readonly property bool hasExternalDevice: {
        var s = root.devicesSummary || {};
        return (Number(s.portable_count || 0) > 0) || (Number(s.removable_count || 0) > 0) || root.anyDeviceReachable || root.connectedBtDevices.length > 0;
    }

    readonly property string devicesTileSubtitle: {
        var s = root.devicesSummary || {};
        var pc = Number(s.portable_count || 0);
        var rc = Number(s.removable_count || 0);
        var uc = Number(s.external_usb_count || 0);
        var parts = [];
        if (pc > 0) parts.push(pc + (pc === 1 ? " phone" : " phones"));
        if (rc > 0) parts.push(rc + (rc === 1 ? " drive" : " drives"));
        if (parts.length > 0) return parts.join(", ");
        if (root.anyDeviceReachable) return root.reachableConnectDevices[0].name;
        if (uc > 0) return uc + (uc === 1 ? " USB device" : " USB devices");
        if (root.connectedBtDevices.length > 0) return root.connectedBtDevices.length + " BT active";
        return "Manage all";
    }

    readonly property var reachableConnectDevices: {
        var out = [];
        for (var i = 0; i < connectDevices.length; i++) {
            if (connectDevices[i].reachable) out.push(connectDevices[i]);
        }
        return out;
    }

    readonly property bool anyDeviceReachable: reachableConnectDevices.length > 0

    property string clockText: Qt.formatDateTime(new Date(), "ddd, MMM d HH:mm")
    property string fullClockSec: Qt.formatDateTime(new Date(), "HH:mm:ss")
    property string headerDateStr: Qt.formatDateTime(new Date(), "dddd, d MMMM")
    property string fullDateLong: Qt.formatDateTime(new Date(), "dddd, d MMMM yyyy")
    property int calYear: new Date().getFullYear()
    property int calMonth: new Date().getMonth()

    readonly property string lightCmd: "python3 " + Qt.resolvedUrl("../scripts/light_status.py").toString().replace("file://", "")
    readonly property string fullCmd: "python3 " + Qt.resolvedUrl("../scripts/status.py").toString().replace("file://", "")
    readonly property string devicesCmd: "python3 " + Qt.resolvedUrl("../scripts/devices.py").toString().replace("file://", "")
    readonly property string inhibitScript: "python3 " + Qt.resolvedUrl("../scripts/inhibit_toggle.py").toString().replace("file://", "")
    readonly property string iconBase: "file://" + Qt.resolvedUrl("../icons/").toString().replace("file://", "")

    function shQuote(s) {
        return "'" + String(s).replace(/'/g, "'\\''") + "'";
    }

    function relTime(dt) {
        if (!dt) return "";
        var t = (dt instanceof Date) ? dt.getTime() : Date.parse(String(dt));
        if (isNaN(t)) return "";
        var sec = Math.max(0, Math.floor((Date.now() - t) / 1000));
        if (sec < 45) return "now";
        var min = Math.floor(sec / 60);
        if (min < 60) return min + "m";
        var hr = Math.floor(min / 60);
        if (hr < 24) return hr + "h";
        var days = Math.floor(hr / 24);
        return days + "d";
    }

    function openNotification(rowIdx, hasDefault, actionNames, urls, desktopEntry, expired) {
        var idx = notifModel.index(rowIdx, 0);
        var acts = actionNames || [];
        var hasNamedDefault = false;
        for (var i = 0; i < acts.length; i++) {
            if (String(acts[i]) === "default") { hasNamedDefault = true; break; }
        }
        if (hasDefault && !expired) {
            notifModel.invokeDefaultAction(idx, NotificationManager.Notifications.Close);
            root.expanded = false;
            return;
        }
        if (hasNamedDefault && !expired) {
            notifModel.invokeAction(idx, "default", NotificationManager.Notifications.Close);
            root.expanded = false;
            return;
        }
        if (urls && urls.length > 0 && String(urls[0]) !== "") {
            root.run("nohup kioclient exec " + root.shQuote(String(urls[0])) + " >/dev/null 2>&1 &");
            notifModel.close(idx);
            root.expanded = false;
            return;
        }
        if (desktopEntry && String(desktopEntry) !== "") {
            var de = String(desktopEntry).replace(/\.desktop$/i, "");
            var q = root.shQuote(de);
            var qd = root.shQuote(de + ".desktop");
            root.run("nohup sh -c \"gtk-launch " + q + " || gtk-launch " + qd + "\" >/dev/null 2>&1 &");
            notifModel.close(idx);
            root.expanded = false;
            return;
        }
        if (hasDefault) {
            notifModel.invokeDefaultAction(idx, NotificationManager.Notifications.Close);
            root.expanded = false;
        }
    }

    function refreshClock() {
        var now = new Date();
        root.clockText = Qt.formatDateTime(now, "ddd, MMM d HH:mm");
        root.fullClockSec = Qt.formatDateTime(now, "HH:mm:ss");
        root.headerDateStr = Qt.formatDateTime(now, "dddd, d MMMM");
        root.fullDateLong = Qt.formatDateTime(now, "dddd, d MMMM yyyy");
    }

    onExpandedChanged: {
        if (root.expanded) {
            root.refreshClock();
            devicesSrc.connectSource(root.devicesCmd);
        }
    }

    function openTab(tabName) {
        if (root.expanded && root.activeTab === tabName) {
            root.expanded = false;
        } else {
            root.activeTab = tabName;
            root.expanded = true;
            root.refreshClock();
            fullStatusSrc.connectSource(root.fullCmd);
            devicesSrc.connectSource(root.devicesCmd);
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
        interval: (root.expanded && root.activeTab === "calendar") ? 1000 : 15000
        running: true
        repeat: true
        onTriggered: root.refreshClock()
    }

    // Permanently hide keep-alive stock applets (notifications & clipboard) so
    // they NEVER pop up a duplicate grey bell when a notification arrives,
    // while keeping org.freedesktop.Notifications and Meta+V Klipper 100% live.
    property int hideAppletTicks: 0
    Timer {
        interval: root.hideAppletTicks < 6 ? 500 : 3000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            if (root.hideAppletTicks < 6) root.hideAppletTicks += 1;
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
                if (d.mic !== undefined) root.micPct = d.mic;
                if (d.mic_muted !== undefined) root.micMuted = !!d.mic_muted;
                root.brightPct = d.bright;
                root.brightMax = d.bright_max;
                root.nightOn = d.night_on;
                if (d.night_temp !== undefined) root.nightTemp = d.night_temp;
                if (d.night_target !== undefined) root.nightTarget = d.night_target;
                root.dndOn = d.dnd;
                if (d.inhibit_on !== undefined) root.inhibitOn = !!d.inhibit_on;
                root.powerProfile = d.power_profile || "balanced";
                root.batPct = d.bat;
                root.batStatus = d.bat_status;
                if (d.bat_watts !== undefined) root.batWatts = Number(d.bat_watts);
                if (d.bat_time !== undefined) root.batTime = String(d.bat_time);
                if (d.bat_health !== undefined) root.batHealth = Number(d.bat_health);
                if (d.bat_cycles !== undefined) root.batCycles = Number(d.bat_cycles);
                root.connectDevices = d.devices || [];
            } catch (e) {}
        }
    }

    Plasma5Support.DataSource {
        id: devicesSrc
        engine: "executable"
        onNewData: function(src, data) {
            disconnectSource(src);
            if (!data || !data.stdout) return;
            try {
                var d = JSON.parse(data.stdout.trim());
                root.storageDevices = d.storage || [];
                root.portableDevices = d.portable || [];
                root.usbDevices = d.usb || [];
                root.devicesSummary = d.summary || root.devicesSummary;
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

    // Reusable compact centered square bento tile (borderless matte tonal elevation)
    component BentoTile: Rectangle {
        id: btTile
        property bool active: false
        property string title: ""
        property string subtitle: ""
        property string iconFile: ""
        signal tileClicked()

        Layout.fillWidth: true
        Layout.preferredWidth: 0
        Layout.preferredHeight: 92
        radius: 16
        color: btMa.containsMouse ? Qt.rgba(1, 1, 1, 0.125) : Qt.rgba(1, 1, 1, 0.08)
        Behavior on color { ColorAnimation { duration: 110 } }

        MouseArea {
            id: btMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: btTile.tileClicked()
        }

        ColumnLayout {
            anchors.centerIn: parent
            width: parent.width - 14
            spacing: 7

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 36
                Layout.preferredHeight: 36
                radius: 18
                color: btTile.active ? "#8E5CD9" : Qt.rgba(1, 1, 1, 0.11)
                Behavior on color { ColorAnimation { duration: 130 } }

                Image {
                    anchors.centerIn: parent
                    source: root.iconBase + btTile.iconFile
                    width: 17; height: 17; sourceSize.width: 17; sourceSize.height: 17; smooth: true
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                Text {
                    text: btTile.title
                    color: "#F7F6FC"
                    horizontalAlignment: Text.AlignHCenter
                    font.family: "Adwaita Sans"; font.pixelSize: 12
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight; Layout.fillWidth: true
                }
                Text {
                    text: btTile.subtitle
                    color: btTile.active ? "#D2B8FF" : "#9A97B0"
                    horizontalAlignment: Text.AlignHCenter
                    font.family: "Adwaita Sans"; font.pixelSize: 11
                    elide: Text.ElideRight; Layout.fillWidth: true
                }
            }
        }
    }

    // Detached circular matte glass action button beside each Pearl Mist slider
    component SliderCircleBtn: Item {
        id: scb
        property string iconFile: ""
        property bool active: false
        property bool showDot: false
        signal clicked()

        Layout.preferredWidth: 40
        Layout.preferredHeight: 40

        Rectangle {
            anchors.fill: parent
            radius: 20
            color: scb.active
                ? (scbMa.containsMouse ? "#A374EA" : "#8E5CD9")
                : (scbMa.containsMouse ? Qt.rgba(1, 1, 1, 0.145) : Qt.rgba(1, 1, 1, 0.09))
            Behavior on color { ColorAnimation { duration: 110 } }
        }

        Image {
            anchors.centerIn: parent
            source: root.iconBase + scb.iconFile
            width: 17; height: 17; sourceSize.width: 17; sourceSize.height: 17; smooth: true
            opacity: (scb.active || scbMa.containsMouse) ? 1.0 : 0.90
        }

        Rectangle {
            visible: scb.showDot
            width: 7; height: 7; radius: 3.5
            color: "#5CE0A4"
            anchors.top: parent.top; anchors.right: parent.right
            anchors.topMargin: 5; anchors.rightMargin: 5
        }

        MouseArea {
            id: scbMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: scb.clicked()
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

            // Media Trio (21px glyphs, live MPRIS2 synced with MediaDeck)
            RowLayout {
                spacing: 2
                BarIconBtn {
                    iconFile: "prev.svg"; iconSize: 21; implicitWidth: 28; implicitHeight: 36
                    onClicked: {
                        if (root.curPlayer && root.curPlayer.canGoPrevious) root.curPlayer.Previous();
                        else root.run("playerctl previous");
                    }
                }
                BarIconBtn {
                    iconFile: root.mediaPlaying ? "pause.svg" : "play.svg"
                    iconSize: 20; implicitWidth: 28; implicitHeight: 36
                    onClicked: {
                        if (root.curPlayer && (root.curPlayer.canPlay || root.curPlayer.canPause)) root.curPlayer.PlayPause();
                        else {
                            root.mediaStatus = root.mediaStatus === "Playing" ? "Paused" : "Playing";
                            root.run("playerctl play-pause");
                        }
                    }
                }
                BarIconBtn {
                    iconFile: "next.svg"; iconSize: 21; implicitWidth: 28; implicitHeight: 36
                    onClicked: {
                        if (root.curPlayer && root.curPlayer.canGoNext) root.curPlayer.Next();
                        else root.run("playerctl next");
                    }
                }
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

            // Microphone In-Use Indicator (shown only while an app is recording)
            BarIconBtn {
                visible: root.micInUse
                iconFile: root.liveMicMuted ? "cc-mic-mute.svg" : "tb-mic-live.svg"
                iconSize: 20; implicitWidth: 28; implicitHeight: 36
                activeHighlight: root.activeTab === "audio"
                onClicked: function(btn) {
                    if (btn === Qt.RightButton) {
                        root.toggleMicMute();
                    } else {
                        root.audioSubTab = "apps";
                        root.openTab("audio");
                    }
                }
            }

            // Volume
            BarIconBtn {
                iconFile: root.liveMuted ? "vol-mute.svg" : "vol.svg"; iconSize: 22; implicitWidth: 32; implicitHeight: 36
                activeHighlight: root.activeTab === "audio"
                onClicked: function(btn) {
                    if (btn === Qt.RightButton) {
                        root.toggleOutputMute();
                    } else {
                        root.audioSubTab = "devices";
                        root.openTab("audio");
                    }
                }
                onScrolled: function(dy) {
                    var step = 5;
                    var maxP = root.boostVolume ? 150 : 100;
                    if (root.defaultSink) {
                        var next = Math.max(0, Math.min(maxP, root.liveVolPct + (dy > 0 ? step : -step)));
                        root.defaultSink.volume = Math.round(next * root.paNorm / 100);
                        if (next > 0) root.unmuteOutputIfNeeded();
                    } else {
                        if (dy > 0) root.run("wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 5%+");
                        else root.run("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-");
                    }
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
    // UNIFIED POPUP (Clean Borderless ObsidianGlass Bento Control Center)
    // =========================================================================
    fullRepresentation: Item {
        Layout.minimumWidth: 400
        Layout.minimumHeight: 510
        Layout.preferredWidth: 412
        Layout.preferredHeight: {
            if (root.activeTab === "audio") return 630;
            if (root.activeTab === "wifi") return 590;
            if (root.activeTab === "bluetooth") return 560;
            if (root.activeTab === "devices") return 620;
            if (root.activeTab === "nightlight") return 590;
            if (root.activeTab === "notifications") return 590;
            if (root.activeTab === "clipboard") return 590;
            if (root.activeTab === "weather") return 550;
            if (root.activeTab === "calendar") return 550;
            if (root.activeTab === "power") return 560;
            if (root.activeTab === "connect") return 540;
            return mediaDeck.expandedDrawer ? (mediaDeck.hasMultiplePlayers ? 636 : 600) : 558;
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 14
            spacing: 12

            // === TAB: CONTROL CENTRE (Bento Grid + Pearl Sliders + Live Media) ===
            ColumnLayout {
                visible: root.activeTab === "control"
                Layout.fillWidth: true; Layout.fillHeight: true; spacing: 10

                // Compact Identity Header + Joined Settings | Power Capsule
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 40

                        RowLayout {
                            anchors.fill: parent
                            spacing: 11

                            Item {
                                Layout.preferredWidth: 38
                                Layout.preferredHeight: 38

                                Rectangle {
                                    id: avatarMask
                                    anchors.fill: parent
                                    radius: 19
                                    visible: false
                                    layer.enabled: true
                                    color: "#FFFFFF"
                                }

                                Rectangle {
                                    visible: avatarImg.status !== Image.Ready
                                    anchors.fill: parent
                                    radius: 19
                                    color: Qt.rgba(1, 1, 1, 0.11)
                                    Text {
                                        anchors.centerIn: parent
                                        text: root.userInitials
                                        color: "#F7F6FC"
                                        font.family: "Adwaita Sans"
                                        font.pixelSize: 14
                                        font.weight: Font.DemiBold
                                    }
                                }

                                Image {
                                    id: avatarImg
                                    anchors.fill: parent
                                    visible: false
                                    source: sysUser.faceIconUrl && String(sysUser.faceIconUrl) !== "" ? sysUser.faceIconUrl : ""
                                    fillMode: Image.PreserveAspectCrop
                                    smooth: true
                                }

                                MultiEffect {
                                    anchors.fill: parent
                                    visible: avatarImg.status === Image.Ready
                                    source: avatarImg
                                    maskEnabled: true
                                    maskSource: avatarMask
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1
                                Text {
                                    text: root.userDisplayName
                                    color: "#F7F6FC"
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 15
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                                Text {
                                    text: root.userSubtitle
                                    color: root.batStatus === "Charging" ? "#5CE0A4" : (root.batPct <= 20 ? "#F46C88" : "#9A97B0")
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 12
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.activeTab = "power"
                        }
                    }

                    // Joined Settings | Power pill capsule (per-corner rounded hover)
                    Rectangle {
                        Layout.preferredWidth: 88
                        Layout.preferredHeight: 38
                        radius: 19
                        color: Qt.rgba(1, 1, 1, 0.085)

                        RowLayout {
                            anchors.fill: parent
                            spacing: 0

                            Item {
                                Layout.fillWidth: true; Layout.fillHeight: true
                                Rectangle {
                                    anchors.fill: parent
                                    topLeftRadius: 19; bottomLeftRadius: 19
                                    color: hdrSetMa.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : "transparent"
                                    Behavior on color { ColorAnimation { duration: 100 } }
                                }
                                Image { anchors.centerIn: parent; source: root.iconBase + "cc-gear.svg"; width: 17; height: 17; sourceSize.width: 17; sourceSize.height: 17; smooth: true; opacity: hdrSetMa.containsMouse ? 1.0 : 0.90 }
                                MouseArea { id: hdrSetMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { root.expanded = false; root.run("nohup systemsettings >/dev/null 2>&1 &"); } }
                            }

                            Rectangle { Layout.preferredWidth: 1; Layout.preferredHeight: 16; Layout.alignment: Qt.AlignVCenter; color: Qt.rgba(1, 1, 1, 0.13) }

                            Item {
                                Layout.fillWidth: true; Layout.fillHeight: true
                                Rectangle {
                                    anchors.fill: parent
                                    topRightRadius: 19; bottomRightRadius: 19
                                    color: hdrPwrMa.containsMouse ? Qt.rgba(0.95, 0.42, 0.53, 0.24) : "transparent"
                                    Behavior on color { ColorAnimation { duration: 100 } }
                                }
                                Image { anchors.centerIn: parent; source: root.iconBase + "cc-power.svg"; width: 17; height: 17; sourceSize.width: 17; sourceSize.height: 17; smooth: true; opacity: hdrPwrMa.containsMouse ? 1.0 : 0.90 }
                                MouseArea { id: hdrPwrMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { root.expanded = false; root.run("qdbus6 org.kde.LogoutPrompt /LogoutPrompt promptAll"); } }
                            }
                        }
                    }
                }

                // Bento Row 1: Grouped Wi-Fi + Bluetooth card (left) + Centered KDE Connect / Power card (right)
                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 114
                    Layout.topMargin: 2
                    spacing: 10

                    // Left grouped connectivity card (zero border, per-corner rounded hover)
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 16
                        color: Qt.rgba(1, 1, 1, 0.08)

                        ColumnLayout {
                            anchors.fill: parent
                            spacing: 0

                            // Wi-Fi row
                            Item {
                                Layout.fillWidth: true; Layout.fillHeight: true
                                Rectangle {
                                    anchors.fill: parent
                                    topLeftRadius: 16; topRightRadius: 16
                                    color: wifiRowMa.containsMouse ? Qt.rgba(1, 1, 1, 0.065) : "transparent"
                                    Behavior on color { ColorAnimation { duration: 100 } }
                                }
                                MouseArea { id: wifiRowMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.activeTab = "wifi" }

                                RowLayout {
                                    anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; spacing: 11

                                    Item {
                                        Layout.preferredWidth: 36; Layout.preferredHeight: 36
                                        Rectangle {
                                            anchors.fill: parent; radius: 18
                                            color: root.wifiOn ? (wifiBtnMa.containsMouse ? "#A374EA" : "#8E5CD9") : (wifiBtnMa.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.12))
                                            Behavior on color { ColorAnimation { duration: 120 } }
                                        }
                                        Image { anchors.centerIn: parent; source: root.iconBase + "cc-wifi-light.svg"; width: 17; height: 17; sourceSize.width: 17; sourceSize.height: 17; smooth: true }
                                        MouseArea { id: wifiBtnMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { root.wifiOn = !root.wifiOn; root.run("nmcli radio wifi " + (root.wifiOn ? "on" : "off")); } }
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true; spacing: 1
                                        Text { text: "Wi-Fi"; color: "#F7F6FC"; font.family: "Adwaita Sans"; font.pixelSize: 13; font.weight: Font.DemiBold; elide: Text.ElideRight; Layout.fillWidth: true }
                                        Text { text: root.wifiOn ? root.wifiSsid : "Off"; color: "#9A97B0"; font.family: "Adwaita Sans"; font.pixelSize: 11; elide: Text.ElideRight; Layout.fillWidth: true }
                                    }

                                    Image { source: root.iconBase + "cc-chevron.svg"; Layout.preferredWidth: 13; Layout.preferredHeight: 13; sourceSize.width: 13; sourceSize.height: 13; smooth: true; opacity: wifiRowMa.containsMouse ? 0.9 : 0.50 }
                                }
                            }

                            Rectangle { Layout.fillWidth: true; Layout.leftMargin: 59; Layout.rightMargin: 12; Layout.preferredHeight: 1; color: Qt.rgba(1, 1, 1, 0.065) }

                            // Bluetooth row
                            Item {
                                Layout.fillWidth: true; Layout.fillHeight: true
                                Rectangle {
                                    anchors.fill: parent
                                    bottomLeftRadius: 16; bottomRightRadius: 16
                                    color: btRowMa.containsMouse ? Qt.rgba(1, 1, 1, 0.065) : "transparent"
                                    Behavior on color { ColorAnimation { duration: 100 } }
                                }
                                MouseArea { id: btRowMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.activeTab = "bluetooth" }

                                RowLayout {
                                    anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; spacing: 11

                                    Item {
                                        Layout.preferredWidth: 36; Layout.preferredHeight: 36
                                        Rectangle {
                                            anchors.fill: parent; radius: 18
                                            color: root.liveBtOn ? (btBtnMa.containsMouse ? "#A374EA" : "#8E5CD9") : (btBtnMa.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.12))
                                            Behavior on color { ColorAnimation { duration: 120 } }
                                        }
                                        Image { anchors.centerIn: parent; source: root.iconBase + "cc-bt-light.svg"; width: 17; height: 17; sourceSize.width: 17; sourceSize.height: 17; smooth: true }
                                        MouseArea {
                                            id: btBtnMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (root.btAdapter) root.btAdapter.powered = !root.btAdapter.powered;
                                                else { root.btOn = !root.btOn; root.run("bluetoothctl power " + (root.btOn ? "on" : "off")); }
                                            }
                                        }
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true; spacing: 1
                                        Text { text: "Bluetooth"; color: "#F7F6FC"; font.family: "Adwaita Sans"; font.pixelSize: 13; font.weight: Font.DemiBold; elide: Text.ElideRight; Layout.fillWidth: true }
                                        Text { text: root.btTileSubtitle; color: "#9A97B0"; font.family: "Adwaita Sans"; font.pixelSize: 11; elide: Text.ElideRight; Layout.fillWidth: true }
                                    }

                                    Image { source: root.iconBase + "cc-chevron.svg"; Layout.preferredWidth: 13; Layout.preferredHeight: 13; sourceSize.width: 13; sourceSize.height: 13; smooth: true; opacity: btRowMa.containsMouse ? 0.9 : 0.50 }
                                }
                            }
                        }
                    }

                    // Right card: Unified Devices hub (phones, USB storage, Bluetooth, KDE Connect)
                    Rectangle {
                        Layout.preferredWidth: 124
                        Layout.fillHeight: true
                        radius: 16
                        color: rightCardMa.containsMouse ? Qt.rgba(1, 1, 1, 0.125) : Qt.rgba(1, 1, 1, 0.08)
                        Behavior on color { ColorAnimation { duration: 110 } }

                        MouseArea {
                            id: rightCardMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.activeTab = "devices";
                                devicesSrc.connectSource(root.devicesCmd);
                            }
                        }

                        ColumnLayout {
                            anchors.centerIn: parent
                            width: parent.width - 18
                            spacing: 8

                            Rectangle {
                                Layout.alignment: Qt.AlignHCenter
                                Layout.preferredWidth: 40; Layout.preferredHeight: 40; radius: 20
                                color: root.hasExternalDevice ? "#8E5CD9" : Qt.rgba(1, 1, 1, 0.11)
                                Image {
                                    anchors.centerIn: parent
                                    source: root.iconBase + (Number((root.devicesSummary || {}).portable_count || 0) > 0 || root.anyDeviceReachable ? "cc-phone-big.svg" : (Number((root.devicesSummary || {}).removable_count || 0) > 0 ? "cc-drive.svg" : "cc-usb.svg"))
                                    width: 18; height: 18; sourceSize.width: 18; sourceSize.height: 18; smooth: true
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true; spacing: 1
                                Text {
                                    text: "Devices"
                                    color: "#F7F6FC"; font.family: "Adwaita Sans"; font.pixelSize: 12; font.weight: Font.DemiBold
                                    horizontalAlignment: Text.AlignHCenter
                                    elide: Text.ElideRight; Layout.fillWidth: true
                                }
                                Text {
                                    text: root.devicesTileSubtitle
                                    color: root.hasExternalDevice ? "#D2B8FF" : "#9A97B0"
                                    font.family: "Adwaita Sans"; font.pixelSize: 11
                                    horizontalAlignment: Text.AlignHCenter
                                    elide: Text.ElideRight; Layout.fillWidth: true
                                }
                            }
                        }
                    }
                }

                // Bento Row 2: 3 truly equal centered matte tiles
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    BentoTile {
                        active: root.dndOn
                        title: "Do Not Disturb"
                        subtitle: root.dndOn ? "On" : "Off"
                        iconFile: root.dndOn ? "tb-bell-off.svg" : "tb-bell.svg"
                        onTileClicked: {
                            root.dndOn = !root.dndOn;
                            root.run("qdbus6 org.kde.kglobalaccel /component/plasmashell invokeShortcut 'toggle do not disturb'");
                        }
                    }

                    BentoTile {
                        active: root.nightWarm
                        title: "Night Light"
                        subtitle: root.nightTileSubtitle
                        iconFile: "cc-moon-light.svg"
                        onTileClicked: {
                            Brightness.NightLightInhibitor.toggleInhibition();
                            fullStatusSrc.connectSource(root.fullCmd);
                        }
                    }

                    BentoTile {
                        active: root.inhibitOn
                        title: "Keep Awake"
                        subtitle: root.inhibitOn ? "Active" : "Off"
                        iconFile: "cc-coffee.svg"
                        onTileClicked: {
                            root.inhibitOn = !root.inhibitOn;
                            root.run(root.inhibitScript + (root.inhibitOn ? " on" : " off"));
                        }
                    }
                }

                // Quiet hairline separating toggle deck from slider deck
                Rectangle {
                    Layout.fillWidth: true
                    Layout.topMargin: 2
                    Layout.bottomMargin: 2
                    Layout.preferredHeight: 1
                    color: Qt.rgba(1, 1, 1, 0.06)
                }

                // Tactile Pearl Mist Sliders + Neutral Aligned Circular Action Buttons
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    PillSlider {
                        barHeight: 40
                        iconSource: root.iconBase + "cc-sun.svg"
                        iconSourceDark: root.iconBase + "cc-sun-dark.svg"
                        value: root.brightPct
                        minValue: 5; maxValue: 100
                        onValueChangedByUser: function(v) {
                            root.brightPct = v;
                            var target = Math.max(1, Math.round((v / 100.0) * root.brightMax));
                            root.run("qdbus6 org.kde.Solid.PowerManagement /org/kde/Solid/PowerManagement/Actions/BrightnessControl setBrightness " + target);
                        }
                    }
                    SliderCircleBtn {
                        iconFile: "cc-sliders.svg"
                        onClicked: root.activeTab = "nightlight"
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    PillSlider {
                        barHeight: 40
                        iconSource: root.iconBase + (root.liveMuted ? "vol-mute.svg" : "cc-vol.svg")
                        iconSourceDark: root.iconBase + "cc-vol-dark.svg"
                        value: Math.min(root.boostVolume ? 150 : 100, root.liveVolPct)
                        valueText: root.liveMuted ? "Muted" : (root.liveVolPct + "%")
                        minValue: 0; maxValue: root.boostVolume ? 150 : 100
                        boostMark: root.boostVolume ? 100 : -1
                        muted: root.liveMuted
                        onIconClicked: root.toggleOutputMute()
                        onValueChangedByUser: function(v) {
                            if (root.defaultSink) {
                                root.defaultSink.volume = Math.max(0, Math.round(v * root.paNorm / 100));
                                if (v > 0) root.unmuteOutputIfNeeded();
                            } else {
                                root.volPct = v;
                                root.run("wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ " + (v / 100.0).toFixed(2));
                            }
                        }
                    }
                    SliderCircleBtn {
                        iconFile: root.activeOutputIcon
                        onClicked: { root.audioSubTab = "devices"; root.activeTab = "audio"; }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    PillSlider {
                        barHeight: 40
                        iconSource: root.iconBase + (root.liveMicMuted ? "cc-mic-mute.svg" : "cc-mic.svg")
                        iconSourceDark: root.iconBase + "cc-mic-dark.svg"
                        showIconDot: root.micInUse && !root.liveMicMuted
                        value: Math.min(root.boostVolume ? 150 : 100, root.liveMicPct)
                        valueText: root.liveMicMuted ? "Muted" : (root.liveMicPct + "%")
                        minValue: 0; maxValue: root.boostVolume ? 150 : 100
                        boostMark: root.boostVolume ? 100 : -1
                        muted: root.liveMicMuted
                        onIconClicked: root.toggleMicMute()
                        onValueChangedByUser: function(v) {
                            if (root.defaultSource) {
                                root.defaultSource.volume = Math.max(0, Math.round(v * root.paNorm / 100));
                                if (v > 0) root.unmuteMicIfNeeded();
                            } else {
                                root.micPct = v;
                                root.run("wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SOURCE@ " + (v / 100.0).toFixed(2));
                            }
                        }
                    }
                    SliderCircleBtn {
                        iconFile: root.liveMicMuted ? "cc-mic-mute.svg" : "cc-mic.svg"
                        active: root.liveMicMuted
                        showDot: root.micInUse && !root.liveMicMuted
                        onClicked: root.toggleMicMute()
                    }
                }

                Item { Layout.fillHeight: true }

                // Ambient Album-Art Glass Music Deck (tap title to toggle Shuffle/Repeat/App)
                MediaDeck {
                    id: mediaDeck
                    iconBase: root.iconBase
                    mediaModel: mprisModel
                    player: root.curPlayer
                    isPlaying: root.mediaPlaying
                    popupOpen: root.expanded && root.activeTab === "control"
                    onRequestClosePopup: root.expanded = false
                    onSelectPlayerIndex: function(idx) { mprisModel.currentIndex = idx; }
                }
            }

            // === SUB-VIEW: SOUND & MICROPHONE MIXER ===
            AudioView {
                visible: root.activeTab === "audio"
                Layout.fillWidth: true; Layout.fillHeight: true
                iconBase: root.iconBase
                sinkModel: sinkFilter
                sourceModel: sourceFilter
                sinkInputModel: sinkInputFilter
                sourceOutputModel: sourceOutputFilter
                cardModel: paCardModel
                defaultSink: root.defaultSink
                defaultSource: root.defaultSource
                boostVolume: root.boostVolume
                showInactiveDevices: root.showInactiveAudio
                subTab: root.audioSubTab
                onBackRequested: root.activeTab = "control"
                onOpenSettings: function(cmd) { root.expanded = false; root.run(cmd); }
                onBoostToggled: { paConfig.raiseMaximumVolume = !paConfig.raiseMaximumVolume; }
                onShowInactiveToggled: { root.showInactiveAudio = !root.showInactiveAudio; }
                onSubTabRequested: function(tab) { root.audioSubTab = tab; }
                onOutputMuteRequested: root.toggleOutputMute()
                onOutputUnmuteRequested: root.unmuteOutputIfNeeded()
                onMicMuteRequested: root.toggleMicMute()
                onMicUnmuteRequested: root.unmuteMicIfNeeded()
            }

            // === SUB-VIEW: NETWORKS ===
            NetworkView {
                visible: root.activeTab === "wifi"
                Layout.fillWidth: true; Layout.fillHeight: true
                iconBase: root.iconBase
                wifiOn: root.wifiOn
                wifiSsid: root.wifiSsid
                onBackRequested: root.activeTab = "control"
                onOpenSettings: function(cmd) { root.expanded = false; root.run(cmd); }
                onWifiStateChanged: function(enabled) { root.wifiOn = enabled; }
            }

            // === SUB-VIEW: BLUETOOTH & DEVICES ===
            BluetoothView {
                visible: root.activeTab === "bluetooth"
                Layout.fillWidth: true; Layout.fillHeight: true
                iconBase: root.iconBase
                onBackRequested: root.activeTab = "control"
                onOpenSettings: function(cmd) { root.expanded = false; root.run(cmd); }
            }

            // === SUB-VIEW: CONNECTED DEVICES (USB, Storage, Phones, Wireless) ===
            DevicesView {
                visible: root.activeTab === "devices"
                Layout.fillWidth: true; Layout.fillHeight: true
                iconBase: root.iconBase
                storageDevices: root.storageDevices
                portableDevices: root.portableDevices
                usbDevices: root.usbDevices
                connectDevices: root.connectDevices
                onBackRequested: root.activeTab = "control"
                onRefreshRequested: devicesSrc.connectSource(root.devicesCmd)
                onOpenSubView: function(tab) { root.activeTab = tab; }
                onOpenSettings: function(cmd) { root.expanded = false; root.run(cmd); }
            }

            // === SUB-VIEW: DISPLAY & NIGHT LIGHT ===
            NightLightView {
                visible: root.activeTab === "nightlight"
                popupOpen: root.expanded && root.activeTab === "nightlight"
                Layout.fillWidth: true; Layout.fillHeight: true
                iconBase: root.iconBase
                nightOn: root.nightOn
                nightTemp: root.nightTemp
                nightTarget: root.nightTarget
                screenBrightnessControl: screenBright
                kbdBrightnessControl: kbdBright
                onBackRequested: root.activeTab = "control"
                onRunCmd: function(c) { root.run(c); }
                onOpenSettings: function(cmd) { root.expanded = false; root.run(cmd); }
                onNightToggled: {
                    Brightness.NightLightInhibitor.toggleInhibition();
                    fullStatusSrc.connectSource(root.fullCmd);
                }
            }

            // === TAB: WEATHER ===
            ColumnLayout {
                visible: root.activeTab === "weather"
                Layout.fillWidth: true; Layout.fillHeight: true; spacing: 14

                SubHeader {
                    iconBase: root.iconBase
                    titleText: "Weather"
                    subtitleText: root.weatherCond
                    onBackClicked: root.activeTab = "control"
                }

                Rectangle {
                    Layout.fillWidth: true; Layout.preferredHeight: 152; radius: 16
                    color: Qt.rgba(1, 1, 1, 0.08)
                    RowLayout {
                        anchors.fill: parent; anchors.margins: 22; spacing: 16
                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 4
                            Text { text: "LOCAL WEATHER"; color: "#C5B8FF"; font.family: "Adwaita Sans"; font.pixelSize: 11; font.weight: Font.DemiBold; font.letterSpacing: 1.6 }
                            Text { text: root.tempText; color: "#F7F6FC"; font.family: "Noto Serif Display"; font.pixelSize: 52; font.weight: Font.Light }
                            Text { text: root.weatherCond; color: "#D6D2EC"; font.family: "Adwaita Sans"; font.pixelSize: 14 }
                        }
                        ColumnLayout {
                            spacing: 8
                            Text { text: "Feels " + root.feelsText; color: "#CFCBE6"; font.family: "Adwaita Sans"; font.pixelSize: 13 }
                            Text { text: "Humidity " + root.humidity + "%"; color: "#CFCBE6"; font.family: "Adwaita Sans"; font.pixelSize: 13 }
                            Text { text: "Wind " + root.windKmh + " km/h"; color: "#CFCBE6"; font.family: "Adwaita Sans"; font.pixelSize: 13 }
                        }
                    }
                }

                Text { Layout.leftMargin: 4; text: "5-day forecast"; color: "#9D99B5"; font.family: "Adwaita Sans"; font.pixelSize: 12; font.weight: Font.Medium }

                Rectangle {
                    Layout.fillWidth: true; implicitHeight: fcCol.implicitHeight + 16; radius: 16
                    color: Qt.rgba(1, 1, 1, 0.068)
                    ColumnLayout {
                        id: fcCol
                        anchors.fill: parent; anchors.margins: 8; spacing: 0
                        Repeater {
                            model: root.dailyForecast
                            delegate: Item {
                                Layout.fillWidth: true; Layout.preferredHeight: 44
                                Rectangle { visible: index > 0; anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right; anchors.leftMargin: 10; anchors.rightMargin: 10; height: 1; color: Qt.rgba(1, 1, 1, 0.06) }
                                RowLayout {
                                    anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                                    Text { text: modelData.date; color: "#F7F6FC"; font.family: "Adwaita Sans"; font.pixelSize: 13; font.weight: Font.Medium; Layout.preferredWidth: 68 }
                                    Text { text: modelData.cond; color: "#9D99B5"; font.family: "Adwaita Sans"; font.pixelSize: 13; Layout.fillWidth: true }
                                    Text { text: modelData.lo + "° / " + modelData.hi + "°"; color: "#C5B8FF"; font.family: "Adwaita Sans"; font.pixelSize: 13; font.weight: Font.Medium }
                                }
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

                SubHeader {
                    iconBase: root.iconBase
                    titleText: "Calendar"
                    subtitleText: root.fullDateLong
                    onBackClicked: root.activeTab = "control"
                }

                Rectangle {
                    Layout.fillWidth: true; Layout.preferredHeight: 96; radius: 16
                    color: Qt.rgba(1, 1, 1, 0.08)
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 18; spacing: 2
                        Text { text: root.fullClockSec; color: "#F7F6FC"; font.family: "Noto Serif Display"; font.pixelSize: 40; font.weight: Font.Light }
                        Text { text: root.fullDateLong; color: "#C5B8FF"; font.family: "Adwaita Sans"; font.pixelSize: 13; font.weight: Font.Medium }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true; Layout.fillHeight: true; radius: 16
                    color: Qt.rgba(1, 1, 1, 0.068)
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 18; spacing: 12
                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                text: "‹"; color: "#C5B8FF"; font.pixelSize: 22
                                MouseArea { anchors.fill: parent; anchors.margins: -8; cursorShape: Qt.PointingHandCursor; onClicked: { if (root.calMonth === 0) { root.calMonth = 11; root.calYear -= 1; } else root.calMonth -= 1; } }
                            }
                            Text { Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter; text: Qt.formatDate(new Date(root.calYear, root.calMonth, 1), "MMMM yyyy"); color: "#F7F6FC"; font.family: "Adwaita Sans"; font.pixelSize: 15; font.weight: Font.DemiBold }
                            Text {
                                text: "›"; color: "#C5B8FF"; font.pixelSize: 22
                                MouseArea { anchors.fill: parent; anchors.margins: -8; cursorShape: Qt.PointingHandCursor; onClicked: { if (root.calMonth === 11) { root.calMonth = 0; root.calYear += 1; } else root.calMonth += 1; } }
                            }
                        }
                        GridLayout {
                            Layout.fillWidth: true; columns: 7; columnSpacing: 6; rowSpacing: 6
                            Repeater {
                                model: ["Su", "Mo", "Tu", "We", "Th", "Fr", "Sa"]
                                Text { Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter; text: modelData; color: "#9692AD"; font.family: "Adwaita Sans"; font.pixelSize: 12; font.weight: Font.Medium }
                            }
                            Repeater {
                                model: root.calendarCells(root.calYear, root.calMonth)
                                Rectangle {
                                    Layout.fillWidth: true; Layout.preferredHeight: 38; radius: 19
                                    color: modelData.today ? "#8E5CD9" : "transparent"
                                    Text { anchors.centerIn: parent; text: modelData.day; color: modelData.today ? "#FFFFFF" : "#ECE9F8"; font.family: "Adwaita Sans"; font.pixelSize: 13; font.weight: modelData.today ? Font.Bold : Font.Normal }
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
                    iconBase: root.iconBase
                    titleText: "Power & Battery"
                    subtitleText: root.profileLabel(root.livePowerProfile) + " mode"
                    rightIcon: "cc-gear.svg"
                    onBackClicked: root.activeTab = "control"
                    onRightClicked: { root.expanded = false; root.run("nohup kcmshell6 kcm_powerdevilprofilesconfig >/dev/null 2>&1 &"); }
                }

                Rectangle {
                    Layout.fillWidth: true; Layout.preferredHeight: 160; radius: 16
                    color: Qt.rgba(1, 1, 1, 0.08)

                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 22; spacing: 12
                        RowLayout {
                            Layout.fillWidth: true; spacing: 14
                            Image { visible: root.batStatus === "Charging"; source: root.iconBase + "cc-bolt.svg"; Layout.preferredWidth: 20; Layout.preferredHeight: 20; sourceSize.width: 20; sourceSize.height: 20; smooth: true }
                            Text { text: root.batPct + "%"; color: "#F8F6FE"; font.family: "Noto Serif Display"; font.pixelSize: 50; font.weight: Font.Light }
                            ColumnLayout {
                                spacing: 2; Layout.fillWidth: true
                                Text { text: root.batteryLabel(root.batStatus); color: "#ECE9F8"; font.family: "Adwaita Sans"; font.pixelSize: 15; font.weight: Font.Medium }
                                Text {
                                    text: {
                                        var parts = [];
                                        if (root.batTime !== "") parts.push(root.batStatus === "Charging" ? (root.batTime + " to full") : (root.batTime + " left"));
                                        if (root.batWatts > 0) parts.push(root.batWatts.toFixed(1) + " W");
                                        return parts.length > 0 ? parts.join("  ·  ") : root.profileLabel(root.livePowerProfile);
                                    }
                                    color: "#A4A0BE"; font.family: "Adwaita Sans"; font.pixelSize: 13
                                }
                            }
                        }
                        Rectangle {
                            Layout.fillWidth: true; Layout.preferredHeight: 8; radius: 4; color: Qt.rgba(1, 1, 1, 0.09)
                            Rectangle {
                                height: parent.height; radius: 4
                                width: Math.max(10, parent.width * Math.max(0, Math.min(100, root.batPct)) / 100)
                                color: root.batStatus === "Charging" ? "#5CE0A4" : (root.batPct <= 20 ? "#F46C88" : "#F2F0FA")
                                Behavior on width { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                            }
                        }
                        RowLayout {
                            visible: root.batHealth >= 0 || root.batCycles >= 0
                            Layout.fillWidth: true; spacing: 16
                            Text { visible: root.batHealth >= 0; text: "Health " + root.batHealth + "%"; color: "#9E99B8"; font.family: "Adwaita Sans"; font.pixelSize: 12 }
                            Text { visible: root.batCycles >= 0; text: root.batCycles + " cycles"; color: "#9E99B8"; font.family: "Adwaita Sans"; font.pixelSize: 12 }
                            Item { Layout.fillWidth: true }
                        }
                    }
                }

                Text { Layout.leftMargin: 4; text: "Power mode"; color: "#D8D3EE"; font.family: "Adwaita Sans"; font.pixelSize: 14; font.weight: Font.DemiBold }

                Rectangle {
                    Layout.fillWidth: true; implicitHeight: ppGroup.implicitHeight; radius: 16
                    color: Qt.rgba(1, 1, 1, 0.075)
                    ColumnLayout {
                        id: ppGroup; width: parent.width; spacing: 0
                        Repeater {
                            model: [
                                {"id": "power-saver", "title": "Power Saver", "sub": "Extended battery life", "icon": "cc-leaf.svg"},
                                {"id": "balanced", "title": "Balanced", "sub": "Everyday performance", "icon": "cc-gauge.svg"},
                                {"id": "performance", "title": "Performance", "sub": "Maximum throughput", "icon": "cc-rocket.svg"}
                            ]
                            delegate: Item {
                                Layout.fillWidth: true; Layout.preferredHeight: 60
                                Rectangle { visible: index > 0; anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right; anchors.leftMargin: 64; anchors.rightMargin: 16; height: 1; color: Qt.rgba(1, 1, 1, 0.06) }
                                Rectangle {
                                    anchors.fill: parent
                                    topLeftRadius: index === 0 ? 16 : 0; topRightRadius: index === 0 ? 16 : 0
                                    bottomLeftRadius: index === 2 ? 16 : 0; bottomRightRadius: index === 2 ? 16 : 0
                                    color: ppMa.containsMouse ? Qt.rgba(1, 1, 1, 0.07) : (root.livePowerProfile === modelData.id ? Qt.rgba(0.56, 0.36, 0.85, 0.16) : "transparent")
                                }
                                RowLayout {
                                    anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 16; spacing: 12
                                    Rectangle {
                                        Layout.preferredWidth: 36; Layout.preferredHeight: 36; radius: 18
                                        color: root.livePowerProfile === modelData.id ? "#8E5CD9" : Qt.rgba(1, 1, 1, 0.11)
                                        Image { anchors.centerIn: parent; source: root.iconBase + modelData.icon; width: 18; height: 18; sourceSize.width: 18; sourceSize.height: 18; smooth: true }
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true; spacing: 1
                                        Text { text: modelData.title; color: "#F7F6FC"; font.family: "Adwaita Sans"; font.pixelSize: 13; font.weight: root.livePowerProfile === modelData.id ? Font.DemiBold : Font.Medium; elide: Text.ElideRight; Layout.fillWidth: true }
                                        Text { text: modelData.sub; color: "#9692AD"; font.family: "Adwaita Sans"; font.pixelSize: 11; elide: Text.ElideRight; Layout.fillWidth: true }
                                    }
                                    Image { visible: root.livePowerProfile === modelData.id; source: root.iconBase + "cc-check.svg"; Layout.preferredWidth: 15; Layout.preferredHeight: 15; sourceSize.width: 15; sourceSize.height: 15; smooth: true }
                                }
                                MouseArea {
                                    id: ppMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: root.setPowerProfile(modelData.id)
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true; Layout.preferredHeight: 60; radius: 16
                    color: Qt.rgba(1, 1, 1, 0.08)
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14; spacing: 12
                        Rectangle {
                            Layout.preferredWidth: 36; Layout.preferredHeight: 36; radius: 18
                            color: root.inhibitOn ? "#8E5CD9" : Qt.rgba(1, 1, 1, 0.11)
                            Image { anchors.centerIn: parent; source: root.iconBase + "cc-coffee.svg"; width: 17; height: 17; sourceSize.width: 17; sourceSize.height: 17; smooth: true }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 1
                            Text { text: "Keep awake"; color: "#F7F6FC"; font.family: "Adwaita Sans"; font.pixelSize: 13; font.weight: Font.DemiBold; elide: Text.ElideRight; Layout.fillWidth: true }
                            Text { text: root.inhibitOn ? "Sleep and lid-close paused" : "Pause automatic sleep and lock"; color: "#9A97B0"; font.family: "Adwaita Sans"; font.pixelSize: 11; elide: Text.ElideRight; Layout.fillWidth: true }
                        }
                        Rectangle {
                            Layout.preferredWidth: 44; Layout.preferredHeight: 26; radius: 13
                            color: root.inhibitOn ? "#8E5CD9" : Qt.rgba(1, 1, 1, 0.13)
                            Behavior on color { ColorAnimation { duration: 140 } }
                            Rectangle { width: 20; height: 20; radius: 10; anchors.verticalCenter: parent.verticalCenter; x: root.inhibitOn ? 21 : 3; color: "#FFFFFF"; Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } } }
                        }
                    }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: { root.inhibitOn = !root.inhibitOn; root.run(root.inhibitScript + (root.inhibitOn ? " on" : " off")); }
                    }
                }

                Item { Layout.fillHeight: true }
            }

            // === SUB-VIEW: KDE CONNECT ===
            ColumnLayout {
                visible: root.activeTab === "connect"
                Layout.fillWidth: true; Layout.fillHeight: true; spacing: 16

                SubHeader {
                    iconBase: root.iconBase
                    titleText: "KDE Connect"
                    subtitleText: root.connectDevices.length + " paired device" + (root.connectDevices.length === 1 ? "" : "s")
                    rightIcon: "cc-refresh.svg"
                    onBackClicked: root.activeTab = "control"
                    onRightClicked: fullStatusSrc.connectSource(root.fullCmd)
                }

                ListView {
                    Layout.fillWidth: true; Layout.fillHeight: true; clip: true; spacing: 14
                    model: root.connectDevices

                    delegate: Rectangle {
                        width: ListView.view.width; implicitHeight: kcInner.implicitHeight + 32; height: implicitHeight; radius: 16
                        color: Qt.rgba(1, 1, 1, 0.08)

                        ColumnLayout {
                            id: kcInner
                            anchors.fill: parent; anchors.margins: 16; spacing: 14
                            RowLayout {
                                Layout.fillWidth: true; spacing: 12
                                Rectangle {
                                    Layout.preferredWidth: 42; Layout.preferredHeight: 42; radius: 21
                                    color: modelData.reachable ? "#8E5CD9" : Qt.rgba(1, 1, 1, 0.11)
                                    Image { anchors.centerIn: parent; source: root.iconBase + "cc-phone-big.svg"; width: 20; height: 20; sourceSize.width: 20; sourceSize.height: 20; smooth: true }
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 1
                                    Text { text: modelData.name; color: "#F7F6FC"; font.family: "Adwaita Sans"; font.pixelSize: 14; font.weight: Font.DemiBold; elide: Text.ElideRight; Layout.fillWidth: true }
                                    Text {
                                        text: modelData.reachable ? (modelData.battery >= 0 ? ("Connected, " + modelData.battery + "%") : "Connected") : "Offline"
                                        color: modelData.reachable ? "#C5B8FF" : "#9692AD"
                                        font.family: "Adwaita Sans"; font.pixelSize: 12
                                    }
                                }
                            }

                            GridLayout {
                                id: kcActionsGrid
                                Layout.fillWidth: true; columns: 2; columnSpacing: 8; rowSpacing: 8
                                opacity: modelData.reachable ? 1.0 : 0.42
                                Repeater {
                                    model: [
                                        {"label": "Ring", "icon": "cc-ring.svg", "cmd": "kdeconnect-cli -d " + modelData.id + " --ring", "close": false, "primary": true},
                                        {"label": "Send clip", "icon": "cc-send.svg", "cmd": "kdeconnect-cli -d " + modelData.id + " --send-clipboard", "close": false, "primary": false},
                                        {"label": "Ping", "icon": "tb-bell.svg", "cmd": "kdeconnect-cli -d " + modelData.id + " --ping", "close": false, "primary": false},
                                        {"label": "Files", "icon": "cc-folder.svg", "cmd": "nohup kioclient exec kdeconnect://" + modelData.id + "/ >/dev/null 2>&1 &", "close": true, "primary": false}
                                    ]
                                    Rectangle {
                                        Layout.fillWidth: true; Layout.preferredHeight: 40; radius: 20
                                        color: (modelData.primary && kcActionsGrid.opacity > 0.5) ? (kBtnMa.containsMouse ? "#A374EA" : "#8E5CD9") : (kBtnMa.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.085))
                                        RowLayout {
                                            anchors.centerIn: parent; spacing: 7
                                            Image { source: root.iconBase + modelData.icon; Layout.preferredWidth: 14; Layout.preferredHeight: 14; sourceSize.width: 14; sourceSize.height: 14; smooth: true }
                                            Text { text: modelData.label; color: "#F7F6FC"; font.family: "Adwaita Sans"; font.pixelSize: 12; font.weight: Font.Medium }
                                        }
                                        MouseArea {
                                            id: kBtnMa; anchors.fill: parent; enabled: kcActionsGrid.opacity > 0.5; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: { if (modelData.close) root.expanded = false; root.run(modelData.cmd); }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true; Layout.preferredHeight: 42; radius: 21
                    color: kcAppMa.containsMouse ? Qt.rgba(1, 1, 1, 0.125) : Qt.rgba(1, 1, 1, 0.08)
                    Text { anchors.centerIn: parent; text: "Open KDE Connect"; color: "#F7F6FC"; font.family: "Adwaita Sans"; font.pixelSize: 13; font.weight: Font.Medium }
                    MouseArea { id: kcAppMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { root.expanded = false; root.run("nohup kdeconnect-app >/dev/null 2>&1 &"); } }
                }
            }

            // === SUB-VIEW: NOTIFICATIONS & DND (Interactive!) ===
            ColumnLayout {
                visible: root.activeTab === "notifications"
                Layout.fillWidth: true; Layout.fillHeight: true; spacing: 14

                SubHeader {
                    iconBase: root.iconBase
                    titleText: "Notifications"
                    subtitleText: root.dndOn ? "Do not disturb" : (notifModel.count === 0 ? "All caught up" : (notifModel.count + (notifModel.count === 1 ? " notification" : " notifications")))
                    rightIcon: "cc-trash.svg"
                    onBackClicked: root.activeTab = "control"
                    onRightClicked: notifModel.clear(NotificationManager.Notifications.ClearExpired)
                }

                Rectangle {
                    Layout.fillWidth: true; Layout.preferredHeight: 58; radius: 16
                    color: Qt.rgba(1, 1, 1, 0.08)
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14; spacing: 12
                        Rectangle {
                            Layout.preferredWidth: 34; Layout.preferredHeight: 34; radius: 17
                            color: root.dndOn ? "#8E5CD9" : Qt.rgba(1, 1, 1, 0.11)
                            Image { anchors.centerIn: parent; source: root.iconBase + (root.dndOn ? "tb-bell-off.svg" : "tb-bell.svg"); width: 16; height: 16; sourceSize.width: 16; sourceSize.height: 16; smooth: true }
                        }
                        Text { text: "Do not disturb"; color: "#F7F6FC"; font.family: "Adwaita Sans"; font.pixelSize: 13; font.weight: Font.DemiBold; Layout.fillWidth: true }
                        Rectangle {
                            Layout.preferredWidth: 44; Layout.preferredHeight: 26; radius: 13
                            color: root.dndOn ? "#8E5CD9" : Qt.rgba(1, 1, 1, 0.13)
                            Behavior on color { ColorAnimation { duration: 140 } }
                            Rectangle { width: 20; height: 20; radius: 10; anchors.verticalCenter: parent.verticalCenter; x: root.dndOn ? 21 : 3; color: "#FFFFFF"; Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } } }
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

                Rectangle {
                    Layout.fillWidth: true; Layout.fillHeight: true; radius: 16
                    color: Qt.rgba(1, 1, 1, 0.065); clip: true

                    Text {
                        visible: notifModel.count === 0
                        anchors.centerIn: parent
                        text: "No notifications"
                        color: "#9692AD"
                        font.family: "Adwaita Sans"; font.pixelSize: 14
                    }

                    ListView {
                        visible: notifModel.count > 0
                        anchors.fill: parent; clip: true
                        model: notifModel

                        delegate: Item {
                            id: notifRow
                            readonly property int rowIdx: index
                            readonly property var actNames: model.actionNames || []
                            readonly property var actLabels: model.actionLabels || []
                            readonly property var extraActions: {
                                var list = [];
                                for (var i = 0; i < actNames.length; i++) {
                                    var aid = String(actNames[i]);
                                    if (aid === "default") continue;
                                    var lbl = (i < actLabels.length && actLabels[i]) ? String(actLabels[i]) : aid;
                                    list.push({"id": aid, "label": lbl});
                                }
                                return list;
                            }
                            readonly property bool canOpen: !!(model.hasDefaultAction || (model.urls && model.urls.length > 0) || (model.desktopEntry && String(model.desktopEntry) !== ""))

                            width: ListView.view.width
                            implicitHeight: nInner.implicitHeight + 28
                            height: implicitHeight

                            Rectangle {
                                visible: index > 0
                                anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
                                anchors.leftMargin: 16; anchors.rightMargin: 16; height: 1
                                color: Qt.rgba(1, 1, 1, 0.06)
                            }

                            Rectangle {
                                anchors.fill: parent
                                topLeftRadius: index === 0 ? 16 : 0; topRightRadius: index === 0 ? 16 : 0
                                bottomLeftRadius: index === notifModel.count - 1 ? 16 : 0; bottomRightRadius: index === notifModel.count - 1 ? 16 : 0
                                color: nOpenMa.containsMouse ? Qt.rgba(1, 1, 1, 0.065) : "transparent"
                            }

                            MouseArea {
                                id: nOpenMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: notifRow.canOpen ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: root.openNotification(notifRow.rowIdx, !!model.hasDefaultAction, model.actionNames, model.urls, model.desktopEntry, !!model.expired)
                            }

                            RowLayout {
                                id: nInner
                                anchors.fill: parent
                                anchors.leftMargin: 16; anchors.rightMargin: 12
                                anchors.topMargin: 14; anchors.bottomMargin: 14
                                spacing: 10

                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 4

                                    RowLayout {
                                        Layout.fillWidth: true; spacing: 8
                                        Text {
                                            text: String(model.applicationName || "System")
                                            color: "#C5B8FF"; font.family: "Adwaita Sans"; font.pixelSize: 12; font.weight: Font.DemiBold
                                            elide: Text.ElideRight; Layout.fillWidth: true
                                        }
                                        Text {
                                            text: root.relTime(model.updated || model.created)
                                            color: "#8E8AA8"; font.family: "Adwaita Sans"; font.pixelSize: 12
                                        }
                                    }

                                    Text {
                                        text: String(model.summary || "")
                                        color: "#F8F6FE"; font.family: "Adwaita Sans"; font.pixelSize: 14; font.weight: Font.Medium
                                        elide: Text.ElideRight; maximumLineCount: 2; wrapMode: Text.WordWrap
                                        Layout.fillWidth: true
                                    }

                                    Text {
                                        visible: String(model.body || "") !== ""
                                        text: String(model.body || "")
                                        color: "#B4AFCB"; font.family: "Adwaita Sans"; font.pixelSize: 13
                                        elide: Text.ElideRight; maximumLineCount: 2; wrapMode: Text.WordWrap
                                        Layout.fillWidth: true
                                    }

                                    Flow {
                                        visible: notifRow.extraActions.length > 0 && !model.expired
                                        Layout.fillWidth: true
                                        Layout.topMargin: 4
                                        spacing: 8
                                        Repeater {
                                            model: notifRow.extraActions
                                            Rectangle {
                                                height: 28; width: actLbl.implicitWidth + 20; radius: 9
                                                color: actMa.containsMouse ? Qt.rgba(0.79, 0.64, 1.0, 0.28) : Qt.rgba(1, 1, 1, 0.08)
                                                Text { id: actLbl; anchors.centerIn: parent; text: modelData.label; color: "#F3F2F8"; font.family: "Adwaita Sans"; font.pixelSize: 12; font.weight: Font.Medium }
                                                MouseArea {
                                                    id: actMa; anchors.fill: parent
                                                    hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                    onClicked: {
                                                        notifModel.invokeAction(notifModel.index(notifRow.rowIdx, 0), modelData.id, NotificationManager.Notifications.Close);
                                                        root.expanded = false;
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                ColumnLayout {
                                    Layout.alignment: Qt.AlignTop
                                    spacing: 6
                                    Item {
                                        Layout.preferredWidth: 26; Layout.preferredHeight: 26
                                        Image { anchors.centerIn: parent; source: root.iconBase + "cc-x.svg"; width: 13; height: 13; sourceSize.width: 13; sourceSize.height: 13; smooth: true; opacity: xMa.containsMouse ? 1.0 : 0.50 }
                                        MouseArea { id: xMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: notifModel.close(notifModel.index(notifRow.rowIdx, 0)) }
                                    }
                                    Item {
                                        visible: !!model.configurable
                                        Layout.preferredWidth: 26; Layout.preferredHeight: 26
                                        Image { anchors.centerIn: parent; source: root.iconBase + "cc-gear.svg"; width: 13; height: 13; sourceSize.width: 13; sourceSize.height: 13; smooth: true; opacity: cfgMa.containsMouse ? 1.0 : 0.50 }
                                        MouseArea { id: cfgMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: notifModel.configure(notifModel.index(notifRow.rowIdx, 0)) }
                                    }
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
                    iconBase: root.iconBase
                    titleText: "Clipboard"
                    subtitleText: "Press Meta + V anywhere"
                    rightIcon: "cc-trash.svg"
                    onBackClicked: root.activeTab = "control"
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
                            height: isImage ? 104 : (isUrl ? 82 : Math.max(50, Math.min(84, clipTxt.implicitHeight + 22)))
                            radius: 16
                            color: cMa.containsMouse ? Qt.rgba(1, 1, 1, 0.125) : Qt.rgba(1, 1, 1, 0.075)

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
