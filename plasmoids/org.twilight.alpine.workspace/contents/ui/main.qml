import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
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

    fullRepresentation: Item {
        Layout.minimumWidth: labelRow.implicitWidth + 18
        Layout.preferredWidth: labelRow.implicitWidth + 24
        Layout.fillHeight: true

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.NoButton
            onWheel: function(wheel) {
                if (wheel.angleDelta.y > 0) root.switchBy(-1);
                else if (wheel.angleDelta.y < 0) root.switchBy(1);
            }
        }

        RowLayout {
            id: labelRow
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
                    cursorShape: Qt.PointingHandCursor
                    onClicked: kwinExec.connectSource("qdbus6 org.kde.kglobalaccel /component/kwin invokeShortcut Overview")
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
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.activateDesktop(index)
                        }
                    }
                }
            }
        }
    }
}
