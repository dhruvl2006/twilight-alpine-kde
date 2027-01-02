import QtQuick
import QtQuick.Layouts
import org.kde.plasma.private.brightnesscontrolplugin as Brightness

ColumnLayout {
    id: nlView
    property string iconBase: ""
    property bool nightOn: false
    property int nightTemp: 6500
    property int nightTarget: 4500
    property var screenBrightnessControl: null
    property var kbdBrightnessControl: null
    property bool popupOpen: false
    property int previewTemp: nightTarget > 0 ? nightTarget : 4500
    property bool previewActive: false
    property int queuedPreviewTemp: 4500

    onPopupOpenChanged: {
        if (!nlView.popupOpen) nlView.stopPreviewIfActive();
    }

    function stopPreviewIfActive() {
        previewDebounce.stop();
        if (nlView.previewActive) {
            nlView.previewActive = false;
            nlView.runCmd("qdbus6 org.kde.KWin /org/kde/KWin/NightLight stopPreview");
        }
    }

    onNightTargetChanged: {
        if (!previewActive && nightTarget > 0) previewTemp = nightTarget;
    }

    signal backRequested()
    signal runCmd(string cmd)
    signal openSettings(string cmd)
    signal nightToggled()

    Timer {
        id: previewDebounce
        interval: 45
        repeat: false
        onTriggered: nlView.runCmd("qdbus6 org.kde.KWin /org/kde/KWin/NightLight preview " + nlView.queuedPreviewTemp)
    }

    readonly property bool nightPaused: !!Brightness.NightLightInhibitor.inhibited
    readonly property bool nightWarm: nlView.nightOn && !nlView.nightPaused && nlView.nightTemp < 6500

    spacing: 14

    SubHeader {
        iconBase: nlView.iconBase
        titleText: "Display & Light"
        subtitleText: nlView.nightPaused ? "Night Light paused" : (nlView.nightWarm ? ("Warm tint active, " + nlView.nightTemp + "K") : (nlView.nightOn ? "Auto schedule active" : "Night Light off"))
        rightIcon: "cc-gear.svg"
        onBackClicked: {
            nlView.stopPreviewIfActive();
            nlView.backRequested();
        }
        onRightClicked: nlView.openSettings("nohup kcmshell6 kcm_nightlight >/dev/null 2>&1 &")
    }

    Flickable {
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        contentWidth: width
        contentHeight: nlCol.implicitHeight + 8
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: nlCol
            width: parent.width
            spacing: 16

            // Night Light 2-tile toggle row
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Rectangle {
                    Layout.fillWidth: true; Layout.preferredHeight: 60; radius: 16
                    color: Qt.rgba(1, 1, 1, 0.08)
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; spacing: 11
                        Rectangle {
                            Layout.preferredWidth: 36; Layout.preferredHeight: 36; radius: 18
                            color: nlView.nightWarm ? "#8E5CD9" : Qt.rgba(1, 1, 1, 0.11)
                            Image { anchors.centerIn: parent; source: nlView.iconBase + "cc-moon-light.svg"; width: 17; height: 17; sourceSize.width: 17; sourceSize.height: 17; smooth: true }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 1
                            Text { text: "Night Light"; color: "#F7F6FC"; font.family: "Adwaita Sans"; font.pixelSize: 13; font.weight: Font.DemiBold; elide: Text.ElideRight; Layout.fillWidth: true }
                            Text { text: nlView.nightPaused ? "Paused" : (nlView.nightWarm ? (nlView.nightTemp + "K") : (nlView.nightOn ? "Auto" : "Off")); color: "#9D99B5"; font.family: "Adwaita Sans"; font.pixelSize: 11; elide: Text.ElideRight; Layout.fillWidth: true }
                        }
                    }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: nlView.nightToggled() }
                }

                Rectangle {
                    Layout.fillWidth: true; Layout.preferredHeight: 60; radius: 16
                    color: schMa.containsMouse ? Qt.rgba(1, 1, 1, 0.125) : Qt.rgba(1, 1, 1, 0.08)
                    ColumnLayout {
                        anchors.centerIn: parent; spacing: 1
                        Text { Layout.alignment: Qt.AlignHCenter; text: "Schedule"; color: "#F7F6FC"; font.family: "Adwaita Sans"; font.pixelSize: 13; font.weight: Font.DemiBold }
                        Text { Layout.alignment: Qt.AlignHCenter; text: "Sun & times"; color: "#9D99B5"; font.family: "Adwaita Sans"; font.pixelSize: 11 }
                    }
                    MouseArea { id: schMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: nlView.openSettings("nohup kcmshell6 kcm_nighttime >/dev/null 2>&1 &") }
                }
            }

            // Color Temperature Card
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: tempCol.implicitHeight + 32
                radius: 16
                color: Qt.rgba(1, 1, 1, 0.07)

                ColumnLayout {
                    id: tempCol
                    anchors.fill: parent; anchors.margins: 16; spacing: 12

                    RowLayout {
                        Layout.fillWidth: true
                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 1
                            Text { text: "Color temperature"; color: "#9D99B5"; font.family: "Adwaita Sans"; font.pixelSize: 12 }
                            Text {
                                text: nlView.previewTemp + "K"
                                color: "#F7F6FC"
                                font.family: "Noto Serif Display"
                                font.pixelSize: 38
                                font.weight: Font.Light
                            }
                        }
                        Rectangle {
                            visible: nlView.previewActive
                            Layout.preferredHeight: 32; Layout.preferredWidth: rstLbl.implicitWidth + 22; radius: 16
                            color: Qt.rgba(1, 1, 1, 0.10)
                            Text { id: rstLbl; anchors.centerIn: parent; text: "Reset"; color: "#F7F6FC"; font.family: "Adwaita Sans"; font.pixelSize: 12; font.weight: Font.Medium }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    previewDebounce.stop();
                                    nlView.previewActive = false;
                                    nlView.runCmd("qdbus6 org.kde.KWin /org/kde/KWin/NightLight stopPreview");
                                }
                            }
                        }
                    }

                    PillSlider {
                        barHeight: 40
                        value: nlView.previewTemp
                        valueText: nlView.previewTemp + "K"
                        minValue: 2500
                        maxValue: 6500
                        fillColor: "#FFD7AE"
                        onValueChangedByUser: function(v) {
                            nlView.previewTemp = v;
                            nlView.previewActive = true;
                            nlView.queuedPreviewTemp = v;
                            previewDebounce.restart();
                        }
                    }
                }
            }

            // Brightness sliders
            Rectangle {
                visible: (nlView.screenBrightnessControl && nlView.screenBrightnessControl.isBrightnessAvailable) || (nlView.kbdBrightnessControl && nlView.kbdBrightnessControl.isBrightnessAvailable)
                Layout.fillWidth: true
                implicitHeight: brCol.implicitHeight + 28
                radius: 16
                color: Qt.rgba(1, 1, 1, 0.07)

                ColumnLayout {
                    id: brCol
                    anchors.fill: parent; anchors.margins: 14; spacing: 14

                    Repeater {
                        model: (nlView.screenBrightnessControl && nlView.screenBrightnessControl.isBrightnessAvailable) ? nlView.screenBrightnessControl.displays : 0
                        delegate: PillSlider {
                            readonly property int maxB: Math.max(1, Number(model.maxBrightness || 100))
                            readonly property int curPct: Math.round(Number(model.brightness || 0) * 100 / maxB)
                            barHeight: 40
                            fontSize: 13
                            iconSource: nlView.iconBase + "cc-sun.svg"
                            iconSourceDark: nlView.iconBase + "cc-sun-dark.svg"
                            label: model.label || model.displayName || "Display"
                            value: Math.max(5, curPct)
                            minValue: 5; maxValue: 100
                            onValueChangedByUser: function(v) {
                                nlView.screenBrightnessControl.setBrightness(model.displayName, Math.max(1, Math.round((v / 100.0) * maxB)));
                            }
                        }
                    }

                    Item {
                        id: kbdWrap
                        visible: nlView.kbdBrightnessControl && nlView.kbdBrightnessControl.isBrightnessAvailable
                        Layout.fillWidth: true
                        Layout.preferredHeight: kbdInner.implicitHeight
                        readonly property int kMax: (nlView.kbdBrightnessControl && nlView.kbdBrightnessControl.brightnessMax > 0) ? nlView.kbdBrightnessControl.brightnessMax : 100
                        readonly property int kCur: nlView.kbdBrightnessControl ? nlView.kbdBrightnessControl.brightness : 0
                        PillSlider {
                            id: kbdInner
                            anchors.left: parent.left; anchors.right: parent.right
                            barHeight: 40
                            fontSize: 13
                            label: "Keyboard backlight"
                            value: kbdWrap.kCur
                            valueText: Math.round(kbdWrap.kCur * 100 / kbdWrap.kMax) + "%"
                            minValue: 0; maxValue: kbdWrap.kMax
                            onValueChangedByUser: function(v) {
                                nlView.runCmd("qdbus6 org.kde.Solid.PowerManagement /org/kde/Solid/PowerManagement/Actions/KeyboardBrightnessControl setKeyboardBrightness " + v);
                            }
                        }
                    }
                }
            }
        }
    }

    Rectangle {
        Layout.fillWidth: true; Layout.preferredHeight: 42; radius: 21
        color: dsMa.containsMouse ? Qt.rgba(1, 1, 1, 0.125) : Qt.rgba(1, 1, 1, 0.08)
        Text { anchors.centerIn: parent; text: "Display settings"; color: "#F7F6FC"; font.family: "Adwaita Sans"; font.pixelSize: 13; font.weight: Font.Medium }
        MouseArea { id: dsMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: nlView.openSettings("nohup kcmshell6 kcm_kscreen >/dev/null 2>&1 &") }
    }
}
