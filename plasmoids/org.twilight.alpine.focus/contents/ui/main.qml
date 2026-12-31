import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as Plasma5Support

PlasmoidItem {
    id: root
    preferredRepresentation: fullRepresentation
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    readonly property bool isEditing: !!(Plasmoid.containment && Plasmoid.containment.corona && Plasmoid.containment.corona.editMode)

    property bool addingTask: false
    property string tasksHash: ""
    property var focusTasks: []

    readonly property string focusScript: "python3 " + Qt.resolvedUrl("../scripts/focus_mgr.py").toString().replace("file://", "")
    readonly property string pollCmd: "cat " + Qt.resolvedUrl("../scripts/focus_mgr.py").toString().replace("file://", "").replace(/\/\.local\/share\/plasma\/plasmoids\/org\.twilight\.alpine\.focus\/contents\/scripts\/focus_mgr\.py$/, "/.local/share/nexus-focus.json")
    readonly property string iconBase: "file://" + Qt.resolvedUrl("../icons/").toString().replace("file://", "")

    Plasma5Support.DataSource {
        id: dataSource
        engine: "executable"
        connectedSources: [root.pollCmd]
        interval: 4000
        onNewData: function(src, data) {
            if (!data || !data.stdout) return;
            try {
                var tasks = JSON.parse(data.stdout.trim());
                if (Array.isArray(tasks)) {
                    var h = JSON.stringify(tasks);
                    if (h !== root.tasksHash) {
                        root.tasksHash = h;
                        root.focusTasks = tasks;
                    }
                }
            } catch (e) {}
        }
    }

    Plasma5Support.DataSource {
        id: actionExec
        engine: "executable"
        onNewData: function(src, data) { disconnectSource(src); }
    }

    function runCmd(c) { actionExec.connectSource(c); }

    function toggleTask(idx) {
        var copy = [];
        for (var i = 0; i < root.focusTasks.length; i++) {
            copy.push({"text": root.focusTasks[i].text, "done": i === idx ? !root.focusTasks[i].done : root.focusTasks[i].done});
        }
        root.tasksHash = JSON.stringify(copy);
        root.focusTasks = copy;
        runCmd(root.focusScript + " toggle " + idx);
    }

    function deleteTask(idx) {
        var copy = [];
        for (var i = 0; i < root.focusTasks.length; i++) {
            if (i !== idx) copy.push(root.focusTasks[i]);
        }
        root.tasksHash = JSON.stringify(copy);
        root.focusTasks = copy;
        runCmd(root.focusScript + " delete " + idx);
    }

    function addTask(txt) {
        var clean = txt.trim();
        if (!clean) return;
        var copy = root.focusTasks.slice();
        copy.push({"text": clean, "done": false});
        root.tasksHash = JSON.stringify(copy);
        root.focusTasks = copy;
        runCmd(root.focusScript + " add '" + clean.replace(/'/g, "") + "'");
    }

    fullRepresentation: Item {
        Layout.minimumWidth: 224
        Layout.minimumHeight: 112
        Layout.preferredWidth: 320
        Layout.preferredHeight: 208

        Rectangle {
            anchors.fill: parent
            radius: 16
            color: root.isEditing ? Qt.rgba(0.725, 0.51, 1.0, 0.06) : "transparent"
            border.width: root.isEditing ? 1 : 0
            border.color: Qt.rgba(0.725, 0.51, 1.0, 0.65)
            visible: root.isEditing

            Text {
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.margins: 8
                text: Math.round(parent.width / 16) + "×" + Math.round(parent.height / 16) + " GRID"
                color: "#CFA0FF"
                font.family: "Adwaita Mono"
                font.pixelSize: 10
            }
        }

        HoverHandler { id: cardHover }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 6
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Rectangle {
                    width: 7
                    height: 7
                    radius: 4
                    color: "#CFA0FF"
                }

                Text {
                    text: "FOCUS"
                    color: "#F8F6FF"
                    font.family: "Adwaita Sans"
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    font.letterSpacing: 3
                    style: Text.Raised
                    styleColor: Qt.rgba(0.02, 0.01, 0.06, 0.72)
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: Qt.rgba(0.92, 0.89, 1.0, 0.28)
                }

                Rectangle {
                    width: 24; height: 24; radius: 7
                    color: "transparent"

                    Text {
                        anchors.centerIn: parent
                        text: root.addingTask ? "×" : "+"
                        color: addBtnMa.containsMouse || root.addingTask ? "#CFA0FF" : "#F8F6FF"
                        font.pixelSize: 19
                        font.weight: Font.Normal
                        style: Text.Raised
                        styleColor: Qt.rgba(0.02, 0.01, 0.06, 0.72)
                        Behavior on color { ColorAnimation { duration: 120 } }
                    }

                    MouseArea {
                        id: addBtnMa
                        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: { root.addingTask = !root.addingTask; if (root.addingTask) newTaskField.forceActiveFocus(); }
                    }
                }
            }

            Column {
                visible: root.addingTask
                Layout.fillWidth: true
                spacing: 4

                QQC2.TextField {
                    id: newTaskField
                    width: parent.width
                    placeholderText: "Add a focus item..."
                    placeholderTextColor: Qt.rgba(0.84, 0.80, 0.96, 0.72)
                    color: "#FFFFFF"
                    font.family: "Adwaita Sans"
                    font.pixelSize: 15
                    leftPadding: 0
                    rightPadding: 0
                    background: null
                    Keys.onReturnPressed: { root.addTask(text); text = ""; root.addingTask = false; }
                    Keys.onEscapePressed: { text = ""; root.addingTask = false; }
                }

                Rectangle {
                    width: parent.width
                    height: 1
                    color: Qt.rgba(0.82, 0.65, 1.0, 0.75)
                }
            }

            Text {
                visible: root.focusTasks.length === 0 && !root.addingTask
                Layout.fillWidth: true
                text: "Nothing queued for now."
                color: Qt.rgba(0.95, 0.93, 1.0, 0.88)
                font.family: "Adwaita Sans"
                font.pixelSize: 14
                font.weight: Font.Normal
                style: Text.Raised
                styleColor: Qt.rgba(0.02, 0.01, 0.06, 0.72)
            }

            ListView {
                visible: root.focusTasks.length > 0
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 6
                model: root.focusTasks

                delegate: Item {
                    id: taskRow
                    width: ListView.view.width
                    height: 32

                    HoverHandler {
                        id: rowHover
                    }

                    RowLayout {
                        anchors.fill: parent
                        spacing: 12

                        Rectangle {
                            width: 17; height: 17; radius: 9
                            color: modelData.done ? "#CFA0FF" : "transparent"
                            border.width: 1.5
                            border.color: modelData.done ? "#DFC4FF" : Qt.rgba(0.94, 0.91, 1.0, 0.74)
                            Text { anchors.centerIn: parent; text: "✓"; visible: modelData.done; color: "#0D0B18"; font.pixelSize: 11; font.weight: Font.Bold }
                        }

                        Text {
                            text: modelData.text
                            color: modelData.done ? Qt.rgba(0.82, 0.79, 0.94, 0.70) : "#FFFFFF"
                            font.family: "Adwaita Sans"
                            font.pixelSize: 15
                            font.weight: Font.Normal
                            font.strikeout: modelData.done
                            style: Text.Raised
                            styleColor: Qt.rgba(0.02, 0.01, 0.06, 0.72)
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }

                        Item {
                            Layout.preferredWidth: 26
                            Layout.preferredHeight: 26

                            Rectangle {
                                anchors.fill: parent
                                radius: 7
                                opacity: rowHover.hovered || delMa.containsMouse ? 1.0 : 0.0
                                color: delMa.containsMouse ? Qt.rgba(0.957, 0.424, 0.533, 0.22) : "transparent"
                                Behavior on opacity { NumberAnimation { duration: 100 } }

                                Text {
                                    anchors.centerIn: parent
                                    text: "×"
                                    color: delMa.containsMouse ? "#F46C88" : "#DCD6F0"
                                    font.pixelSize: 17
                                    font.weight: Font.Normal
                                }
                            }

                            MouseArea {
                                id: delMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.deleteTask(index)
                            }
                        }
                    }

                    MouseArea {
                        id: rowMa
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.rightMargin: 30
                        hoverEnabled: false
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.toggleTask(index)
                    }
                }
            }

            Item { Layout.fillHeight: true; visible: root.focusTasks.length === 0 }
        }
    }
}
