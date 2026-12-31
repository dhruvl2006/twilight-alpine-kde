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

    // Hover & animation state
    property bool pointerInside: false
    property real targetHoverX: 0.0
    property real smoothHoverX: 0.0
    property real smoothStrength: 0.0
    property bool animActive: false

    property int hoveredIndex: -1
    property string hoveredLabel: ""

    property bool menuOpen: appMenu.status === PlasmaExtras.Menu.Open || appMenu.status === PlasmaExtras.Menu.Opening
        || trashMenu.status === PlasmaExtras.Menu.Open || trashMenu.status === PlasmaExtras.Menu.Opening

    // Drag-to-reorder state
    property bool isDragging: false
    property bool didDrag: false
    property int dragSourceIndex: -1
    property int dragTargetIndex: -1
    property real dragStartX: 0.0
    property real dragOffsetX: 0.0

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
                    root.saveLaunchers(root.defaultLaunchers);
                } else if (raw.length > 1) {
                    try {
                        var parsed = JSON.parse(raw);
                        if (Array.isArray(parsed) && parsed.length > 0) {
                            root.persistedLaunchers = parsed;
                            tasksModel.launcherList = parsed;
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

    function saveLaunchers(list) {
        root.persistedLaunchers = list;
        tasksModel.launcherList = list;
        var payload = JSON.stringify(list).replace(/'/g, "'\\''");
        cmdExec.connectSource("mkdir -p \"$HOME/.local/share\" && printf '%s' '" + payload + "' > \"$HOME/.local/share/twilight-dock-pins.json\"");
    }

    function extractPinnedOrder() {
        var cur = root.persistedLaunchers !== null ? root.persistedLaunchers : tasksModel.launcherList;
        var pinnedSet = {};
        for (var i = 0; i < cur.length; i++) {
            pinnedSet[String(cur[i])] = false;
        }
        var ordered = [];
        for (var r = 0; r < tasksModel.count; r++) {
            var midx = tasksModel.makeModelIndex(r);
            var url = String(tasksModel.data(midx, TaskManager.AbstractTasksModel.LauncherUrlWithoutIcon) || "");
            if (url && pinnedSet.hasOwnProperty(url) && !pinnedSet[url]) {
                pinnedSet[url] = true;
                ordered.push(url);
            }
        }
        for (var j = 0; j < cur.length; j++) {
            var u = String(cur[j]);
            if (!pinnedSet[u]) ordered.push(u);
        }
        return ordered;
    }

    function moveDockItem(fromIdx, toIdx) {
        var n = tasksModel.count;
        if (fromIdx < 0 || toIdx < 0 || fromIdx >= n || toIdx >= n || fromIdx === toIdx) return;
        tasksModel.move(fromIdx, toIdx);
        tasksModel.syncLaunchers();
        Qt.callLater(function() {
            var ordered = root.extractPinnedOrder();
            if (ordered.length > 0) root.saveLaunchers(ordered);
        });
    }

    function dropIndexForX(localX) {
        var n = tasksModel.count;
        if (n <= 1) return 0;
        var ls = root.layoutState;
        var leftEdge = (dockRootRef ? dockRootRef.width : ls.restWidth) * 0.5 - ls.restWidth * 0.5;
        var rel = localX - leftEdge;
        var idx = Math.floor(rel / root.baseSlotWidth);
        return Math.max(0, Math.min(n - 1, idx));
    }

    property Item dockRootRef: null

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
        var src = root.persistedLaunchers !== null ? root.persistedLaunchers : tasksModel.launcherList;
        var next = [];
        var removed = false;
        for (var i = 0; i < src.length; i++) {
            var cur = String(src[i]);
            if (cur === String(urlStr)) {
                removed = true;
            } else {
                next.push(cur);
            }
        }
        if (!removed) next.push(String(urlStr));
        root.saveLaunchers(next);
    }

    function isUrlPinned(urlStr) {
        if (!urlStr) return false;
        var cur = tasksModel.launcherList;
        for (var i = 0; i < cur.length; i++) {
            if (String(cur[i]) === String(urlStr)) return true;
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
        Layout.minimumWidth: root.totalRestWidth() + 40
        Layout.preferredWidth: root.totalRestWidth() + 260
        Layout.maximumWidth: 1880
        Layout.fillHeight: true
        Component.onCompleted: root.dockRootRef = dockRoot

        HoverHandler {
            id: dockHover
            blocking: false
            enabled: !root.menuOpen
            onHoveredChanged: {
                if (hovered) {
                    root.notePointer(point.position.x - dockRoot.width * 0.5);
                } else {
                    root.beginLeave();
                }
            }
            onPointChanged: {
                if (hovered) {
                    root.notePointer(point.position.x - dockRoot.width * 0.5);
                }
            }
        }

        // Borderless frosted twilight glass pill (smooth width, throttled KWin blur mask)
        Rectangle {
            id: dockPill
            height: root.pillHeight
            width: root.layoutState.restWidth + root.layoutState.totalExtra + 32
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
        }

        // Floating tooltip pill above hovered icon
        Rectangle {
            id: tipPill
            visible: root.pointerInside && !root.menuOpen && root.hoveredLabel !== "" && root.hoveredIndex >= 0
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
                            NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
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

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            preventStealing: root.isDragging && root.dragSourceIndex === taskSlot.index
                            acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                            cursorShape: (root.isDragging && root.dragSourceIndex === taskSlot.index) ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                            onEntered: {
                                if (!root.isDragging) {
                                    root.hoveredIndex = taskSlot.index;
                                    root.hoveredLabel = root.friendlyName(taskSlot.model.AppName || taskSlot.model.display);
                                }
                            }
                            onPressed: function(m) {
                                if (m.button === Qt.LeftButton) {
                                    root.didDrag = false;
                                    root.dragStartX = mapToItem(dockRoot, m.x, m.y).x;
                                }
                            }
                            onPositionChanged: function(m) {
                                var p = mapToItem(dockRoot, m.x, m.y);
                                if (m.buttons & Qt.LeftButton) {
                                    var delta = p.x - root.dragStartX;
                                    if (!root.isDragging && Math.abs(delta) >= 8) {
                                        root.isDragging = true;
                                        root.didDrag = true;
                                        root.dragSourceIndex = taskSlot.index;
                                        root.dragTargetIndex = taskSlot.index;
                                        root.dragOffsetX = delta;
                                        root.hoveredIndex = -1;
                                        root.hoveredLabel = "";
                                        root.pointerInside = false;
                                        root.wakeAnim();
                                        return;
                                    }
                                    if (root.isDragging && root.dragSourceIndex === taskSlot.index) {
                                        root.dragOffsetX = delta;
                                        root.dragTargetIndex = root.dropIndexForX(p.x);
                                        return;
                                    }
                                }
                                root.notePointer(p.x - dockRoot.width * 0.5);
                                root.hoveredIndex = taskSlot.index;
                                root.hoveredLabel = root.friendlyName(taskSlot.model.AppName || taskSlot.model.display);
                            }
                            onReleased: function(m) {
                                if (root.isDragging && root.dragSourceIndex === taskSlot.index) {
                                    var fromIdx = root.dragSourceIndex;
                                    var toIdx = root.dragTargetIndex;
                                    root.isDragging = false;
                                    root.dragSourceIndex = -1;
                                    root.dragTargetIndex = -1;
                                    root.dragOffsetX = 0.0;
                                    if (fromIdx !== toIdx) {
                                        root.moveDockItem(fromIdx, toIdx);
                                    }
                                }
                            }
                            onCanceled: {
                                if (root.isDragging && root.dragSourceIndex === taskSlot.index) {
                                    root.isDragging = false;
                                    root.dragSourceIndex = -1;
                                    root.dragTargetIndex = -1;
                                    root.dragOffsetX = 0.0;
                                }
                            }
                            onClicked: function(m) {
                                if (m.button === Qt.RightButton) {
                                    root.openAppMenu(taskSlot.index, iconWrap, taskSlot.model);
                                    return;
                                }
                                if (root.didDrag) {
                                    root.didDrag = false;
                                    return;
                                }
                                bounceAnim.restart();
                                var midx = tasksModel.makeModelIndex(taskSlot.index);
                                if (m.button === Qt.MiddleButton) {
                                    tasksModel.requestNewInstance(midx);
                                } else if (taskSlot.isActive) {
                                    tasksModel.requestToggleMinimized(midx);
                                } else {
                                    tasksModel.requestActivate(midx);
                                }
                            }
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
                    if (n <= 0) return 0;
                    var ls = root.layoutState;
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

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onEntered: {
                            root.hoveredIndex = trashSlot.trashIdx;
                            root.hoveredLabel = "Trash";
                        }
                        onPositionChanged: function(m) {
                            var p = mapToItem(dockRoot, m.x, m.y);
                            root.notePointer(p.x - dockRoot.width * 0.5);
                            root.hoveredIndex = trashSlot.trashIdx;
                            root.hoveredLabel = "Trash";
                        }
                        onClicked: function(m) {
                            if (m.button === Qt.RightButton) {
                                root.openTrashMenu(trashWrap);
                                return;
                            }
                            trashBounce.restart();
                            cmdExec.connectSource("nohup dolphin trash:/ >/dev/null 2>&1 &");
                        }
                    }
                }
            }
        }
    }
}
