import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Qt5Compat.GraphicalEffects
import SddmComponents 2.0

Rectangle {
    id: root
    width: 1920
    height: 1200
    color: "#0C0A15"

    property string timeStr: Qt.formatDateTime(new Date(), "HH:mm")
    property string dateStr: Qt.formatDateTime(new Date(), "dddd  ·  MMMM d").toUpperCase()
    property string greetingStr: {
        var h = new Date().getHours();
        if (h >= 5 && h < 12) return "Good morning";
        if (h >= 12 && h < 17) return "Good afternoon";
        if (h >= 17 && h < 22) return "Good evening";
        return "Quiet hours";
    }
    property int sessionIndex: sessionModel.lastIndex >= 0 ? sessionModel.lastIndex : 0
    property int userIndex: userModel.lastIndex >= 0 ? userModel.lastIndex : 0
    property string errorText: ""
    property bool revealPw: false

    readonly property string activeUserName: {
        if (userModel.count > 0 && userIndex >= 0 && userIndex < userModel.count) {
            var idx = userModel.index(userIndex, 0);
            var rn = userModel.data(idx, Qt.UserRole + 2);
            var n = userModel.data(idx, Qt.UserRole + 1);
            if (rn && String(rn).length > 0) return String(rn);
            if (n && String(n).length > 0) return String(n);
        }
        return "User";
    }

    readonly property string loginUsername: {
        if (userModel.count > 0 && userIndex >= 0 && userIndex < userModel.count) {
            var idx = userModel.index(userIndex, 0);
            return String(userModel.data(idx, Qt.UserRole + 1) || "");
        }
        return "user";
    }

    readonly property string avatarInitial: {
        var clean = activeUserName.trim();
        var parts = clean.split(/\s+/);
        if (parts.length >= 2) return (parts[0][0] + parts[1][0]).toUpperCase();
        return clean.slice(0, 1).toUpperCase() || "U";
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: {
            var now = new Date();
            root.timeStr = Qt.formatDateTime(now, "HH:mm");
            root.dateStr = Qt.formatDateTime(now, "dddd  ·  MMMM d").toUpperCase();
        }
    }

    Connections {
        target: sddm
        function onLoginFailed() {
            root.errorText = "Incorrect password";
            pwField.text = "";
            pwField.forceActiveFocus();
            errShake.restart();
        }
        function onLoginSucceeded() {
            root.errorText = "";
        }
    }

    function attemptLogin() {
        root.errorText = "";
        sddm.login(root.loginUsername, pwField.text, root.sessionIndex);
    }

    Image {
        id: wallImg
        anchors.fill: parent
        source: config.background || "background.png"
        fillMode: Image.PreserveAspectCrop
        smooth: true
    }

    FastBlur {
        anchors.fill: parent
        source: wallImg
        radius: 36
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0.038, 0.032, 0.075, 0.52)
    }

    // Centerpiece serif clock
    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(parent.height * 0.12)
        spacing: 2

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.dateStr
            color: Qt.rgba(0.96, 0.95, 1.0, 0.92)
            font.family: "Adwaita Sans"
            font.pixelSize: 13
            font.weight: Font.DemiBold
            font.letterSpacing: 4
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.timeStr
            color: "#F9F7FE"
            font.family: "Noto Serif Display"
            font.pixelSize: 96
            font.weight: Font.Light
            font.letterSpacing: 2
            renderType: Text.NativeRendering
        }
    }

    // Auth block
    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(parent.height * 0.37)
        spacing: 18
        width: 340

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 96
            height: 96
            radius: 48
            color: Qt.rgba(0.11, 0.085, 0.19, 0.86)
            border.width: 1.5
            border.color: Qt.rgba(0.81, 0.63, 1.0, 0.56)

            Text {
                anchors.centerIn: parent
                text: root.avatarInitial
                color: "#F3EFFE"
                font.family: "Adwaita Sans"
                font.pixelSize: 28
                font.weight: Font.Light
            }
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.activeUserName.charAt(0).toUpperCase() + root.activeUserName.slice(1)
            color: "#F8F6FF"
            font.family: "Adwaita Sans"
            font.pixelSize: 20
            font.weight: Font.Medium
        }

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 316
            height: 48
            radius: 24
            color: Qt.rgba(0.067, 0.059, 0.118, 0.88)
            border.width: 1
            border.color: pwField.activeFocus ? Qt.rgba(0.80, 0.60, 1.0, 0.86) : Qt.rgba(0.80, 0.60, 1.0, 0.36)
            Behavior on border.color { ColorAnimation { duration: 150 } }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 20
                anchors.rightMargin: 6
                spacing: 8

                TextField {
                    id: pwField
                    Layout.fillWidth: true
                    echoMode: root.revealPw ? TextInput.Normal : TextInput.Password
                    placeholderText: "Password"
                    placeholderTextColor: Qt.rgba(0.76, 0.72, 0.88, 0.62)
                    color: "#FFFFFF"
                    font.family: "Adwaita Sans"
                    font.pixelSize: 15
                    background: null
                    focus: true
                    onAccepted: root.attemptLogin()
                }

                Item {
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 26
                    visible: pwField.text.length > 0
                    Text {
                        anchors.centerIn: parent
                        text: root.revealPw ? "Hide" : "Show"
                        color: eyeMa.containsMouse ? "#FFFFFF" : Qt.rgba(0.78, 0.74, 0.90, 0.72)
                        font.family: "Adwaita Sans"
                        font.pixelSize: 11
                    }
                    MouseArea { id: eyeMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.revealPw = !root.revealPw }
                }

                Rectangle {
                    Layout.preferredWidth: 36
                    Layout.preferredHeight: 36
                    radius: 18
                    color: goMa.containsMouse ? "#C9A1FF" : (pwField.text.length > 0 ? "#B384F5" : Qt.rgba(0.84, 0.76, 1.0, 0.16))
                    Behavior on color { ColorAnimation { duration: 140 } }
                    Text {
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: -1
                        text: "→"
                        color: (goMa.containsMouse || pwField.text.length > 0) ? "#100D1B" : "#ECE8F9"
                        font.family: "Adwaita Sans"
                        font.pixelSize: 17
                    }
                    MouseArea { id: goMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.attemptLogin() }
                }
            }
        }

        Text {
            id: errLbl
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.errorText
            visible: text.length > 0
            color: "#F48C7A"
            font.family: "Adwaita Sans"
            font.pixelSize: 13
            font.weight: Font.Medium
            transform: Translate { id: errTx; x: 0 }
            SequentialAnimation {
                id: errShake
                NumberAnimation { target: errTx; property: "x"; from: 0; to: -7; duration: 55 }
                NumberAnimation { target: errTx; property: "x"; from: -7; to: 7; duration: 85 }
                NumberAnimation { target: errTx; property: "x"; from: 7; to: 0; duration: 60 }
            }
        }

        // Action circles: Sleep / Reboot / Shutdown
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            topPadding: 8
            spacing: 28

            component PwrBtn: Column {
                property string glyph: ""
                property string label: ""
                signal triggered()
                spacing: 6

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 40; height: 40; radius: 20
                    color: pbMa.containsMouse ? Qt.rgba(0.80, 0.62, 1.0, 0.22) : Qt.rgba(0.08, 0.07, 0.14, 0.62)
                    border.width: 1
                    border.color: pbMa.containsMouse ? "#CFA0FF" : Qt.rgba(0.92, 0.89, 1.0, 0.18)
                    Text { anchors.centerIn: parent; text: glyph; color: "#F2F0FA"; font.family: "Adwaita Sans"; font.pixelSize: 15 }
                    MouseArea { id: pbMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: triggered() }
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: label
                    color: pbMa.containsMouse ? "#FFFFFF" : Qt.rgba(0.88, 0.85, 0.96, 0.78)
                    font.family: "Adwaita Sans"
                    font.pixelSize: 11
                    font.weight: Font.Medium
                }
            }

            PwrBtn { glyph: "☾"; label: "Sleep"; visible: sddm.canSuspend; onTriggered: sddm.suspend() }
            PwrBtn { glyph: "↻"; label: "Restart"; visible: sddm.canReboot; onTriggered: sddm.reboot() }
            PwrBtn { glyph: "⏻"; label: "Power"; visible: sddm.canPowerOff; onTriggered: sddm.powerOff() }
        }
    }

    // Minimal session cycler at bottom-left
    Text {
        anchors.left: parent.left
        anchors.leftMargin: 32
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 26
        visible: sessionModel.count > 0
        text: {
            if (sessionModel.count <= 0) return "";
            var idx = sessionModel.index(root.sessionIndex, 0);
            return String(sessionModel.data(idx, Qt.UserRole + 4) || "Plasma (Wayland)");
        }
        color: sessMa.containsMouse ? "#FFFFFF" : Qt.rgba(0.88, 0.85, 0.96, 0.70)
        font.family: "Adwaita Sans"
        font.pixelSize: 12
        font.weight: Font.Medium
        MouseArea {
            id: sessMa
            anchors.fill: parent
            anchors.margins: -6
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.sessionIndex = (root.sessionIndex + 1) % sessionModel.count
        }
    }

    Component.onCompleted: pwField.forceActiveFocus()
}
