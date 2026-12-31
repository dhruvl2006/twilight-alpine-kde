import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import Qt5Compat.GraphicalEffects

import org.kde.kirigami as Kirigami
import org.kde.kscreenlocker as ScreenLocker
import org.kde.breeze.components

FocusScope {
    id: sessionManager

    property alias passwordInputVisible: passwordFrame.visible
    readonly property alias mainPasswordBox: passwordBox
    property bool lockScreenUiVisible: false
    property alias showPassword: sessionManager.revealPassword
    property var userListModel: null
    property bool showUserList: true
    property string notificationMessage: ""
    property Item authenticationTypeItem: null

    property bool canSuspend: true
    property bool canHibernate: false
    property bool canSwitchUser: false
    property bool hasFingerprint: false
    property string fpStatus: "Touch fingerprint sensor"
    property int fpState: 0 // 0=ready, 1=error, 2=success

    function triggerFpShake() {
        fpShake.restart();
    }

    signal passwordResult(string password)
    signal sleepRequested()
    signal hibernateRequested()
    signal switchUserRequested()

    readonly property string userNameText: {
        if (userListModel && userListModel.count > 0) {
            var u = userListModel.get(0);
            if (u.realName && u.realName.length > 0) return u.realName;
            if (u.name && u.name.length > 0) return u.name;
        }
        return "User";
    }

    readonly property string userDisplayName: userNameText.charAt(0).toUpperCase() + userNameText.slice(1)

    readonly property string userInitials: {
        var parts = userDisplayName.trim().split(/\s+/);
        if (parts.length >= 2) return (parts[0][0] + parts[1][0]).toUpperCase();
        return userDisplayName.slice(0, 1).toUpperCase();
    }

    readonly property string userIconSource: {
        if (userListModel && userListModel.count > 0) {
            return userListModel.get(0).icon || "";
        }
        return "";
    }

    property bool revealPassword: false

    function startLogin() {
        const pw = passwordBox.text;
        unlockBtn.forceActiveFocus();
        sessionManager.revealPassword = false;
        passwordResult(pw);
    }

    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(parent.height * 0.37)
        spacing: 18
        width: 340

        // Minimal circular avatar with soft lavender hairline ring
        Item {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 96
            height: 96

            Rectangle {
                anchors.fill: parent
                radius: 48
                color: Qt.rgba(0.11, 0.085, 0.19, 0.86)
                border.width: 1.5
                border.color: Qt.rgba(0.81, 0.63, 1.0, 0.56)

                Text {
                    anchors.centerIn: parent
                    visible: avatarImg.status !== Image.Ready
                    text: sessionManager.userInitials
                    color: "#F3EFFE"
                    font.family: "Adwaita Sans"
                    font.pixelSize: 28
                    font.weight: Font.Light
                    font.letterSpacing: 1
                }

                Image {
                    id: avatarImg
                    anchors.fill: parent
                    anchors.margins: 3
                    source: sessionManager.userIconSource
                    visible: source !== ""
                    fillMode: Image.PreserveAspectCrop
                    smooth: true
                    layer.enabled: visible
                    layer.effect: OpacityMask {
                        maskSource: Rectangle {
                            width: avatarImg.width
                            height: avatarImg.height
                            radius: width / 2
                        }
                    }
                }
            }
        }

        // Clean user name
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: sessionManager.userDisplayName
            color: "#F8F6FF"
            font.family: "Adwaita Sans"
            font.pixelSize: 20
            font.weight: Font.Medium
            font.letterSpacing: 0.6
            style: Text.Raised
            styleColor: Qt.rgba(0.02, 0.01, 0.06, 0.65)
        }

        // Optional authenticator selector (when fingerprint/smartcard also exists)
        Item {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: sessionManager.authenticationTypeItem !== null && sessionManager.authenticationTypeItem.visible
            width: parent.width
            height: visible && sessionManager.authenticationTypeItem ? sessionManager.authenticationTypeItem.implicitHeight : 0
            children: sessionManager.authenticationTypeItem ? [sessionManager.authenticationTypeItem] : []
        }

        // Flat obsidian glass password field with integrated circular submit button
        Rectangle {
            id: passwordFrame
            anchors.horizontalCenter: parent.horizontalCenter
            width: 316
            height: 48
            radius: 24
            color: Qt.rgba(0.067, 0.059, 0.118, 0.88)
            border.width: 1
            border.color: passwordBox.activeFocus ? Qt.rgba(0.80, 0.60, 1.0, 0.86) : Qt.rgba(0.80, 0.60, 1.0, 0.36)
            Behavior on border.color { ColorAnimation { duration: 150 } }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 20
                anchors.rightMargin: 6
                spacing: 8

                QQC2.TextField {
                    id: passwordBox
                    Layout.fillWidth: true
                    echoMode: sessionManager.revealPassword ? TextInput.Normal : TextInput.Password
                    text: PasswordSync.password
                    placeholderText: "Password"
                    placeholderTextColor: Qt.rgba(0.76, 0.72, 0.88, 0.62)
                    color: "#FFFFFF"
                    font.family: "Adwaita Sans"
                    font.pixelSize: 15
                    background: null
                    focus: true
                    cursorVisible: sessionManager.lockScreenUiVisible
                    selectionColor: Qt.rgba(0.73, 0.51, 1.0, 0.40)

                    onAccepted: {
                        if (sessionManager.lockScreenUiVisible) {
                            sessionManager.startLogin();
                        }
                    }

                    Connections {
                        target: root
                        function onClearPassword() {
                            passwordBox.forceActiveFocus();
                            passwordBox.text = "";
                            passwordBox.text = Qt.binding(() => PasswordSync.password);
                        }
                        function onNotificationRepeated() {
                            notifShake.start();
                        }
                    }
                }

                Binding {
                    target: PasswordSync
                    property: "password"
                    value: passwordBox.text
                }

                // Minimal password visibility toggle
                Item {
                    Layout.preferredWidth: 26
                    Layout.preferredHeight: 26
                    visible: passwordBox.text.length > 0

                    Text {
                        anchors.centerIn: parent
                        text: sessionManager.revealPassword ? "Hide" : "Show"
                        color: eyeMa.containsMouse ? "#FFFFFF" : Qt.rgba(0.78, 0.74, 0.90, 0.72)
                        font.family: "Adwaita Sans"
                        font.pixelSize: 11
                    }

                    MouseArea {
                        id: eyeMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: sessionManager.revealPassword = !sessionManager.revealPassword
                    }
                }

                // Integrated circular arrow unlock button
                Rectangle {
                    id: unlockBtn
                    Layout.preferredWidth: 36
                    Layout.preferredHeight: 36
                    radius: 18
                    color: unlockMa.containsMouse ? "#C9A1FF" : (passwordBox.text.length > 0 ? "#B384F5" : Qt.rgba(0.84, 0.76, 1.0, 0.16))
                    Behavior on color { ColorAnimation { duration: 140 } }

                    Text {
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: -1
                        text: "→"
                        color: (unlockMa.containsMouse || passwordBox.text.length > 0) ? "#100D1B" : "#ECE8F9"
                        font.family: "Adwaita Sans"
                        font.pixelSize: 17
                        font.weight: Font.Medium
                    }

                    MouseArea {
                        id: unlockMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: sessionManager.startLogin()
                    }

                    Keys.onEnterPressed: sessionManager.startLogin()
                    Keys.onReturnPressed: sessionManager.startLogin()
                }
            }
        }

        // Clean error / Caps Lock message
        Text {
            id: notifLabel
            anchors.horizontalCenter: parent.horizontalCenter
            width: 316
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: sessionManager.notificationMessage
            visible: text.length > 0
            color: text.indexOf("Incorrect") >= 0 ? "#F48C7A" : "#CFA0FF"
            font.family: "Adwaita Sans"
            font.pixelSize: 13
            font.weight: Font.Medium

            SequentialAnimation {
                id: notifShake
                PropertyAnimation { target: notifLabel; property: "scale"; from: 1.0; to: 1.06; duration: 90 }
                PropertyAnimation { target: notifLabel; property: "scale"; from: 1.06; to: 1.0; duration: 90 }
            }
        }

        // Minimal animated fingerprint status pill (only visible when sensor is active)
        Row {
            id: fpRow
            visible: sessionManager.hasFingerprint
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 10
            transform: Translate { id: fpTranslate; x: 0 }

            SequentialAnimation {
                id: fpShake
                NumberAnimation { target: fpTranslate; property: "x"; from: 0; to: -7; duration: 55 }
                NumberAnimation { target: fpTranslate; property: "x"; from: -7; to: 7; duration: 85 }
                NumberAnimation { target: fpTranslate; property: "x"; from: 7; to: -4; duration: 75 }
                NumberAnimation { target: fpTranslate; property: "x"; from: -4; to: 0; duration: 60 }
            }

            Item {
                width: 32
                height: 32
                anchors.verticalCenter: parent.verticalCenter

                Rectangle {
                    anchors.fill: parent
                    radius: 16
                    color: sessionManager.fpState === 1 ? Qt.rgba(0.957, 0.549, 0.478, 0.16)
                         : (sessionManager.fpState === 2 ? Qt.rgba(0.361, 0.878, 0.643, 0.18) : Qt.rgba(0.81, 0.63, 1.0, 0.10))
                    border.width: 1
                    border.color: sessionManager.fpState === 1 ? "#F48C7A"
                                : (sessionManager.fpState === 2 ? "#5CE0A4" : "#CFA0FF")
                    opacity: 0.72

                    SequentialAnimation on opacity {
                        running: sessionManager.hasFingerprint && sessionManager.lockScreenUiVisible && sessionManager.fpState === 0
                        loops: Animation.Infinite
                        NumberAnimation { from: 0.36; to: 0.90; duration: 1200; easing.type: Easing.InOutSine }
                        NumberAnimation { from: 0.90; to: 0.36; duration: 1200; easing.type: Easing.InOutSine }
                    }
                }

                Image {
                    anchors.centerIn: parent
                    source: Qt.resolvedUrl("fingerprint.svg")
                    width: 18
                    height: 18
                    sourceSize.width: 36
                    sourceSize.height: 36
                    smooth: true
                    opacity: sessionManager.fpState === 1 ? 0.92 : 1.0
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: sessionManager.fpStatus
                color: sessionManager.fpState === 1 ? "#F48C7A"
                     : (sessionManager.fpState === 2 ? "#5CE0A4" : Qt.rgba(0.88, 0.84, 0.97, 0.86))
                font.family: "Adwaita Sans"
                font.pixelSize: 13
                font.weight: sessionManager.fpState === 0 ? Font.Normal : Font.Medium
                Behavior on color { ColorAnimation { duration: 150 } }
            }
        }

        // Minimal icon-circle action buttons (Sleep / Hibernate / Switch User)
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            topPadding: 8
            spacing: 28

            component LockAction: Column {
                property string glyph: ""
                property string label: ""
                signal triggered()
                spacing: 6

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 40; height: 40; radius: 20
                    color: laMa.containsMouse ? Qt.rgba(0.80, 0.62, 1.0, 0.22) : Qt.rgba(0.08, 0.07, 0.14, 0.62)
                    border.width: 1
                    border.color: laMa.containsMouse ? "#CFA0FF" : Qt.rgba(0.92, 0.89, 1.0, 0.18)
                    Behavior on color { ColorAnimation { duration: 140 } }
                    Behavior on border.color { ColorAnimation { duration: 140 } }

                    Kirigami.Icon {
                        anchors.centerIn: parent
                        source: glyph
                        width: 18; height: 18
                        color: laMa.containsMouse ? "#FFFFFF" : "#EAE6F8"
                    }

                    MouseArea {
                        id: laMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: triggered()
                    }
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: label
                    color: laMa.containsMouse ? "#FFFFFF" : Qt.rgba(0.88, 0.85, 0.96, 0.78)
                    font.family: "Adwaita Sans"
                    font.pixelSize: 11
                    font.weight: Font.Medium
                }
            }

            LockAction {
                visible: sessionManager.canSuspend
                glyph: "system-suspend-symbolic"
                label: "Sleep"
                onTriggered: sessionManager.sleepRequested()
            }

            LockAction {
                visible: sessionManager.canHibernate
                glyph: "system-suspend-hibernate-symbolic"
                label: "Hibernate"
                onTriggered: sessionManager.hibernateRequested()
            }

            LockAction {
                visible: sessionManager.canSwitchUser
                glyph: "system-switch-user-symbolic"
                label: "Switch User"
                onTriggered: sessionManager.switchUserRequested()
            }
        }
    }
}
