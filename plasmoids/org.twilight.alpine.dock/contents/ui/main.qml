import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.taskmanager as TaskManager
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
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

    function clearPanelBackground() {
        var c = Plasmoid.containment;
        if (c && c.backgroundHints !== undefined && c.backgroundHints !== PlasmaCore.Types.NoBackground) {
            c.backgroundHints = PlasmaCore.Types.NoBackground;
        }
    }

    function syncDockBlurMask(pillItem) {
        if (!root.panelColorizer || !root.panelElement || !pillItem || pillItem.width <= 0 || pillItem.height <= 0) return;
        var pt = pillItem.mapToItem(root.panelElement, 0, 0);
        root.panelColorizer.updatePanelMask(
            0,
            pillItem,
            pillItem.radius,
            pillItem.radius,
            pillItem.radius,
            pillItem.radius,
            Qt.point(pt.x, pt.y),
            5,
            true
        );
    }

    Component.onCompleted: {
        clearPanelBackground();
        try {
            root.panelColorizer = Qt.createQmlObject("import org.kde.plasma.panelcolorizer 1.0; PanelColorizer {}", root);
        } catch (err) {
            root.panelColorizer = null;
        }
    }

    Binding {
        target: root.panelElement
        property: "panelMask"
        value: root.panelColorizer ? root.panelColorizer.mask : null
        when: root.panelElement !== null && root.panelColorizer !== null && root.panelColorizer.hasRegions
    }

    Timer {
        interval: 400
        running: true
        repeat: false
        onTriggered: {
            root.clearPanelBackground();
            if (dockPillRef) root.syncDockBlurMask(dockPillRef);
        }
    }

    property Item dockPillRef: null

    // Bigger, plush macOS-proportioned dock metrics
    readonly property int baseIconSize: 52
    readonly property int renderIconSize: 78 // Pre-rasterized at max zoom so GPU only scales smoothly!
    readonly property int baseSlotWidth: 62
    readonly property int dividerWidth: 18
    readonly property int pillHeight: 78
    readonly property int pillBottomMargin: 10
    readonly property real maxScale: 1.44 // 52 -> 75px at peak zoom
    readonly property real effectRadius: 150.0

    // Vsync-smoothed hover state (zero Behavior fighting, zero jitter!)
    property bool pointerInside: false
    property real targetHoverX: 0.0
    property real smoothHoverX: 0.0
    property real smoothStrength: 0.0

    property int hoveredIndex: -1
    property string hoveredLabel: ""

    readonly property var defaultLaunchers: [
        "preferred://browser",
        "applications:kitty.desktop",
        "applications:com.microsoft.VSCode.desktop",
        "preferred://filemanager",
        "applications:systemsettings.desktop",
        "applications:md.obsidian.Obsidian.desktop",
        "applications:org.kde.discover.desktop"
    ]

    TaskManager.TasksModel {
        id: tasksModel
        groupMode: TaskManager.TasksModel.GroupApplications
        filterByVirtualDesktop: false
        filterByActivity: false
        filterByScreen: false
        launchInPlace: true
        launcherList: root.defaultLaunchers
        sortMode: TaskManager.TasksModel.SortManual
    }

    Plasma5Support.DataSource {
        id: cmdExec
        engine: "executable"
        onNewData: function(src, data) { disconnectSource(src); }
    }

    // Single compositor-synced FrameAnimation drives all icon scales in lockstep (60fps silky!)
    FrameAnimation {
        id: magLoop
        running: root.pointerInside || root.smoothStrength > 0.002
        onTriggered: {
            var targetS = root.pointerInside ? 1.0 : 0.0;
            // Frame-rate independent exponential smoothing
            var dt = Math.min(0.05, Math.max(0.004, frameTime));
            var kStrength = 1.0 - Math.exp(-dt * 14.0);
            var kHover = 1.0 - Math.exp(-dt * 20.0);
            var nextS = root.smoothStrength + (targetS - root.smoothStrength) * kStrength;
            if (!root.pointerInside && nextS < 0.002) {
                root.smoothStrength = 0.0;
            } else {
                root.smoothStrength = nextS;
            }
            if (root.pointerInside) {
                root.smoothHoverX = root.smoothHoverX + (root.targetHoverX - root.smoothHoverX) * kHover;
            }
            if (root.dockPillRef) {
                root.syncDockBlurMask(root.dockPillRef);
            }
        }
    }

    function totalRestWidth() {
        return tasksModel.count * root.baseSlotWidth + root.dividerWidth + root.baseSlotWidth;
    }

    function restOffsetForIndex(idx) {
        var tw = totalRestWidth();
        var x = idx * root.baseSlotWidth;
        if (idx >= tasksModel.count) {
            x += root.dividerWidth;
        }
        return (x + root.baseSlotWidth * 0.5) - (tw * 0.5);
    }

    function scaleForIndex(idx) {
        if (root.smoothStrength <= 0.002) return 1.0;
        var d = Math.abs(root.smoothHoverX - restOffsetForIndex(idx));
        if (d >= root.effectRadius) return 1.0;
        var bell = 0.5 * (1.0 + Math.cos(Math.PI * d / root.effectRadius));
        return 1.0 + (root.maxScale - 1.0) * bell * root.smoothStrength;
    }

    function friendlyName(raw) {
        var s = String(raw || "").trim();
        if (!s) return "App";
        if (s.length > 26) return s.slice(0, 25) + "...";
        return s;
    }

    function currentSlotCenterX(dockW, idx) {
        if (idx < 0) return dockW * 0.5;
        var total = 0;
        var targetX = 0;
        var n = tasksModel.count;
        for (var i = 0; i <= n; i++) {
            var sw = root.baseSlotWidth * scaleForIndex(i);
            if (i === n) total += root.dividerWidth;
            if (i === idx) targetX = total + sw * 0.5;
            total += sw;
        }
        return (dockW - total) * 0.5 + targetX;
    }

    fullRepresentation: Item {
        id: dockRoot
        Layout.minimumWidth: root.totalRestWidth() + 40
        Layout.preferredWidth: root.totalRestWidth() + 260
        Layout.maximumWidth: 1880
        Layout.fillHeight: true

        HoverHandler {
            id: dockHover
            onHoveredChanged: {
                if (hovered) {
                    var initX = point.position.x - dockRoot.width * 0.5;
                    if (root.smoothStrength <= 0.01) {
                        root.smoothHoverX = initX;
                    }
                    root.targetHoverX = initX;
                    root.pointerInside = true;
                } else {
                    root.pointerInside = false;
                    root.hoveredIndex = -1;
                    root.hoveredLabel = "";
                }
            }
            onPointChanged: {
                if (hovered) {
                    root.targetHoverX = point.position.x - dockRoot.width * 0.5;
                }
            }
        }

        // Borderless frosted twilight glass pill (real KWin blur mask, zero border!)
        Rectangle {
            id: dockPill
            height: root.pillHeight
            anchors.bottom: parent.bottom
            anchors.bottomMargin: root.pillBottomMargin
            anchors.left: iconRow.left
            anchors.leftMargin: -16
            anchors.right: iconRow.right
            anchors.rightMargin: -16
            radius: 24
            color: Qt.rgba(0.09, 0.08, 0.16, 0.38)
            border.width: 0

            Component.onCompleted: {
                root.dockPillRef = dockPill;
                Qt.callLater(function() { root.syncDockBlurMask(dockPill); });
            }
            onXChanged: Qt.callLater(function() { root.syncDockBlurMask(dockPill); })
            onWidthChanged: Qt.callLater(function() { root.syncDockBlurMask(dockPill); })
            onHeightChanged: Qt.callLater(function() { root.syncDockBlurMask(dockPill); })
        }

        // Floating tooltip pill above hovered icon (clean borderless frosted style)
        Rectangle {
            id: tipPill
            visible: root.pointerInside && root.hoveredLabel !== "" && root.hoveredIndex >= 0
            opacity: visible ? 1.0 : 0.0
            height: 26
            width: tipTxt.implicitWidth + 20
            radius: 9
            color: Qt.rgba(0.08, 0.07, 0.14, 0.88)
            border.width: 0
            x: Math.max(4, Math.min(dockRoot.width - width - 4, root.currentSlotCenterX(dockRoot.width, root.hoveredIndex) - width * 0.5))
            y: Math.max(2, dockRoot.height - root.pillBottomMargin - 18 - root.baseIconSize * root.scaleForIndex(root.hoveredIndex) - height - 10)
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

        // Icons row (pure GPU scale from pre-rasterized 78x78 texture!)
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

                    readonly property real magScale: root.scaleForIndex(taskSlot.index)
                    readonly property bool isRunning: !!(taskSlot.model.IsWindow || (taskSlot.model.ChildCount && taskSlot.model.ChildCount > 0))
                    readonly property bool isActive: !!taskSlot.model.IsActive

                    width: root.baseSlotWidth * magScale
                    height: iconRow.height

                    SequentialAnimation {
                        id: bounceAnim
                        NumberAnimation { target: taskSlot; property: "bounceY"; to: -10; duration: 100; easing.type: Easing.OutQuad }
                        NumberAnimation { target: taskSlot; property: "bounceY"; to: 0; duration: 150; easing.type: Easing.OutBounce }
                    }

                    // Fixed 78x78 pre-rasterized icon scaled purely on GPU (ZERO SVG re-rasterization!)
                    Item {
                        width: root.renderIconSize
                        height: root.renderIconSize
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 15 - taskSlot.bounceY + (taskSlot.magScale - 1.0) * 6
                        transformOrigin: Item.Bottom
                        scale: (root.baseIconSize / root.renderIconSize) * taskSlot.magScale

                        Kirigami.Icon {
                            anchors.fill: parent
                            source: taskSlot.model.decoration
                            smooth: true
                            animated: false
                        }
                    }

                    // Running / Active lavender pill indicator
                    Rectangle {
                        visible: taskSlot.isRunning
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
                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                        cursorShape: Qt.PointingHandCursor
                        onEntered: {
                            root.hoveredIndex = taskSlot.index;
                            root.hoveredLabel = root.friendlyName(taskSlot.model.AppName || taskSlot.model.display);
                        }
                        onClicked: function(m) {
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

            // Hairline divider before Trash
            Item {
                width: root.dividerWidth
                height: iconRow.height
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 20
                    width: 1
                    height: 36
                    color: Qt.rgba(0.82, 0.76, 0.98, 0.22)
                }
            }

            // Recycle Bin slot (same smooth GPU scaling!)
            Item {
                id: trashSlot
                readonly property int trashIdx: tasksModel.count
                readonly property real magScale: root.scaleForIndex(trashIdx)
                property real bounceY: 0

                width: root.baseSlotWidth * magScale
                height: iconRow.height

                SequentialAnimation {
                    id: trashBounce
                    NumberAnimation { target: trashSlot; property: "bounceY"; to: -10; duration: 100; easing.type: Easing.OutQuad }
                    NumberAnimation { target: trashSlot; property: "bounceY"; to: 0; duration: 150; easing.type: Easing.OutBounce }
                }

                Item {
                    width: root.renderIconSize
                    height: root.renderIconSize
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 15 - trashSlot.bounceY + (trashSlot.magScale - 1.0) * 6
                    transformOrigin: Item.Bottom
                    scale: (root.baseIconSize / root.renderIconSize) * trashSlot.magScale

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
                    cursorShape: Qt.PointingHandCursor
                    onEntered: {
                        root.hoveredIndex = trashSlot.trashIdx;
                        root.hoveredLabel = "Trash";
                    }
                    onClicked: {
                        trashBounce.restart();
                        cmdExec.connectSource("nohup dolphin trash:/ >/dev/null 2>&1 &");
                    }
                }
            }
        }
    }
}
