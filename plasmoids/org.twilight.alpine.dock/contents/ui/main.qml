import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.taskmanager as TaskManager
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.extras as PlasmaExtras
import org.kde.plasma.plasma5support as Plasma5Support

PlasmoidItem {
    id: root
    preferredRepresentation: fullRepresentation
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground

    property var panelColorizer: null
    property var panelElement: {
        var c = root.parent;
        while (c) {
            if (c.hasOwnProperty("floating")) return c;
            c = c.parent;
        }
        return null;
    }

    property int lastMaskX: -9999
    property int lastMaskY: -9999
    property int lastMaskW: -1
    property int lastMaskH: -1
    property Item dockPillRef: null

    function clearPanelBackground() {
        var c = Plasmoid.containment;
        if (c && c.backgroundHints !== undefined && c.backgroundHints !== PlasmaCore.Types.NoBackground) {
            c.backgroundHints = PlasmaCore.Types.NoBackground;
        }
    }

    function syncDockBlurMask(pillItem, force) {
        if (!root.panelColorizer || !root.panelElement || !pillItem || pillItem.width <= 0 || pillItem.height <= 0) return;
        var pt = pillItem.mapToItem(root.panelElement, 0, 0);
        var rx = Math.round(pt.x);
        var ry = Math.round(pt.y);
        var rw = Math.round(pillItem.width);
        var rh = Math.round(pillItem.height);
        if (!force
            && Math.abs(rx - root.lastMaskX) < 3
            && Math.abs(ry - root.lastMaskY) < 2
            && Math.abs(rw - root.lastMaskW) < 3
            && Math.abs(rh - root.lastMaskH) < 2) {
            return;
        }
        root.lastMaskX = rx;
        root.lastMaskY = ry;
        root.lastMaskW = rw;
        root.lastMaskH = rh;
        try {
            root.panelColorizer.updatePanelMask(
                0,
                pillItem,
                pillItem.radius,
                pillItem.radius,
                pillItem.radius,
                pillItem.radius,
                Qt.point(rx, ry),
                5,
                true
            );
        } catch (err) {}
    }

    function scheduleMaskSync() {
        if (!maskTimer.running) maskTimer.start();
    }

    Timer {
        id: maskTimer
        interval: 34
        repeat: false
        onTriggered: {
            if (root.dockPillRef) root.syncDockBlurMask(root.dockPillRef, false);
        }
    }

    function reloadPins() {
        pinsLoader.connectSource("cat \"$HOME/.local/share/twilight-dock-pins.json\" 2>/dev/null || echo \"__MISSING__\"");
    }

    readonly property string pinsRev: String(Plasmoid.configuration.pinsRev || "")
    onPinsRevChanged: {
        if (root.pinsRev !== "") root.reloadPins();
    }

    function listsEqual(a, b) {
        if (!a || !b || a.length !== b.length) return false;
        for (var i = 0; i < a.length; i++) {
            if (String(a[i]) !== String(b[i])) return false;
        }
        return true;
    }

    function launcherKey(urlStr) {
        var s = String(urlStr || "").trim();
        if (s === "preferred://filemanager") return "applications:org.kde.dolphin.desktop";
        return s;
    }

    function dedupeLaunchers(list) {
        if (!Array.isArray(list)) return [];
        var seen = {};
        var out = [];
        for (var i = 0; i < list.length; i++) {
            var raw = String(list[i] || "").trim();
            if (!raw) continue;
            var key = root.launcherKey(raw);
            if (seen[key]) continue;
            seen[key] = true;
            out.push(raw);
        }
        return out;
    }

    Component.onCompleted: {
        clearPanelBackground();
        try {
            root.panelColorizer = Qt.createQmlObject("import org.kde.plasma.panelcolorizer 1.0; PanelColorizer {}", root);
        } catch (err) {
            root.panelColorizer = null;
        }
        root.reloadPins();
    }

    Binding {
        target: root.panelElement
        property: "panelMask"
        value: root.panelColorizer ? root.panelColorizer.mask : null
        when: root.panelElement !== null && root.panelColorizer !== null && root.panelColorizer.hasRegions
    }

    Timer {
        interval: 450
        running: true
        repeat: false
        onTriggered: {
            root.clearPanelBackground();
            if (root.dockPillRef) root.syncDockBlurMask(root.dockPillRef, true);
        }
    }

    // Dock sizing metrics
    readonly property int baseIconSize: 52
    readonly property int renderIconSize: 78
    readonly property int baseSlotWidth: 62
    readonly property int dividerWidth: 18
    readonly property int pillHeight: 78
    readonly property int pillBottomMargin: 10
    readonly property real maxScale: 1.44
    readonly property real effectRadius: 150.0

    // Hover & animation state (single unified pointer owner — zero feedback loops)
    property bool pointerInside: false
    property real targetHoverX: 0.0
    property real smoothHoverX: 0.0
    property real smoothStrength: 0.0
    property bool animActive: false

    property int hoveredIndex: -1
    property string hoveredLabel: ""
    property int lastBounceIdx: -1
    property int lastBounceTick: 0

    function triggerBounce(idx) {
        root.lastBounceIdx = idx;
        root.lastBounceTick += 1;
    }

    property bool menuOpen: appMenu.status === PlasmaExtras.Menu.Open || appMenu.status === PlasmaExtras.Menu.Opening
        || trashMenu.status === PlasmaExtras.Menu.Open || trashMenu.status === PlasmaExtras.Menu.Opening

    // Drag-to-reorder state
    property bool isDragging: false
    property bool didDrag: false
    property bool suppressDragAnim: false
    property int pressIndex: -1
    property int dragSourceIndex: -1
    property int dragTargetIndex: -1
    property real dragStartX: 0.0
    property real dragOffsetX: 0.0
    property real pointerDownX: 0.0
    property real pointerDownY: 0.0

    property int ctxIndex: -1
    property bool ctxIsRunning: false
    property bool ctxIsActive: false
    property bool ctxIsMinimized: false
    property string ctxLauncherUrl: ""
    property bool ctxIsPinned: false
    property string ctxAppName: ""

    readonly property var defaultLaunchers: [
        "preferred://browser",
        "applications:kitty.desktop",
        "applications:com.microsoft.VSCode.desktop",
        "preferred://filemanager",
        "applications:systemsettings.desktop",
        "applications:md.obsidian.Obsidian.desktop",
        "applications:org.kde.discover.desktop"
    ]

    property var persistedLaunchers: null

    TaskManager.TasksModel {
        id: tasksModel
        groupMode: TaskManager.TasksModel.GroupApplications
        filterByVirtualDesktop: false
        filterByActivity: false
        filterByScreen: false
        launchInPlace: true
        launcherList: root.defaultLaunchers
        sortMode: TaskManager.TasksModel.SortManual
        onCountChanged: {
            Qt.callLater(function() {
                if (root.dockPillRef) root.syncDockBlurMask(root.dockPillRef, true);
            });
        }
    }

    Plasma5Support.DataSource {
        id: pinsLoader
        engine: "executable"
        onNewData: function(src, data) {
            if (data && data.stdout) {
                var raw = data.stdout.trim();
                if (raw === "__MISSING__") {
                    // Seed pins file so the App Launcher can add/remove accurately
                    root.saveLaunchers(root.defaultLaunchers, true);
                } else if (raw.length > 1) {
                    try {
                        var parsed = JSON.parse(raw);
                        if (Array.isArray(parsed) && parsed.length > 0) {
                            var clean = root.dedupeLaunchers(parsed);
                            if (clean.length > 0) {
                                var hadDupes = clean.length !== parsed.length;
                                root.persistedLaunchers = clean;
                                if (!root.listsEqual(tasksModel.launcherList, clean)) {
                                    tasksModel.launcherList = clean;
                                }
                                if (hadDupes) {
                                    root.saveLaunchers(clean, false);
                                }
                            }
                        }
                    } catch (e) {}
                }
            }
            disconnectSource(src);
        }
    }

    Plasma5Support.DataSource {
        id: cmdExec
        engine: "executable"
        onNewData: function(src, data) { disconnectSource(src); }
    }

    function saveLaunchers(list, applyToModel) {
        var clean = root.dedupeLaunchers(list);
        root.persistedLaunchers = clean;
        if (applyToModel && !root.listsEqual(tasksModel.launcherList, clean)) {
            tasksModel.launcherList = clean;
        }
        var payload = JSON.stringify(clean).replace(/'/g, "'\\''");
        cmdExec.connectSource("mkdir -p \"$HOME/.local/share\" && printf '%s' '" + payload + "' > \"$HOME/.local/share/twilight-dock-pins.json\"");
    }

    function extractPinnedOrder() {
        var cur = root.persistedLaunchers !== null ? root.persistedLaunchers : tasksModel.launcherList;
        var keyToRaw = {};
        var matched = {};
        for (var i = 0; i < cur.length; i++) {
            var raw = String(cur[i]);
            var k = root.launcherKey(raw);
            if (!keyToRaw[k]) keyToRaw[k] = raw;
            matched[k] = false;
        }
        var ordered = [];
        for (var r = 0; r < tasksModel.count; r++) {
            var midx = tasksModel.makeModelIndex(r);
            var url = String(tasksModel.data(midx, TaskManager.AbstractTasksModel.LauncherUrlWithoutIcon) || "");
            var uk = root.launcherKey(url);
            if (uk && Object.prototype.hasOwnProperty.call(matched, uk) && !matched[uk]) {
                matched[uk] = true;
                ordered.push(keyToRaw[uk] || url);
            }
        }
        for (var j = 0; j < cur.length; j++) {
            var rawJ = String(cur[j]);
            var kj = root.launcherKey(rawJ);
            if (!matched[kj]) {
                matched[kj] = true;
                ordered.push(rawJ);
            }
        }
        return root.dedupeLaunchers(ordered);
    }

    function moveDockItem(fromIdx, toIdx) {
        var n = tasksModel.count;
        if (fromIdx < 0 || toIdx < 0 || fromIdx >= n || toIdx >= n || fromIdx === toIdx) return;
        root.suppressDragAnim = true;
        tasksModel.move(fromIdx, toIdx);
        tasksModel.syncLaunchers();
        Qt.callLater(function() {
            var ordered = root.extractPinnedOrder();
            if (ordered.length > 0) root.saveLaunchers(ordered, false);
            root.suppressDragAnim = false;
            if (root.dockPillRef) root.syncDockBlurMask(root.dockPillRef, true);
        });
    }

    function dropIndexForCenteredX(hx) {
        var n = tasksModel.count;
        if (n <= 1) return 0;
        var tw = root.totalRestWidth();
        var rel = hx + tw * 0.5;
        var idx = Math.floor(rel / root.baseSlotWidth);
        return Math.max(0, Math.min(n - 1, idx));
    }

    // Contiguous midpoint Voronoi hit-test on visual magnified centers (0 dead gaps, 0 overlaps!)
    function slotIndexForCenteredX(hx) {
        var ls = root.layoutState;
        var count = ls.scales.length;
        if (count <= 0) return -1;
        var n = tasksModel.count;
        var tw = ls.restWidth;
        var bestIdx = -1;
        var bestDist = 1e9;
        for (var i = 0; i < count; i++) {
            var vc = i * root.baseSlotWidth + (i >= n ? root.dividerWidth : 0) + root.baseSlotWidth * 0.5 - tw * 0.5 + ls.dxs[i];
            var d = Math.abs(hx - vc);
            if (d < bestDist) {
                bestDist = d;
                bestIdx = i;
            }
        }
        return bestIdx;
    }

    function appNameAt(idx) {
        var n = tasksModel.count;
        if (idx === n) return "Trash";
        if (idx < 0 || idx > n) return "";
        var midx = tasksModel.makeModelIndex(idx);
        var nm = tasksModel.data(midx, TaskManager.AbstractTasksModel.AppName);
        if (!nm) nm = tasksModel.data(midx, 0);
        return root.friendlyName(nm);
    }

    function taskModelSnapshot(idx) {
        var midx = tasksModel.makeModelIndex(idx);
        return {
            IsWindow: !!tasksModel.data(midx, TaskManager.AbstractTasksModel.IsWindow),
            ChildCount: Number(tasksModel.data(midx, TaskManager.AbstractTasksModel.ChildCount) || 0),
            IsActive: !!tasksModel.data(midx, TaskManager.AbstractTasksModel.IsActive),
            IsMinimized: !!tasksModel.data(midx, TaskManager.AbstractTasksModel.IsMinimized),
            LauncherUrlWithoutIcon: String(tasksModel.data(midx, TaskManager.AbstractTasksModel.LauncherUrlWithoutIcon) || ""),
            AppName: String(tasksModel.data(midx, TaskManager.AbstractTasksModel.AppName) || ""),
            display: String(tasksModel.data(midx, 0) || "")
        };
    }

    property Item dockRootRef: null
    property Item menuAnchorRef: null

    function slotDragShift(idx) {
        if (!root.isDragging || idx === root.dragSourceIndex) return 0.0;
        var src = root.dragSourceIndex;
        var dst = root.dragTargetIndex;
        if (src < dst && idx > src && idx <= dst) return -root.baseSlotWidth;
        if (src > dst && idx >= dst && idx < src) return root.baseSlotWidth;
        return 0.0;
    }

    function togglePinnedUrl(urlStr) {
        if (!urlStr) return;
        var targetKey = root.launcherKey(urlStr);
        var src = root.persistedLaunchers !== null ? root.persistedLaunchers : tasksModel.launcherList;
        var next = [];
        var removed = false;
        for (var i = 0; i < src.length; i++) {
            var cur = String(src[i]);
            if (root.launcherKey(cur) === targetKey) {
                removed = true;
            } else {
                next.push(cur);
            }
        }
        if (!removed) next.push(String(urlStr));
        root.saveLaunchers(next, true);
    }

    function isUrlPinned(urlStr) {
        if (!urlStr) return false;
        var targetKey = root.launcherKey(urlStr);
        var cur = tasksModel.launcherList;
        for (var i = 0; i < cur.length; i++) {
            if (root.launcherKey(cur[i]) === targetKey) return true;
        }
        return false;
    }

    function wakeAnim() {
        root.animActive = true;
    }

    function notePointer(localX) {
        if (root.menuOpen || root.isDragging) return;
        leaveTimer.stop();
        var wasOutside = !root.pointerInside || root.smoothStrength <= 0.03;
        if (wasOutside) {
            root.smoothHoverX = localX;
        }
        root.targetHoverX = localX;
        root.pointerInside = true;
        wakeAnim();
    }

    function beginLeave() {
        if (!root.menuOpen) {
            leaveTimer.restart();
        }
    }

    Timer {
        id: leaveTimer
        interval: 60
        repeat: false
        onTriggered: {
            if (!root.menuOpen) {
                root.pointerInside = false;
                root.hoveredIndex = -1;
                root.hoveredLabel = "";
                root.wakeAnim();
            }
        }
    }

    // Auto-sleeping compositor-synced animation loop (zero idle CPU, zero IPC storm)
    FrameAnimation {
        id: magLoop
        running: root.animActive || root.smoothStrength > 0.002
        onTriggered: {
            var targetS = (root.pointerInside && !root.menuOpen && !root.isDragging) ? 1.0 : 0.0;
            var dt = Math.min(0.05, Math.max(0.004, frameTime));
            var kStrength = 1.0 - Math.exp(-dt * 15.0);
            var kHover = 1.0 - Math.exp(-dt * 22.0);

            var nextS = root.smoothStrength + (targetS - root.smoothStrength) * kStrength;
            if (Math.abs(targetS - nextS) < 0.002) nextS = targetS;
            root.smoothStrength = nextS;

            if (targetS > 0.5) {
                var nextX = root.smoothHoverX + (root.targetHoverX - root.smoothHoverX) * kHover;
                if (Math.abs(root.targetHoverX - nextX) < 0.25) nextX = root.targetHoverX;
                root.smoothHoverX = nextX;
            }

            root.scheduleMaskSync();

            var settled = (root.smoothStrength === targetS) && (targetS < 0.5 || root.smoothHoverX === root.targetHoverX);
            if (settled) {
                root.animActive = false;
                if (root.dockPillRef) root.syncDockBlurMask(root.dockPillRef, true);
            }
        }
    }

    function totalRestWidth() {
        return tasksModel.count * root.baseSlotWidth + root.dividerWidth + root.baseSlotWidth;
    }

    // Compute all slot scales and horizontal displacements ONCE per frame (zero Row relayout!)
    readonly property var layoutState: {
        var n = tasksModel.count;
        var count = n + 1; // apps + trash
        var tw = n * root.baseSlotWidth + root.dividerWidth + root.baseSlotWidth;
        var s = root.smoothStrength;
        var hx = root.smoothHoverX;
        var scales = new Array(count);
        var extras = new Array(count);
        var totalExtra = 0.0;

        for (var i = 0; i < count; i++) {
            var sc = 1.0;
            if (s > 0.002) {
                var rx = i * root.baseSlotWidth + (i >= n ? root.dividerWidth : 0) + root.baseSlotWidth * 0.5 - tw * 0.5;
                var d = Math.abs(hx - rx);
                if (d < root.effectRadius) {
                    var bell = 0.5 * (1.0 + Math.cos(Math.PI * d / root.effectRadius));
                    sc = 1.0 + (root.maxScale - 1.0) * bell * s;
                }
            }
            scales[i] = sc;
            var ex = root.baseSlotWidth * (sc - 1.0);
            extras[i] = ex;
            totalExtra += ex;
        }

        var dxs = new Array(count);
        var acc = 0.0;
        for (var j = 0; j < count; j++) {
            dxs[j] = (acc + extras[j] * 0.5) - totalExtra * 0.5;
            acc += extras[j];
        }
        return { scales: scales, dxs: dxs, totalExtra: totalExtra, restWidth: tw };
    }

    function slotScale(idx) {
        var arr = root.layoutState.scales;
        return (idx >= 0 && idx < arr.length) ? arr[idx] : 1.0;
    }

    function slotDx(idx) {
        var arr = root.layoutState.dxs;
        return (idx >= 0 && idx < arr.length) ? arr[idx] : 0.0;
    }

    function friendlyName(raw) {
        var s = String(raw || "").trim();
        if (!s) return "App";
        if (s.length > 26) return s.slice(0, 25) + "...";
        return s;
    }

    function slotCenterX(dockW, idx) {
        var ls = root.layoutState;
        if (idx < 0 || idx >= ls.scales.length) return dockW * 0.5;
        var n = tasksModel.count;
        var baseCenter = idx * root.baseSlotWidth + (idx >= n ? root.dividerWidth : 0) + root.baseSlotWidth * 0.5;
        return (dockW - ls.restWidth) * 0.5 + baseCenter + ls.dxs[idx];
    }

    function openAppMenu(idx, anchorItem, modelData) {
        root.ctxIndex = idx;
        root.ctxIsRunning = !!(modelData.IsWindow || (modelData.ChildCount && modelData.ChildCount > 0));
        root.ctxIsActive = !!modelData.IsActive;
        root.ctxIsMinimized = !!modelData.IsMinimized;
        root.ctxLauncherUrl = String(modelData.LauncherUrlWithoutIcon || "");
        root.ctxIsPinned = root.isUrlPinned(root.ctxLauncherUrl);
        root.ctxAppName = root.friendlyName(modelData.AppName || modelData.display);
        root.hoveredIndex = -1;
        root.hoveredLabel = "";
        leaveTimer.stop();
        root.pointerInside = false;
        root.wakeAnim();
        appMenu.visualParent = anchorItem;
        appMenu.openRelative();
    }

    function openTrashMenu(anchorItem) {
        root.hoveredIndex = -1;
        root.hoveredLabel = "";
        leaveTimer.stop();
        root.pointerInside = false;
        root.wakeAnim();
        trashMenu.visualParent = anchorItem;
        trashMenu.openRelative();
    }

    // Native Wayland popup menu (never clipped by the 132px dock panel!)
    PlasmaExtras.Menu {
        id: appMenu
        placement: PlasmaExtras.Menu.TopPosedLeftAlignedPopup
        onStatusChanged: {
            if (status === PlasmaExtras.Menu.Closed) {
                root.pointerInside = false;
                root.wakeAnim();
            }
        }

        PlasmaExtras.MenuItem {
            text: root.ctxIsRunning ? (root.ctxIsActive ? "Minimize" : "Focus " + root.ctxAppName) : "Open " + root.ctxAppName
            icon: root.ctxIsRunning ? "window-restore" : "system-run"
            onClicked: {
                if (root.ctxIndex < 0) return;
                var midx = tasksModel.makeModelIndex(root.ctxIndex);
                if (root.ctxIsRunning && root.ctxIsActive) tasksModel.requestToggleMinimized(midx);
                else tasksModel.requestActivate(midx);
            }
        }

        PlasmaExtras.MenuItem {
            text: "New Window"
            icon: "window-new"
            visible: root.ctxIsRunning
            onClicked: {
                if (root.ctxIndex < 0) return;
                tasksModel.requestNewInstance(tasksModel.makeModelIndex(root.ctxIndex));
            }
        }

        PlasmaExtras.MenuItem {
            separator: true
            visible: root.ctxLauncherUrl !== ""
        }

        PlasmaExtras.MenuItem {
            text: root.ctxIsPinned ? "Remove from Dock" : "Keep in Dock"
            icon: root.ctxIsPinned ? "window-unpin" : "window-pin"
            visible: root.ctxLauncherUrl !== ""
            onClicked: {
                if (!root.ctxLauncherUrl) return;
                root.togglePinnedUrl(root.ctxLauncherUrl);
            }
        }

        PlasmaExtras.MenuItem {
            text: "Move Left"
            icon: "go-previous"
            enabled: root.ctxIndex > 0
            onClicked: root.moveDockItem(root.ctxIndex, root.ctxIndex - 1)
        }

        PlasmaExtras.MenuItem {
            text: "Move Right"
            icon: "go-next"
            enabled: root.ctxIndex >= 0 && root.ctxIndex < tasksModel.count - 1
            onClicked: root.moveDockItem(root.ctxIndex, root.ctxIndex + 1)
        }

        PlasmaExtras.MenuItem {
            separator: true
            visible: root.ctxIsRunning
        }

        PlasmaExtras.MenuItem {
            text: "Close Window"
            icon: "window-close"
            visible: root.ctxIsRunning
            onClicked: {
                if (root.ctxIndex < 0) return;
                tasksModel.requestClose(tasksModel.makeModelIndex(root.ctxIndex));
            }
        }
    }

    PlasmaExtras.Menu {
        id: trashMenu
        placement: PlasmaExtras.Menu.TopPosedLeftAlignedPopup
        onStatusChanged: {
            if (status === PlasmaExtras.Menu.Closed) {
                root.pointerInside = false;
                root.wakeAnim();
            }
        }

        PlasmaExtras.MenuItem {
            text: "Open Trash"
            icon: "user-trash"
            onClicked: cmdExec.connectSource("nohup dolphin trash:/ >/dev/null 2>&1 &")
        }

        PlasmaExtras.MenuItem { separator: true }

        PlasmaExtras.MenuItem {
            text: "Empty Trash"
            icon: "trash-empty"
            onClicked: cmdExec.connectSource("ktrash6 --empty")
        }
    }

    fullRepresentation: Item {
        id: dockRoot
        readonly property int neededMin: root.totalRestWidth() + 108
        readonly property int neededPref: root.totalRestWidth() + 140
        Layout.minimumWidth: Math.min(1880, neededMin)
        Layout.preferredWidth: Math.min(1880, neededPref)
        Layout.maximumWidth: 1880
        Layout.fillHeight: true
        Component.onCompleted: root.dockRootRef = dockRoot
        onWidthChanged: root.scheduleMaskSync()

        // Borderless frosted twilight glass pill (smooth width, always-synced KWin blur mask)
        Rectangle {
            id: dockPill
            height: root.pillHeight
            width: Math.min(dockRoot.width - 8, root.layoutState.restWidth + root.layoutState.totalExtra + 32)
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: root.pillBottomMargin
            radius: 24
            color: Qt.rgba(0.09, 0.08, 0.16, 0.40)
            border.width: 0

            Component.onCompleted: {
                root.dockPillRef = dockPill;
                Qt.callLater(function() { root.syncDockBlurMask(dockPill, true); });
            }
            onXChanged: root.scheduleMaskSync()
            onWidthChanged: root.scheduleMaskSync()
        }

        // Dynamic anchor item placed precisely at the hovered icon's visual center for native menus
        Item {
            id: menuAnchor
            width: 2
            height: 2
            x: dockRoot.width * 0.5
            y: dockRoot.height - root.pillBottomMargin - root.pillHeight - 6
            Component.onCompleted: root.menuAnchorRef = menuAnchor
        }

        // Floating tooltip pill above hovered icon
        Rectangle {
            id: tipPill
            visible: root.pointerInside && !root.menuOpen && !root.isDragging && root.hoveredLabel !== "" && root.hoveredIndex >= 0
            opacity: visible ? 1.0 : 0.0
            height: 26
            width: tipTxt.implicitWidth + 20
            radius: 9
            color: Qt.rgba(0.08, 0.07, 0.14, 0.90)
            border.width: 0
            x: Math.max(4, Math.min(dockRoot.width - width - 4, root.slotCenterX(dockRoot.width, root.hoveredIndex) - width * 0.5))
            y: Math.max(2, dockRoot.height - root.pillBottomMargin - 18 - root.baseIconSize * root.slotScale(root.hoveredIndex) - height - 10)
            z: 20

            Behavior on opacity { NumberAnimation { duration: 110 } }

            Text {
                id: tipTxt
                anchors.centerIn: parent
                text: root.hoveredLabel
                color: "#F4F2FC"
                font.family: "Adwaita Sans"
                font.pixelSize: 12
                font.weight: Font.Medium
            }
        }

        // Static-layout Row: icons move & scale purely on GPU via Translate + Scale (ZERO Row relayout!)
        Row {
            id: iconRow
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: root.pillBottomMargin
            height: dockRoot.height - root.pillBottomMargin
            spacing: 0

            Repeater {
                id: taskRep
                model: tasksModel

                delegate: Item {
                    id: taskSlot
                    required property int index
                    required property var model
                    property real bounceY: 0

                    readonly property real magScale: root.slotScale(taskSlot.index)
                    readonly property real dx: root.slotDx(taskSlot.index)
                    readonly property bool isRunning: !!(taskSlot.model.IsWindow || (taskSlot.model.ChildCount && taskSlot.model.ChildCount > 0))
                    readonly property bool isActive: !!taskSlot.model.IsActive

                    width: root.baseSlotWidth
                    height: iconRow.height
                    z: (root.isDragging && root.dragSourceIndex === taskSlot.index) ? 50 : 0

                    Connections {
                        target: root
                        function onLastBounceTickChanged() {
                            if (root.lastBounceIdx === taskSlot.index && root.lastBounceTick > 0) {
                                bounceAnim.restart();
                            }
                        }
                    }

                    SequentialAnimation {
                        id: bounceAnim
                        NumberAnimation { target: taskSlot; property: "bounceY"; to: -10; duration: 100; easing.type: Easing.OutQuad }
                        NumberAnimation { target: taskSlot; property: "bounceY"; to: 0; duration: 150; easing.type: Easing.OutBounce }
                    }

                    Item {
                        id: iconVisual
                        readonly property bool dragged: root.isDragging && root.dragSourceIndex === taskSlot.index
                        property real smoothShift: root.slotDragShift(taskSlot.index)
                        width: root.baseSlotWidth
                        height: iconRow.height
                        opacity: dragged ? 0.94 : 1.0
                        transform: Translate { x: taskSlot.dx + (iconVisual.dragged ? root.dragOffsetX : iconVisual.smoothShift) }
                        Behavior on smoothShift {
                            enabled: !root.suppressDragAnim
                            NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
                        }

                        Item {
                            id: iconWrap
                            width: root.renderIconSize
                            height: root.renderIconSize
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 15
                            transformOrigin: Item.Bottom
                            scale: (root.baseIconSize / root.renderIconSize) * (iconVisual.dragged ? 1.12 : taskSlot.magScale)
                            transform: Translate { y: taskSlot.bounceY - (iconVisual.dragged ? 10 : (taskSlot.magScale - 1.0) * 6) }

                            Kirigami.Icon {
                                anchors.fill: parent
                                source: taskSlot.model.decoration
                                smooth: true
                                animated: false
                            }
                        }

                        // Running / Active lavender pill indicator
                        Rectangle {
                            visible: taskSlot.isRunning && !iconVisual.dragged
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 6
                            height: 4
                            width: taskSlot.isActive ? 16 : 5
                            radius: 2
                            color: taskSlot.isActive ? "#C494FF" : Qt.rgba(0.80, 0.72, 0.96, 0.70)
                            Behavior on width { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                        }
                    }
                }
            }

            // Hairline divider before Trash (shifts smoothly with neighbor expansion)
            Item {
                id: dividerItem
                width: root.dividerWidth
                height: iconRow.height
                readonly property real divShift: {
                    var n = tasksModel.count;
                    var ls = root.layoutState;
                    if (n <= 0 || ls.dxs.length <= n || ls.scales.length <= n) return 0;
                    var lastEdge = ls.dxs[n - 1] + root.baseSlotWidth * (ls.scales[n - 1] - 1.0) * 0.5;
                    var trashEdge = ls.dxs[n] - root.baseSlotWidth * (ls.scales[n] - 1.0) * 0.5;
                    return 0.5 * (lastEdge + trashEdge);
                }
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 20
                    width: 1
                    height: 36
                    color: Qt.rgba(0.82, 0.76, 0.98, 0.22)
                    transform: Translate { x: dividerItem.divShift }
                }
            }

            // Recycle Bin slot
            Item {
                id: trashSlot
                readonly property int trashIdx: tasksModel.count
                readonly property real magScale: root.slotScale(trashIdx)
                readonly property real dx: root.slotDx(trashIdx)
                property real bounceY: 0

                width: root.baseSlotWidth
                height: iconRow.height

                Connections {
                    target: root
                    function onLastBounceTickChanged() {
                        if (root.lastBounceIdx === trashSlot.trashIdx && root.lastBounceTick > 0) {
                            trashBounce.restart();
                        }
                    }
                }

                SequentialAnimation {
                    id: trashBounce
                    NumberAnimation { target: trashSlot; property: "bounceY"; to: -10; duration: 100; easing.type: Easing.OutQuad }
                    NumberAnimation { target: trashSlot; property: "bounceY"; to: 0; duration: 150; easing.type: Easing.OutBounce }
                }

                Item {
                    width: root.baseSlotWidth
                    height: iconRow.height
                    transform: Translate { x: trashSlot.dx }

                    Item {
                        id: trashWrap
                        width: root.renderIconSize
                        height: root.renderIconSize
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 15
                        transformOrigin: Item.Bottom
                        scale: (root.baseIconSize / root.renderIconSize) * trashSlot.magScale
                        transform: Translate { y: trashSlot.bounceY - (trashSlot.magScale - 1.0) * 6 }

                        Kirigami.Icon {
                            anchors.fill: parent
                            source: "user-trash"
                            smooth: true
                            animated: false
                        }
                    }
                }
            }
        }

        // Single unified non-transforming pointer layer over the pill + zoomed icon height:
        // - Zero dead gaps between magnified icons
        // - Zero overlapping sibling MouseAreas
        // - Zero Translate-induced hover/drag feedback jitter!
        MouseArea {
            id: dockPointer
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: root.pillBottomMargin
            width: Math.max(dockPill.width, root.totalRestWidth() + 32)
            height: root.pillHeight + 28
            hoverEnabled: true
            preventStealing: root.isDragging
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
            cursorShape: root.isDragging ? Qt.ClosedHandCursor : (root.hoveredIndex >= 0 ? Qt.PointingHandCursor : Qt.ArrowCursor)
            z: 30

            function centeredX(mx) {
                return mx - dockPointer.width * 0.5;
            }

            function updateHover(mx) {
                if (root.menuOpen || root.isDragging) return;
                var hx = centeredX(mx);
                root.notePointer(hx);
                var idx = root.slotIndexForCenteredX(hx);
                if (idx !== root.hoveredIndex) {
                    root.hoveredIndex = idx;
                    root.hoveredLabel = root.appNameAt(idx);
                }
            }

            onEntered: function() {
                updateHover(mouseX);
            }
            onExited: {
                if (!root.isDragging) root.beginLeave();
            }
            onPressed: function(m) {
                var hx = centeredX(m.x);
                var idx = root.slotIndexForCenteredX(hx);
                root.pressIndex = idx;
                root.pointerDownX = hx;
                root.pointerDownY = m.y;
                if (m.button === Qt.LeftButton) {
                    root.didDrag = false;
                    root.dragStartX = hx;
                }
            }
            onPositionChanged: function(m) {
                var hx = centeredX(m.x);
                if (m.buttons & Qt.LeftButton) {
                    if (root.pressIndex >= 0 && root.pressIndex < tasksModel.count) {
                        var delta = hx - root.dragStartX;
                        if (!root.isDragging && Math.abs(delta) >= 10) {
                            root.isDragging = true;
                            root.didDrag = true;
                            root.dragSourceIndex = root.pressIndex;
                            root.dragTargetIndex = root.pressIndex;
                            root.dragOffsetX = delta;
                            root.hoveredIndex = -1;
                            root.hoveredLabel = "";
                            root.pointerInside = false;
                            root.wakeAnim();
                            return;
                        }
                        if (root.isDragging) {
                            root.dragOffsetX = delta;
                            root.dragTargetIndex = root.dropIndexForCenteredX(hx);
                            return;
                        }
                    }
                    return;
                }
                updateHover(m.x);
            }
            onReleased: function(m) {
                if (root.isDragging) {
                    var fromIdx = root.dragSourceIndex;
                    var toIdx = root.dragTargetIndex;
                    root.suppressDragAnim = true;
                    root.isDragging = false;
                    root.dragSourceIndex = -1;
                    root.dragTargetIndex = -1;
                    root.dragOffsetX = 0.0;
                    if (fromIdx !== toIdx) {
                        root.moveDockItem(fromIdx, toIdx);
                    } else {
                        Qt.callLater(function() { root.suppressDragAnim = false; });
                    }
                }
            }
            onCanceled: {
                if (root.isDragging) {
                    root.suppressDragAnim = true;
                    root.isDragging = false;
                    root.dragSourceIndex = -1;
                    root.dragTargetIndex = -1;
                    root.dragOffsetX = 0.0;
                    Qt.callLater(function() { root.suppressDragAnim = false; });
                }
            }
            onClicked: function(m) {
                var idx = root.pressIndex;
                root.pressIndex = -1;
                if (root.didDrag) {
                    root.didDrag = false;
                    return;
                }
                if (idx < 0) idx = root.slotIndexForCenteredX(centeredX(m.x));
                var n = tasksModel.count;
                if (idx < 0 || idx > n) return;

                if (m.button === Qt.RightButton) {
                    if (root.menuAnchorRef) {
                        root.menuAnchorRef.x = root.slotCenterX(dockRoot.width, idx);
                    }
                    if (idx === n) {
                        root.openTrashMenu(root.menuAnchorRef || dockRoot);
                    } else {
                        root.openAppMenu(idx, root.menuAnchorRef || dockRoot, root.taskModelSnapshot(idx));
                    }
                    return;
                }

                root.triggerBounce(idx);
                if (idx === n) {
                    cmdExec.connectSource("nohup dolphin trash:/ >/dev/null 2>&1 &");
                    return;
                }
                var midx = tasksModel.makeModelIndex(idx);
                if (m.button === Qt.MiddleButton) {
                    tasksModel.requestNewInstance(midx);
                } else {
                    var snap = root.taskModelSnapshot(idx);
                    if (snap.IsActive) tasksModel.requestToggleMinimized(midx);
                    else tasksModel.requestActivate(midx);
                }
            }
            onDoubleClicked: function(m) {
                // Keep double-clicks harmlessly suppressed (clicks already fired)
                m.accepted = true;
            }
        }
    }
}
