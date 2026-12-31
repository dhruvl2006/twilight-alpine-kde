import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import QtQuick.Window
import org.kde.kirigami as Kirigami
import org.kde.layershell as LayerShell

Window {
    id: win
    visible: false
    color: "transparent"
    flags: Qt.FramelessWindowHint

    LayerShell.Window.layer: LayerShell.Window.LayerOverlay
    LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorBottom | LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorRight
    LayerShell.Window.exclusionZone: -1
    LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityExclusive
    LayerShell.Window.scope: "nexus-spotlight"

    property real reveal: 0.0
    property bool pointerMoved: false
    readonly property string iconBase: "file://__HOME__/.local/share/nexus-spotlight/icons/"

    function openSpotlight(initialQuery) {
        var q = (initialQuery !== undefined && initialQuery !== null) ? String(initialQuery) : "";
        var alreadyOpen = win.visible;
        if (alreadyOpen && q.length === 1 && !searchField.activeFocus) {
            // Append rapid desktop keystrokes arriving before focus settles
            searchField.text = searchField.text + q;
        } else if (!alreadyOpen) {
            win.pointerMoved = false;
            searchField.text = q;
            spotlight.updateQuery(q);
            resultsList.currentIndex = 0;
            resultsList.positionViewAtBeginning();
            win.reveal = 0.0;
            win.visible = true;
            revealAnim.restart();
        } else if (q.length > 1) {
            searchField.text = q;
        }
        focusTimer.restart();
    }

    function closeSpotlight() {
        win.visible = false;
        searchField.text = "";
        spotlight.updateQuery("");
    }

    function toggleSpotlight() {
        if (win.visible) {
            closeSpotlight();
        } else {
            openSpotlight("");
        }
    }

    function runSelected() {
        if (resultsList.count === 0) return;
        var idx = Math.max(0, resultsList.currentIndex);
        spotlight.runResult(idx);
        closeSpotlight();
    }

    NumberAnimation {
        id: revealAnim
        target: win
        property: "reveal"
        from: 0.0
        to: 1.0
        duration: 130
        easing.type: Easing.OutCubic
    }

    Timer {
        id: focusTimer
        interval: 15
        onTriggered: {
            searchField.forceActiveFocus();
            searchField.cursorPosition = searchField.text.length;
        }
    }

    // Subtle dark scrim (click outside card to dismiss)
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0.02, 0.015, 0.045, 0.42 * win.reveal)
        MouseArea { anchors.fill: parent; onClicked: win.closeSpotlight() }
    }

    // Centered flat glass palette matching reference
    Item {
        id: cardWrap
        width: 740
        height: paletteCard.height
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(170 - 12 * (1.0 - win.reveal))
        opacity: win.reveal

        // Soft neutral dark shadow (no heavy neon aura or gradients)
        Rectangle {
            anchors.fill: paletteCard
            anchors.margins: -8
            radius: 30
            color: Qt.rgba(0.0, 0.0, 0.0, 0.16)
        }
        Rectangle {
            anchors.fill: paletteCard
            anchors.margins: -3
            radius: 25
            color: Qt.rgba(0.0, 0.0, 0.0, 0.26)
        }

        Rectangle {
            id: paletteCard
            width: parent.width
            height: innerCol.implicitHeight
            radius: 22
            clip: true
            color: Qt.rgba(0.068, 0.060, 0.114, 0.97)
            border.width: 1
            border.color: Qt.rgba(0.68, 0.48, 0.92, 0.78)

            // Block outside-dismiss clicks inside card
            MouseArea { anchors.fill: parent }

            ColumnLayout {
                id: innerCol
                width: parent.width
                spacing: 0

                // === SEARCH BAR ===
                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 74
                    Layout.leftMargin: 24
                    Layout.rightMargin: 22
                    spacing: 16

                    Image {
                        source: win.iconBase + "search.svg"
                        width: 24; height: 24
                        sourceSize.width: 24; sourceSize.height: 24
                        smooth: true
                        opacity: 0.92
                    }

                    QQC2.TextField {
                        id: searchField
                        Layout.fillWidth: true
                        placeholderText: "Search apps, files, actions..."
                        placeholderTextColor: "#787296"
                        color: "#F8F7FD"
                        selectionColor: "#5C409E"
                        selectedTextColor: "#FFFFFF"
                        font.family: "Adwaita Sans"
                        font.pixelSize: 25
                        font.weight: Font.Medium
                        background: null
                        focus: true

                        cursorDelegate: Rectangle {
                            width: 2
                            color: "#C494FF"
                            SequentialAnimation on opacity {
                                loops: Animation.Infinite
                                running: searchField.activeFocus && win.visible
                                NumberAnimation { to: 1.0; duration: 0 }
                                PauseAnimation { duration: 520 }
                                NumberAnimation { to: 0.0; duration: 0 }
                                PauseAnimation { duration: 520 }
                            }
                        }

                        onTextChanged: {
                            spotlight.updateQuery(text);
                            resultsList.currentIndex = 0;
                            resultsList.positionViewAtBeginning();
                        }

                        Keys.onPressed: function(ev) {
                            if ((ev.modifiers & Qt.ControlModifier) && !(ev.modifiers & Qt.AltModifier)) {
                                var ch = "";
                                if (ev.key === Qt.Key_N) ch = "n";
                                else if (ev.key === Qt.Key_O) ch = "o";
                                else if (ev.key === Qt.Key_L) ch = "l";
                                if (ch) {
                                    var sh = !!(ev.modifiers & Qt.ShiftModifier);
                                    if (spotlight.triggerShortcut(ch, sh)) {
                                        win.closeSpotlight();
                                        ev.accepted = true;
                                    }
                                }
                            }
                        }

                        Keys.onEscapePressed: win.closeSpotlight()
                        Keys.onReturnPressed: win.runSelected()
                        Keys.onEnterPressed: win.runSelected()
                        Keys.onDownPressed: {
                            if (resultsList.count > 0) {
                                resultsList.currentIndex = (resultsList.currentIndex + 1) % resultsList.count;
                                spotlight.syncActiveIndex(resultsList.currentIndex);
                            }
                        }
                        Keys.onUpPressed: {
                            if (resultsList.count > 0) {
                                resultsList.currentIndex = (resultsList.currentIndex - 1 + resultsList.count) % resultsList.count;
                                spotlight.syncActiveIndex(resultsList.currentIndex);
                            }
                        }
                        Keys.onTabPressed: {
                            if (resultsList.count > 0) {
                                resultsList.currentIndex = (resultsList.currentIndex + 1) % resultsList.count;
                                spotlight.syncActiveIndex(resultsList.currentIndex);
                            }
                        }
                    }

                    // Keycap badge (Alt Space)
                    Rectangle {
                        height: 30
                        width: keyLbl.implicitWidth + 20
                        radius: 8
                        color: "#1B182A"
                        border.width: 1
                        border.color: "#38324F"

                        Text {
                            id: keyLbl
                            anchors.centerIn: parent
                            text: "Alt Space"
                            color: "#E8E5F4"
                            font.family: "Adwaita Sans"
                            font.pixelSize: 13
                            font.weight: Font.Medium
                        }
                    }
                }

                // Hairline divider
                Rectangle {
                    Layout.fillWidth: true
                    Layout.leftMargin: 22
                    Layout.rightMargin: 22
                    height: 1
                    color: "#2E2844"
                }

                // === RESULTS LIST ===
                ListView {
                    id: resultsList
                    Layout.fillWidth: true
                    Layout.preferredHeight: count > 0 ? (count * 62 + 20) : 56
                    Layout.topMargin: 8
                    Layout.bottomMargin: 6
                    Layout.leftMargin: 12
                    Layout.rightMargin: 12
                    interactive: false
                    spacing: 4
                    model: spotlight.results

                    delegate: Rectangle {
                        id: rowRect
                        required property int index
                        required property var modelData
                        readonly property bool selected: ListView.isCurrentItem

                        width: ListView.view.width
                        height: 58
                        radius: 13
                        color: selected ? Qt.rgba(0.24, 0.17, 0.37, 0.78) : (rowMa.containsMouse ? Qt.rgba(1, 1, 1, 0.04) : "transparent")
                        border.width: selected ? 1 : 0
                        border.color: Qt.rgba(0.68, 0.48, 0.92, 0.85)

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 16
                            anchors.rightMargin: 14
                            spacing: 16

                            Item {
                                Layout.preferredWidth: 34
                                Layout.preferredHeight: 34

                                Kirigami.Icon {
                                    anchors.fill: parent
                                    visible: rowRect.modelData.iconFile === ""
                                    source: rowRect.modelData.icon
                                    animated: false
                                    smooth: true
                                }

                                Image {
                                    anchors.centerIn: parent
                                    visible: rowRect.modelData.iconFile !== ""
                                    source: rowRect.modelData.iconFile
                                    width: 28; height: 28
                                    sourceSize.width: 28; sourceSize.height: 28
                                    smooth: true
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2

                                Text {
                                    text: String(rowRect.modelData.title || "")
                                    color: "#F8F7FD"
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 16
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }

                                Text {
                                    text: String(rowRect.modelData.subtitle || "")
                                    color: rowRect.selected ? "#D2C9E6" : "#A29CBE"
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 13
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                            }

                            // Return keycap badge on active row
                            Rectangle {
                                visible: rowRect.selected
                                width: 32; height: 30
                                radius: 8
                                color: "#4D3B70"
                                border.width: 1
                                border.color: Qt.rgba(0.84, 0.72, 1.0, 0.25)

                                Image {
                                    anchors.centerIn: parent
                                    source: win.iconBase + "return.svg"
                                    width: 16; height: 16
                                    sourceSize.width: 16; sourceSize.height: 16
                                    smooth: true
                                }
                            }
                        }

                        MouseArea {
                            id: rowMa
                            anchors.fill: parent
                            enabled: win.reveal > 0.5
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onPositionChanged: {
                                win.pointerMoved = true;
                                if (resultsList.currentIndex !== rowRect.index) {
                                    resultsList.currentIndex = rowRect.index;
                                    spotlight.syncActiveIndex(rowRect.index);
                                }
                            }
                            onClicked: {
                                resultsList.currentIndex = rowRect.index;
                                win.runSelected();
                            }
                        }
                    }
                }

                // Hairline divider before Actions
                Rectangle {
                    Layout.fillWidth: true
                    Layout.leftMargin: 22
                    Layout.rightMargin: 22
                    height: 1
                    color: "#2E2844"
                }

                // === ACTIONS SECTION ===
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 12
                    Layout.bottomMargin: 14
                    Layout.leftMargin: 14
                    Layout.rightMargin: 14
                    spacing: 2

                    Text {
                        Layout.leftMargin: 14
                        Layout.bottomMargin: 4
                        text: "Actions"
                        color: "#A8A1C4"
                        font.family: "Adwaita Sans"
                        font.pixelSize: 13
                        font.weight: Font.Medium
                    }

                    Repeater {
                        model: spotlight.actions
                        Rectangle {
                            id: actRow
                            required property int index
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.preferredHeight: 44
                            radius: 10
                            color: actMa.containsMouse ? Qt.rgba(1, 1, 1, 0.05) : "transparent"

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 14
                                anchors.rightMargin: 12
                                spacing: 14

                                Image {
                                    source: actRow.modelData.iconFile
                                    width: 20; height: 20
                                    sourceSize.width: 20; sourceSize.height: 20
                                    smooth: true
                                    opacity: actMa.containsMouse ? 1.0 : 0.85
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: actRow.modelData.title
                                    color: actMa.containsMouse ? "#FFFFFF" : "#ECEAF6"
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 15
                                    font.weight: Font.Normal
                                }

                                Rectangle {
                                    height: 26
                                    width: scLbl.implicitWidth + 16
                                    radius: 7
                                    color: "#1B182A"
                                    border.width: 1
                                    border.color: "#38324F"

                                    Text {
                                        id: scLbl
                                        anchors.centerIn: parent
                                        text: actRow.modelData.shortcut
                                        color: "#CFCBE2"
                                        font.family: "Adwaita Sans"
                                        font.pixelSize: 12
                                        font.weight: Font.Medium
                                    }
                                }
                            }

                            MouseArea {
                                id: actMa
                                anchors.fill: parent
                                enabled: win.reveal > 0.5
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    var i = actRow.index;
                                    spotlight.runAction(i);
                                    win.closeSpotlight();
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
