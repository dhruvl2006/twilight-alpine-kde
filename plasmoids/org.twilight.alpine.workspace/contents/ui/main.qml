import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.extras as PlasmaExtras
import org.kde.taskmanager as TaskManager
import org.kde.plasma.plasma5support as Plasma5Support

PlasmoidItem {
    id: root
    preferredRepresentation: fullRepresentation
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground

    TaskManager.VirtualDesktopInfo {
        id: desktopInfo
    }

    Plasma5Support.DataSource {
        id: kwinExec
        engine: "executable"
        onNewData: function(src, data) { disconnectSource(src); }
    }

    readonly property int currentIndex: {
        var ids = desktopInfo.desktopIds;
        var cur = desktopInfo.currentDesktop;
        for (var i = 0; i < ids.length; i++) {
            if (ids[i] === cur) return i;
        }
        return 0;
    }

    readonly property string currentLabel: {
        var num = (currentIndex + 1 < 10 ? "0" : "") + (currentIndex + 1);
        var names = desktopInfo.desktopNames;
        var raw = (names && currentIndex < names.length) ? names[currentIndex] : "Core";
        var pretty = raw.charAt(0).toUpperCase() + raw.slice(1).toLowerCase();
        return num + "  ·  " + pretty;
    }

    function activateDesktop(idx) {
        var total = desktopInfo.desktopIds.length;
        if (total < 1) return;
        var target = ((idx % total) + total) % total + 1;
        kwinExec.connectSource("qdbus6 org.kde.KWin /KWin setCurrentDesktop " + target);
    }

    function switchBy(delta) {
        activateDesktop(currentIndex + delta);
    }

    function addDesktop() {
        var total = desktopInfo.desktopIds.length;
        if (total >= 10) return;
        var nextNum = total + 1;
        var name = "DESK " + nextNum;
        kwinExec.connectSource("qdbus6 org.kde.KWin /VirtualDesktopManager createDesktop " + total + " \"" + name + "\"");
    }

    function removeLastDesktop() {
        var ids = desktopInfo.desktopIds;
        if (ids.length <= 1) return;
        var lastId = ids[ids.length - 1];
        kwinExec.connectSource("qdbus6 org.kde.KWin /VirtualDesktopManager removeDesktop \"" + lastId + "\"");
    }

    fullRepresentation: Item {
        id: wsRoot
        Layout.minimumWidth: coreRow.implicitWidth + 128
        Layout.preferredWidth: coreRow.implicitWidth + 136
        Layout.fillHeight: true

        HoverHandler {
            id: barHover
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.RightButton
            onWheel: function(wheel) {
                if (wheel.angleDelta.y > 0) root.switchBy(-1);
                else if (wheel.angleDelta.y < 0) root.switchBy(1);
            }
            onClicked: function(m) {
                if (m.button === Qt.RightButton) {
                    wsMenu.openRelative();
                }
            }
        }

        PlasmaExtras.Menu {
            id: wsMenu
            visualParent: wsRoot
            placement: PlasmaExtras.Menu.BottomPosedLeftAlignedPopup
            PlasmaExtras.MenuItem {
                text: "Add Workspace"
                icon: "list-add"
                enabled: desktopInfo.desktopIds.length < 10
                onClicked: root.addDesktop()
            }
            PlasmaExtras.MenuItem {
                text: "Remove Last Workspace"
                icon: "list-remove"
                enabled: desktopInfo.desktopIds.length > 1
                onClicked: root.removeLastDesktop()
            }
            PlasmaExtras.MenuItem { separator: true }
            PlasmaExtras.MenuItem {
                text: "Open Overview"
                icon: "view-grid"
                onClicked: kwinExec.connectSource("qdbus6 org.kde.kglobalaccel /component/kwin invokeShortcut Overview")
            }
        }

        RowLayout {
            id: coreRow
            anchors.centerIn: parent
            spacing: 14

            Text {
                text: root.currentLabel
                color: titleMa.containsMouse ? "#D7B4FF" : "#EAE8F6"
                font.family: "Adwaita Sans"
                font.pixelSize: 15
                font.weight: Font.Medium
                font.letterSpacing: 1
                Behavior on color { ColorAnimation { duration: 150 } }

                MouseArea {
                    id: titleMa
                    anchors.fill: parent
                    anchors.margins: -4
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: function(m) {
                        if (m.button === Qt.RightButton) wsMenu.openRelative();
                        else kwinExec.connectSource("qdbus6 org.kde.kglobalaccel /component/kwin invokeShortcut Overview");
                    }
                }
            }

            Row {
                spacing: 6
                Repeater {
                    model: desktopInfo.desktopIds.length
                    Item {
                        width: index === root.currentIndex ? 24 : 12
                        height: 22
                        Rectangle {
                            anchors.centerIn: parent
                            width: index === root.currentIndex ? 22 : 7
                            height: 7
                            radius: 4
                            color: index === root.currentIndex ? "#B982FF" : (dotMa.containsMouse ? "#D7B4FF" : Qt.rgba(0.84, 0.80, 0.96, 0.34))
                            Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                            Behavior on color { ColorAnimation { duration: 150 } }
                        }
                        MouseArea {
                            id: dotMa
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: function(m) {
                                if (m.button === Qt.RightButton) wsMenu.openRelative();
                                else root.activateDesktop(index);
                            }
                        }
                    }
                }
            }
        }

        // Minimal borderless - / + pager controls anchored outside coreRow so label stays centered
        Row {
            anchors.left: coreRow.right
            anchors.leftMargin: 12
            anchors.verticalCenter: coreRow.verticalCenter
            spacing: 4
            opacity: barHover.hovered ? 1.0 : 0.0
            Behavior on opacity { NumberAnimation { duration: 150 } }

            PlasmaCore.ToolTipArea {
                width: 20; height: 22
                mainText: "Remove workspace"
                location: PlasmaCore.Types.TopEdge
                active: barHover.hovered && desktopInfo.desktopIds.length > 1
                Text {
                    anchors.centerIn: parent
                    text: "−"
                    color: desktopInfo.desktopIds.length <= 1 ? Qt.rgba(0.75, 0.72, 0.88, 0.25) : (rmMa.containsMouse ? "#F48C7A" : "#C8C2DF")
                    font.family: "Adwaita Sans"
                    font.pixelSize: 16
                    font.weight: Font.Normal
                    Behavior on color { ColorAnimation { duration: 120 } }
                }
                MouseArea {
                    id: rmMa
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: barHover.hovered && desktopInfo.desktopIds.length > 1
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.removeLastDesktop()
                }
            }

            PlasmaCore.ToolTipArea {
                width: 20; height: 22
                mainText: "Add workspace"
                location: PlasmaCore.Types.TopEdge
                active: barHover.hovered && desktopInfo.desktopIds.length < 10
                Text {
                    anchors.centerIn: parent
                    text: "+"
                    color: desktopInfo.desktopIds.length >= 10 ? Qt.rgba(0.75, 0.72, 0.88, 0.25) : (addMa.containsMouse ? "#CFA0FF" : "#C8C2DF")
                    font.family: "Adwaita Sans"
                    font.pixelSize: 16
                    font.weight: Font.Normal
                    Behavior on color { ColorAnimation { duration: 120 } }
                }
                MouseArea {
                    id: addMa
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: barHover.hovered && desktopInfo.desktopIds.length < 10
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.addDesktop()
                }
            }
        }
    }
}
