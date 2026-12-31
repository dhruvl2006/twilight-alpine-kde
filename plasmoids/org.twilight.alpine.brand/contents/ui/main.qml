import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.taskmanager as TaskManager
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.extras as PlasmaExtras
import org.kde.plasma.plasma5support as Plasma5Support

PlasmoidItem {
    id: root
    preferredRepresentation: compactRepresentation
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground

    property string selectedCategory: "All Apps"
    property string searchQuery: ""
    property var allApps: []
    property var filteredApps: []

    readonly property string listScript: "python3 " + Qt.resolvedUrl("../scripts/list_apps.py").toString().replace("file://", "")
    readonly property string iconBase: "file://" + Qt.resolvedUrl("../icons/").toString().replace("file://", "")

    TaskManager.VirtualDesktopInfo {
        id: desktopInfo
    }

    readonly property int currentDesktopIdx: {
        var ids = desktopInfo.desktopIds;
        var cur = desktopInfo.currentDesktop;
        for (var i = 0; i < ids.length; i++) {
            if (ids[i] === cur) return i;
        }
        return 0;
    }

    readonly property string workspaceBadgeText: {
        var num = (currentDesktopIdx + 1 < 10 ? "0" : "") + (currentDesktopIdx + 1);
        var names = desktopInfo.desktopNames;
        var raw = (names && currentDesktopIdx < names.length) ? names[currentDesktopIdx] : "Core";
        var pretty = raw.charAt(0).toUpperCase() + raw.slice(1).toLowerCase();
        return num + " · " + pretty;
    }

    readonly property var defaultPinnedApps: [
        {"name": "VS Code", "icon": "vscode", "cmd": "code"},
        {"name": "Kitty", "icon": "kitty", "cmd": "kitty"},
        {"name": "Brave", "icon": "brave-desktop", "cmd": "brave"},
        {"name": "Dolphin", "icon": "org.kde.dolphin", "cmd": "dolphin"},
        {"name": "System Monitor", "icon": "utilities-system-monitor", "cmd": "plasma-systemmonitor"}
    ]

    property var pinnedApps: defaultPinnedApps
    property var dockPins: []
    property var ctxApp: null
    property bool ctxIsPinned: false
    property string ctxDockUrl: ""
    property bool ctxInDock: false

    function resolveDockUrl(appObj) {
        if (!appObj) return "";
        if (appObj.desktop) return "applications:" + appObj.desktop;
        for (var i = 0; i < root.allApps.length; i++) {
            var a = root.allApps[i];
            if (a.desktop && (a.name === appObj.name || (a.cmd && appObj.cmd && a.cmd === appObj.cmd))) {
                return "applications:" + a.desktop;
            }
        }
        return "";
    }

    function dockAliasFor(urlStr) {
        if (urlStr === "applications:org.kde.dolphin.desktop") return "preferred://filemanager";
        return "";
    }

    function isUrlInDock(urlStr) {
        if (!urlStr) return false;
        var alias = root.dockAliasFor(urlStr);
        for (var i = 0; i < root.dockPins.length; i++) {
            var cur = String(root.dockPins[i]);
            if (cur === urlStr || (alias && cur === alias)) return true;
        }
        return false;
    }

    function toggleDockPin(urlStr) {
        if (!urlStr) return;
        var alias = root.dockAliasFor(urlStr);
        var next = [];
        var removed = false;
        for (var i = 0; i < root.dockPins.length; i++) {
            var cur = String(root.dockPins[i]);
            if (cur === urlStr || (alias && cur === alias)) {
                removed = true;
            } else {
                next.push(cur);
            }
        }
        if (!removed) next.push(urlStr);
        root.dockPins = next;
        root.ctxInDock = !removed;
        var payload = JSON.stringify(next).replace(/'/g, "'\\''");
        var rev = String(Date.now());
        var notifyJs = "var ps = panels(); for (var i = 0; i < ps.length; i++) { var ws = ps[i].widgets(); for (var j = 0; j < ws.length; j++) { if (ws[j].type.slice(-5) === '.dock') { ws[j].currentConfigGroup = ['General']; ws[j].writeConfig('pinsRev', '" + rev + "'); } } }";
        launchExec.connectSource(
            "mkdir -p \"$HOME/.local/share\" && printf '%s' '" + payload + "' > \"$HOME/.local/share/twilight-dock-pins.json\" && qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript \"" + notifyJs + "\" >/dev/null 2>&1 || true"
        );
    }

    function reloadDockPins() {
        dockPinsLoader.connectSource("cat \"$HOME/.local/share/twilight-dock-pins.json\" 2>/dev/null || true");
    }

    function isAppPinned(appObj) {
        if (!appObj) return false;
        for (var i = 0; i < root.pinnedApps.length; i++) {
            var p = root.pinnedApps[i];
            if (p.name === appObj.name || (p.cmd && appObj.cmd && p.cmd === appObj.cmd)) return true;
        }
        return false;
    }

    function savePins() {
        var payload = JSON.stringify(root.pinnedApps).replace(/'/g, "'\\''");
        launchExec.connectSource("mkdir -p \"$HOME/.local/share\" && printf '%s' '" + payload + "' > \"$HOME/.local/share/twilight-launcher-pins.json\"");
    }

    function togglePin(appObj) {
        if (!appObj) return;
        var next = [];
        var removed = false;
        for (var i = 0; i < root.pinnedApps.length; i++) {
            var p = root.pinnedApps[i];
            if (p.name === appObj.name || (p.cmd && appObj.cmd && p.cmd === appObj.cmd)) {
                removed = true;
            } else {
                next.push(p);
            }
        }
        if (!removed) {
            next.push({
                "name": appObj.name,
                "icon": appObj.icon,
                "cmd": appObj.cmd,
                "desktop": appObj.desktop || "",
                "path": appObj.path || ""
            });
        }
        root.pinnedApps = next;
        root.savePins();
    }

    function openAppMenu(appObj, anchorItem) {
        root.ctxApp = appObj;
        root.ctxIsPinned = root.isAppPinned(appObj);
        root.ctxDockUrl = root.resolveDockUrl(appObj);
        root.ctxInDock = root.isUrlInDock(root.ctxDockUrl);
        launcherMenu.visualParent = anchorItem;
        launcherMenu.openRelative();
    }

    Plasma5Support.DataSource {
        id: dockPinsLoader
        engine: "executable"
        onNewData: function(src, data) {
            if (data && data.stdout) {
                var raw = data.stdout.trim();
                if (raw.length > 1) {
                    try {
                        var parsed = JSON.parse(raw);
                        if (Array.isArray(parsed)) root.dockPins = parsed;
                    } catch (e) {}
                }
            }
            disconnectSource(src);
        }
    }

    Plasma5Support.DataSource {
        id: pinsLoader
        engine: "executable"
        onNewData: function(src, data) {
            if (data && data.stdout) {
                var raw = data.stdout.trim();
                if (raw.length > 1) {
                    try {
                        var parsed = JSON.parse(raw);
                        if (Array.isArray(parsed)) root.pinnedApps = parsed;
                    } catch (e) {}
                }
            }
            disconnectSource(src);
        }
    }

    Component.onCompleted: {
        pinsLoader.connectSource("cat \"$HOME/.local/share/twilight-launcher-pins.json\" 2>/dev/null || true");
        root.reloadDockPins();
    }

    PlasmaExtras.Menu {
        id: launcherMenu
        placement: PlasmaExtras.Menu.BottomPosedLeftAlignedPopup

        PlasmaExtras.MenuItem {
            text: root.ctxApp ? ("Launch " + root.ctxApp.name) : "Launch"
            icon: "system-run"
            onClicked: {
                if (root.ctxApp && root.ctxApp.cmd) root.launchApp(root.ctxApp.cmd);
            }
        }

        PlasmaExtras.MenuItem { separator: true }

        PlasmaExtras.MenuItem {
            text: root.ctxIsPinned ? "Unpin from Launcher" : "Pin to Launcher"
            icon: root.ctxIsPinned ? "window-unpin" : "window-pin"
            onClicked: {
                if (root.ctxApp) root.togglePin(root.ctxApp);
            }
        }

        PlasmaExtras.MenuItem {
            text: root.ctxInDock ? "Remove from Dock" : "Add to Dock"
            icon: root.ctxInDock ? "list-remove" : "list-add"
            visible: root.ctxDockUrl !== ""
            onClicked: {
                if (root.ctxDockUrl) root.toggleDockPin(root.ctxDockUrl);
            }
        }

        PlasmaExtras.MenuItem {
            text: "Copy Command"
            icon: "edit-copy"
            enabled: !!(root.ctxApp && root.ctxApp.cmd)
            onClicked: {
                if (!root.ctxApp || !root.ctxApp.cmd) return;
                var safe = String(root.ctxApp.cmd).replace(/'/g, "'\\''");
                launchExec.connectSource("printf '%s' '" + safe + "' | wl-copy");
            }
        }

        PlasmaExtras.MenuItem {
            text: "Show Desktop File"
            icon: "document-open-folder"
            visible: !!(root.ctxApp && root.ctxApp.path)
            onClicked: {
                if (!root.ctxApp || !root.ctxApp.path) return;
                var safe = String(root.ctxApp.path).replace(/'/g, "'\\''");
                root.expanded = false;
                launchExec.connectSource("nohup dolphin --select '" + safe + "' >/dev/null 2>&1 &");
            }
        }
    }

    readonly property var categories: [
        {"id": "All Apps", "icon": "cat-all.svg"},
        {"id": "Development", "icon": "cat-dev.svg"},
        {"id": "Internet", "icon": "cat-net.svg"},
        {"id": "System", "icon": "cat-sys.svg"},
        {"id": "Media", "icon": "cat-media.svg"},
        {"id": "Games", "icon": "cat-games.svg"},
        {"id": "Office", "icon": "cat-office.svg"},
        {"id": "Utilities", "icon": "cat-util.svg"}
    ]

    function applyFilter() {
        var q = root.searchQuery.trim().toLowerCase();
        var cat = root.selectedCategory;
        var out = [];
        for (var i = 0; i < root.allApps.length; i++) {
            var a = root.allApps[i];
            if (cat !== "All Apps" && q === "" && a.cat !== cat) continue;
            if (q !== "") {
                var hay = (a.name + " " + a.desc + " " + a.cat).toLowerCase();
                if (hay.indexOf(q) === -1) continue;
            }
            out.push(a);
        }
        if (q !== "") {
            out.sort(function(x, y) {
                var xs = x.name.toLowerCase().indexOf(q) === 0 ? 0 : 1;
                var ys = y.name.toLowerCase().indexOf(q) === 0 ? 0 : 1;
                if (xs !== ys) return xs - ys;
                return x.name.localeCompare(y.name);
            });
        }
        root.filteredApps = out;
    }

    Plasma5Support.DataSource {
        id: appListSrc
        engine: "executable"
        onNewData: function(src, data) {
            if (data && data.stdout) {
                try {
                    root.allApps = JSON.parse(data.stdout.trim());
                    root.applyFilter();
                } catch (e) {}
            }
            disconnectSource(src);
        }
    }

    Plasma5Support.DataSource {
        id: launchExec
        engine: "executable"
        onNewData: function(src, data) { disconnectSource(src); }
    }

    function launchApp(cmd) {
        root.expanded = false;
        launchExec.connectSource("nohup sh -c '" + cmd.replace(/'/g, "'\\''") + "' >/dev/null 2>&1 &");
    }

    onExpandedChanged: {
        if (root.expanded) {
            root.searchQuery = "";
            root.selectedCategory = "All Apps";
            root.reloadDockPins();
            if (root.allApps.length === 0) {
                appListSrc.connectSource(root.listScript);
            } else {
                root.applyFilter();
            }
        }
    }

    // TOP-LEFT COMPACT LAUNCHER BUTTON (clean minimal Arch crest, no box highlight)
    compactRepresentation: Item {
        Layout.minimumWidth: 34
        Layout.preferredWidth: 36
        Layout.fillHeight: true

        Image {
            anchors.centerIn: parent
            source: root.iconBase + "nexus-arch.svg"
            sourceSize.width: 22; sourceSize.height: 22; width: 22; height: 22; smooth: true
            scale: brandMouse.pressed ? 0.94 : (brandMouse.containsMouse ? 1.08 : 1.0)
            opacity: (brandMouse.containsMouse || root.expanded) ? 1.0 : 0.86
            Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: 110 } }
        }

        Rectangle {
            visible: root.expanded
            width: 14; height: 2; radius: 1
            color: "#C9A6FF"
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 6
            anchors.horizontalCenter: parent.horizontalCenter
        }

        MouseArea {
            id: brandMouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton
            cursorShape: Qt.PointingHandCursor
            onClicked: function(m) {
                if (m.button === Qt.MiddleButton) {
                    launchExec.connectSource("qdbus6 org.kde.kglobalaccel /component/kwin invokeShortcut Overview");
                } else {
                    root.expanded = !root.expanded;
                }
            }
        }
    }

    // FULL NEXUS LAUNCHER (No double branding, spacious comfortable scale, 1:1 square tiles!)
    fullRepresentation: Item {
        Layout.minimumWidth: 900
        Layout.minimumHeight: 640
        Layout.preferredWidth: 960
        Layout.preferredHeight: 680

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 20
            spacing: 16

            // HERO TITLE ROW
            RowLayout {
                Layout.fillWidth: true
                spacing: 14

                Rectangle {
                    width: 48; height: 48; radius: 14
                    color: Qt.rgba(0.76, 0.58, 1.0, 0.16)
                    border.width: 0

                    Image { anchors.centerIn: parent; source: root.iconBase + "launcher-badge.svg"; width: 24; height: 24; sourceSize.width: 24; sourceSize.height: 24; smooth: true }
                }

                ColumnLayout {
                    spacing: 2
                    Text { text: "Applications"; color: "#F6F7FD"; font.family: "Adwaita Sans"; font.pixelSize: 24; font.weight: Font.Bold }
                    Text { text: "Launch installed apps or run a quick search"; color: "#9C96B8"; font.family: "Adwaita Sans"; font.pixelSize: 13 }
                }

                Item { Layout.fillWidth: true }
            }

            // FULL-WIDTH GLOWING LAVENDER SEARCH BAR
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 52
                radius: 15
                color: Qt.rgba(0.05, 0.045, 0.095, 0.85)
                border.width: 1
                border.color: searchInput.activeFocus ? "#C494FF" : Qt.rgba(0.74, 0.52, 1.0, 0.45)

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 18
                    anchors.rightMargin: 14
                    spacing: 14

                    Image { source: root.iconBase + "search.svg"; width: 20; height: 20; sourceSize.width: 20; sourceSize.height: 20; smooth: true }

                    QQC2.TextField {
                        id: searchInput
                        Layout.fillWidth: true
                        placeholderText: "Search applications, files, commands..."
                        placeholderTextColor: "#8C86AA"
                        color: "#F6F7FD"
                        font.family: "Adwaita Sans"
                        font.pixelSize: 16
                        background: null
                        onTextChanged: {
                            root.searchQuery = text;
                            root.applyFilter();
                        }
                        Keys.onReturnPressed: {
                            if (root.filteredApps.length > 0) root.launchApp(root.filteredApps[0].cmd);
                        }
                        Keys.onEscapePressed: root.expanded = false
                        Connections {
                            target: root
                            function onExpandedChanged() {
                                if (root.expanded) {
                                    searchInput.text = "";
                                    searchInput.forceActiveFocus();
                                }
                            }
                        }
                    }

                    Rectangle {
                        radius: 8
                        color: "#1B182C"
                        border.width: 1; border.color: Qt.rgba(0.80, 0.78, 0.96, 0.14)
                        implicitWidth: kbdTxt.implicitWidth + 18
                        implicitHeight: 30
                        Text { id: kbdTxt; anchors.centerIn: parent; text: "Meta"; color: "#B8B3D2"; font.family: "Adwaita Mono"; font.pixelSize: 12 }
                    }
                }
            }

            // MAIN TWO-COLUMN BODY (Categories Left | Pinned + All Applications Grid Right)
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 20

                // LEFT CATEGORY SIDEBAR (strict fixed width so switching categories NEVER shifts!)
                ColumnLayout {
                    Layout.minimumWidth: 196
                    Layout.preferredWidth: 196
                    Layout.maximumWidth: 196
                    Layout.fillWidth: false
                    Layout.fillHeight: true
                    spacing: 6

                    Repeater {
                        model: root.categories
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 42
                            radius: 11
                            color: root.selectedCategory === modelData.id ? "#352459" : (catMa.containsMouse ? Qt.rgba(0.84, 0.80, 0.98, 0.07) : "transparent")
                            border.width: root.selectedCategory === modelData.id ? 1 : 0
                            border.color: Qt.rgba(0.78, 0.62, 1.0, 0.45)

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 14
                                anchors.rightMargin: 12
                                spacing: 12

                                Image {
                                    source: root.iconBase + modelData.icon
                                    width: 19; height: 19; sourceSize.width: 19; sourceSize.height: 19; smooth: true
                                    opacity: root.selectedCategory === modelData.id ? 1.0 : 0.80
                                }
                                Text {
                                    text: modelData.id
                                    color: root.selectedCategory === modelData.id ? "#FFFFFF" : "#C6C1E0"
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 15
                                    font.weight: root.selectedCategory === modelData.id ? Font.DemiBold : Font.Normal
                                    Layout.fillWidth: true
                                }
                            }

                            MouseArea {
                                id: catMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.selectedCategory = modelData.id;
                                    root.applyFilter();
                                }
                            }
                        }
                    }

                    Item { Layout.fillHeight: true }
                }

                // Vertical Hairline Divider
                Rectangle {
                    Layout.preferredWidth: 1
                    Layout.fillHeight: true
                    color: Qt.rgba(0.80, 0.76, 0.98, 0.14)
                }

                // RIGHT APP GRIDS AREA
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 14

                    // SECTION 1: PINNED
                    ColumnLayout {
                        visible: root.searchQuery.trim() === "" && root.selectedCategory === "All Apps"
                        Layout.fillWidth: true
                        spacing: 10

                        RowLayout {
                            spacing: 8
                            Image { source: root.iconBase + "pin.svg"; width: 16; height: 16; sourceSize.width: 16; sourceSize.height: 16; smooth: true }
                            Text { text: "Pinned"; color: "#ECEEFB"; font.family: "Adwaita Sans"; font.pixelSize: 15; font.weight: Font.DemiBold }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            Layout.leftMargin: 4
                            spacing: 8

                            Repeater {
                                model: root.pinnedApps
                                Rectangle {
                                    readonly property int tileSize: Math.max(72, appGrid.cellWidth - 8)
                                    Layout.preferredWidth: tileSize
                                    Layout.preferredHeight: tileSize
                                    radius: 16
                                    color: pinMa.containsMouse ? Qt.rgba(0.78, 0.62, 1.0, 0.14) : "transparent"
                                    border.width: 0
                                    Behavior on color { ColorAnimation { duration: 120 } }

                                    Kirigami.Icon {
                                        anchors.centerIn: parent
                                        source: modelData.icon
                                        width: Math.round(parent.tileSize * 0.72)
                                        height: Math.round(parent.tileSize * 0.72)
                                        scale: pinMa.containsMouse ? 1.08 : 1.0
                                        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                                    }

                                    QQC2.ToolTip.visible: pinMa.containsMouse
                                    QQC2.ToolTip.text: modelData.name
                                    QQC2.ToolTip.delay: 250

                                    MouseArea {
                                        id: pinMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: function(m) {
                                            if (m.button === Qt.RightButton) root.openAppMenu(modelData, parent);
                                            else root.launchApp(modelData.cmd);
                                        }
                                    }
                                }
                            }

                            Item { Layout.fillWidth: true }
                        }
                    }

                    // SECTION 2: ALL APPLICATIONS
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        Image { source: root.iconBase + "cat-all.svg"; width: 16; height: 16; sourceSize.width: 16; sourceSize.height: 16; smooth: true }
                        Text {
                            text: root.searchQuery.trim() !== "" ? "Search Results" : (root.selectedCategory === "All Apps" ? "All Applications" : root.selectedCategory)
                            color: "#ECEEFB"
                            font.family: "Adwaita Sans"
                            font.pixelSize: 15
                            font.weight: Font.DemiBold
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: root.filteredApps.length + " apps"
                            color: "#9892B4"
                            font.family: "Adwaita Sans"
                            font.pixelSize: 13
                        }
                    }

                    GridView {
                        id: appGrid
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        cellWidth: Math.floor(width / 7)
                        cellHeight: cellWidth
                        model: root.filteredApps

                        delegate: Item {
                            width: appGrid.cellWidth
                            height: appGrid.cellHeight

                            Rectangle {
                                anchors.fill: parent
                                anchors.margins: 4
                                radius: 16
                                color: tileMa.containsMouse ? Qt.rgba(0.78, 0.62, 1.0, 0.14) : "transparent"
                                border.width: 0
                                Behavior on color { ColorAnimation { duration: 120 } }

                                Kirigami.Icon {
                                    anchors.centerIn: parent
                                    source: modelData.icon
                                    width: Math.round(parent.width * 0.72)
                                    height: Math.round(parent.height * 0.72)
                                    scale: tileMa.containsMouse ? 1.08 : 1.0
                                    Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                                }

                                QQC2.ToolTip.visible: tileMa.containsMouse
                                QQC2.ToolTip.text: modelData.name
                                QQC2.ToolTip.delay: 250

                                MouseArea {
                                    id: tileMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: function(m) {
                                        if (m.button === Qt.RightButton) root.openAppMenu(modelData, parent);
                                        else root.launchApp(modelData.cmd);
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // FOOTER DIVIDER
            Rectangle { Layout.fillWidth: true; height: 1; color: Qt.rgba(0.80, 0.76, 0.98, 0.14) }

            // FOOTER
            RowLayout {
                Layout.fillWidth: true
                spacing: 14

                Rectangle {
                    width: 46; height: 46; radius: 23
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: "#5E3BA0" }
                        GradientStop { position: 1.0; color: "#3A2368" }
                    }
                    border.width: 1; border.color: "#B982FF"
                    Text { anchors.centerIn: parent; text: "U"; color: "#F6F5FF"; font.family: "Adwaita Sans"; font.pixelSize: 16; font.weight: Font.Bold }
                }

                ColumnLayout {
                    spacing: 2
                    Text { text: "User"; color: "#F4F5FC"; font.family: "Adwaita Sans"; font.pixelSize: 15; font.weight: Font.DemiBold }
                    Text { text: "Arch Linux"; color: "#9C96B8"; font.family: "Adwaita Sans"; font.pixelSize: 13 }
                }

                Item { Layout.fillWidth: true }

                Rectangle { width: 1; height: 30; color: Qt.rgba(0.80, 0.76, 0.98, 0.18) }

                RowLayout {
                    spacing: 12
                    Repeater {
                        model: [
                            {"icon": "pwr-lock.svg", "cmd": "loginctl lock-session"},
                            {"icon": "pwr-sleep.svg", "cmd": "systemctl suspend"},
                            {"icon": "pwr-reboot.svg", "cmd": "systemctl reboot"},
                            {"icon": "pwr-off.svg", "cmd": "qdbus6 org.kde.LogoutPrompt /LogoutPrompt promptAll"}
                        ]
                        Rectangle {
                            width: 44; height: 44; radius: 22
                            color: pbMa.containsMouse ? Qt.rgba(0.78, 0.62, 1.0, 0.20) : "transparent"
                            border.width: 0
                            Behavior on color { ColorAnimation { duration: 120 } }

                            Image { anchors.centerIn: parent; source: root.iconBase + modelData.icon; width: 20; height: 20; sourceSize.width: 20; sourceSize.height: 20; smooth: true; opacity: pbMa.containsMouse ? 1.0 : 0.82 }
                            MouseArea { id: pbMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.launchApp(modelData.cmd) }
                        }
                    }
                }
            }
        }
    }
}
