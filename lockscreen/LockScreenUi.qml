pragma ComponentBehavior: Bound

import QtQml
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects

import org.kde.plasma.components as PlasmaComponents3
import org.kde.plasma.private.accessibility
import org.kde.plasma.workspace.components as PW
import org.kde.plasma.workspace.keyboardlayout as Keyboards
import org.kde.plasma.private.keyboardindicator as KeyboardIndicator
import org.kde.plasma.private.battery
import org.kde.kirigami as Kirigami
import org.kde.kscreenlocker as ScreenLocker
import org.kde.ki18n
import org.kde.plasma.private.sessions
import org.kde.breeze.components

Item {
    id: lockScreenUi

    readonly property bool softwareRendering: GraphicsInfo.api === GraphicsInfo.Software
    property bool expectingPrompt: false
    property bool showPrompt: false
    property string pendingPassword
    readonly property bool hasFingerprint: (authenticator.authenticatorTypes & ScreenLocker.Authenticator.Fingerprint) !== 0
    property string fpStatus: "Touch fingerprint sensor"
    property int fpState: 0 // 0=idle/ready, 1=error, 2=success

    property string timeStr: Qt.formatDateTime(new Date(), "HH:mm")
    property string dateStr: Qt.formatDateTime(new Date(), "dddd  ·  MMMM d").toUpperCase()
    property string greetingStr: "Good afternoon"

    function refreshClock() {
        var now = new Date();
        lockScreenUi.timeStr = Qt.formatDateTime(now, "HH:mm");
        lockScreenUi.dateStr = Qt.formatDateTime(now, "dddd  ·  MMMM d").toUpperCase();
        var h = now.getHours();
        if (h >= 5 && h < 12) lockScreenUi.greetingStr = "Good morning";
        else if (h >= 12 && h < 17) lockScreenUi.greetingStr = "Good afternoon";
        else if (h >= 17 && h < 22) lockScreenUi.greetingStr = "Good evening";
        else lockScreenUi.greetingStr = "Quiet hours";
    }

    function handleMessage(msg) {
        if (!msg) {
            return;
        }
        if (!root.notification) {
            root.notification += msg;
        } else if (root.notification.includes(msg)) {
            root.notificationRepeated();
        } else {
            root.notification += "\n" + msg;
        }
        lockScreenRoot.uiVisible = true;
    }

    Component.onCompleted: refreshClock()

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: lockScreenUi.refreshClock()
    }

    Timer {
        id: fpResetTimer
        interval: 2800
        onTriggered: {
            if (lockScreenUi.fpState !== 2) {
                lockScreenUi.fpState = 0;
                lockScreenUi.fpStatus = "Touch fingerprint sensor";
            }
        }
    }

    Kirigami.Theme.inherit: false
    Kirigami.Theme.colorSet: Kirigami.Theme.Complementary

    BatteryControlModel {
        id: batteryControl
    }

    SessionManagement {
        id: sessionManagement
    }

    AccessibilityStatus {
        id: accessibilityStatus
    }

    KeyboardIndicator.KeyState {
        id: capsLockState
        key: Qt.Key_CapsLock
    }

    Connections {
        target: authenticator
        function onFailed(kind) {
            if (kind != 0) {
                if (kind & ScreenLocker.Authenticator.Fingerprint) {
                    lockScreenUi.fpState = 1;
                    lockScreenUi.fpStatus = "Try again or use password";
                    fpResetTimer.restart();
                    mainBlock.triggerFpShake();
                }
                return;
            }
            const msg = i18ndc("plasma_shell_org.kde.plasma.desktop", "@info:status", "Incorrect password");
            lockScreenUi.handleMessage(msg);
            root.clearPassword();
            authenticator.startAuthenticating();
            notificationRemoveTimer.restart();
            rejectPasswordAnimation.start();
        }

        function onSucceeded() {
            lockScreenUi.fpState = 2;
            lockScreenUi.fpStatus = "Unlocked";
            authenticator.stopAuthenticating();
            if (!lockScreenUi.expectingPrompt || authenticator.hadPrompt) {
                Qt.quit();
            } else {
                mainStack.replace(null, Qt.resolvedUrl("NoPasswordUnlock.qml"),
                    { userListModel: users },
                    StackView.Immediate
                );
                mainStack.forceActiveFocus();
            }
        }

        function onNoninteractiveInfo(what, auth) {
            if (what & ScreenLocker.Authenticator.Fingerprint) {
                if (auth && auth.infoMessage) {
                    lockScreenUi.fpState = 0;
                    lockScreenUi.fpStatus = auth.infoMessage;
                    fpResetTimer.restart();
                }
            }
        }

        function onNoninteractiveError(what, auth) {
            if (what & ScreenLocker.Authenticator.Fingerprint) {
                lockScreenUi.fpState = 1;
                lockScreenUi.fpStatus = (auth && auth.errorMessage) ? auth.errorMessage : "Fingerprint not recognized";
                fpResetTimer.restart();
                mainBlock.triggerFpShake();
            }
        }

        function onInfoMessageChanged() {
            lockScreenUi.handleMessage(authenticator.infoMessage);
        }

        function onErrorMessageChanged() {
            lockScreenUi.handleMessage(authenticator.errorMessage);
        }

        function onPromptChanged() {
            lockScreenUi.handleMessage(authenticator.prompt);
        }

        function onPromptForSecretChanged() {
            mainBlock.showPassword = false;
            mainBlock.mainPasswordBox.forceActiveFocus();
            if (lockScreenUi.showPrompt) {
                lockScreenUi.handleMessage(authenticator.promptForSecret);
            }
        }

        function onInPasswordDelayChanged() {
            if (!authenticator.inPasswordDelay && lockScreenUi.pendingPassword.length > 0) {
                authenticator.respond(lockScreenUi.pendingPassword);
                lockScreenUi.pendingPassword = "";
                mainBlock.enabled = true;
            }
        }
    }

    Connections {
        target: sessionManagement
        function onAboutToSuspend() {
            root.clearPassword();
        }
    }

    RejectPasswordAnimation {
        id: rejectPasswordAnimation
        target: mainBlock
    }

    MouseArea {
        id: lockScreenRoot

        property bool uiVisible: false
        property bool seenPositionChange: false
        property bool blockUI: containsMouse && (mainStack.depth > 1 || mainBlock.mainPasswordBox.text.length > 0 || Keyboards.KWinVirtualKeyboard.visible)

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: uiVisible ? Qt.ArrowCursor : Qt.BlankCursor
        drag.filterChildren: true
        onPressed: uiVisible = true
        onPositionChanged: {
            if (seenPositionChange) {
                uiVisible = true;
            }
            seenPositionChange = true;
        }
        onUiVisibleChanged: {
            if (uiVisible && Window.window) {
                Window.window.requestActivate();
            }
            if (blockUI) {
                fadeoutTimer.running = false;
            } else if (uiVisible) {
                fadeoutTimer.restart();
            }
            if (uiVisible) {
                authenticator.startAuthenticating();
                mainBlock.mainPasswordBox.forceActiveFocus();
            } else {
                authenticator.stopAuthenticating();
            }
        }

        onBlockUIChanged: {
            if (blockUI) {
                fadeoutTimer.running = false;
                uiVisible = true;
            } else {
                fadeoutTimer.restart();
            }
        }

        Timer {
            interval: 1000
            running: !authenticator.unlocked && parent.uiVisible
            repeat: true
            onTriggered: authenticator.startAuthenticating()
        }

        ScreenLocker.ActiveScreenMonitor {
            id: activeScreenMonitor
            lockscreenState: ScreenLocker.LockscreenState
            window: lockScreenRoot.Window.window
            onActiveChanged: {
                if (!active) {
                    lockScreenRoot.uiVisible = false;
                }
            }
        }

        Keys.onEscapePressed: {
            if (uiVisible) {
                uiVisible = false;
                if (Keyboards.KWinVirtualKeyboard.visible) {
                    Keyboards.KWinVirtualKeyboard.active = false;
                }
                root.clearPassword();
            }
        }

        Keys.onPressed: event => {
            uiVisible = true;
            event.accepted = false;
        }

        Timer {
            id: fadeoutTimer
            interval: 12000
            onTriggered: {
                if (!lockScreenRoot.blockUI) {
                    mainBlock.showPassword = false;
                    lockScreenRoot.uiVisible = false;
                }
            }
        }

        Timer {
            id: notificationRemoveTimer
            interval: 3500
            onTriggered: root.notification = ""
        }

        PropertyAnimation {
            id: launchAnimation
            target: lockScreenRoot
            property: "opacity"
            from: 0
            to: 1
            duration: 420
            easing.type: Easing.OutCubic
        }

        Component.onCompleted: launchAnimation.start()

        // Smooth frosted twilight blur over the live wallpaper
        FastBlur {
            id: wallBlur
            anchors.fill: parent
            radius: lockScreenRoot.uiVisible ? 38 : 0
            visible: !lockScreenUi.softwareRendering
            Component.onCompleted: source = wallpaper
            Behavior on radius { NumberAnimation { duration: 360; easing.type: Easing.OutCubic } }
        }

        // Subtle obsidian twilight veil (light when idle, calm frosted glass when unlocking)
        Rectangle {
            anchors.fill: parent
            color: lockScreenRoot.uiVisible ? Qt.rgba(0.038, 0.032, 0.075, 0.54) : Qt.rgba(0.038, 0.032, 0.075, 0.06)
            Behavior on color { ColorAnimation { duration: 360; easing.type: Easing.OutCubic } }
        }

        // Hero Serif Clock (mirrors the home screen seamlessly)
        Column {
            id: heroClock
            anchors.horizontalCenter: parent.horizontalCenter
            y: lockScreenRoot.uiVisible ? Math.round(parent.height * 0.11) : Math.round(parent.height * 0.16)
            scale: lockScreenRoot.uiVisible ? 0.64 : 1.0
            transformOrigin: Item.Top
            spacing: 4
            opacity: config.alwaysShowClock ? 1.0 : (lockScreenRoot.uiVisible ? 1.0 : 0.0)
            Behavior on y { NumberAnimation { duration: 380; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: 380; easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: 280 } }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: lockScreenUi.dateStr
                color: Qt.rgba(0.96, 0.95, 1.0, 0.94)
                font.family: "Adwaita Sans"
                font.pixelSize: 15
                font.weight: Font.DemiBold
                font.letterSpacing: 4.5
                style: Text.Raised
                styleColor: Qt.rgba(0.02, 0.01, 0.06, 0.65)
            }

            Item {
                anchors.horizontalCenter: parent.horizontalCenter
                width: clockMain.implicitWidth
                height: clockMain.implicitHeight

                Text {
                    x: 0
                    y: 3
                    text: lockScreenUi.timeStr
                    color: Qt.rgba(0.02, 0.01, 0.06, 0.30)
                    font.family: "Noto Serif Display"
                    font.pixelSize: 140
                    font.weight: Font.Light
                    font.letterSpacing: 2
                    renderType: Text.NativeRendering
                }

                Text {
                    id: clockMain
                    text: lockScreenUi.timeStr
                    color: "#F9F7FE"
                    font.family: "Noto Serif Display"
                    font.pixelSize: 140
                    font.weight: Font.Light
                    font.letterSpacing: 2
                    renderType: Text.NativeRendering
                }
            }
        }

        // Calm idle greeting beneath clock (fades away cleanly when unlock prompt opens)
        Column {
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round(parent.height * 0.16) + heroClock.height + 16
            spacing: 10
            opacity: lockScreenRoot.uiVisible ? 0.0 : 1.0
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: lockScreenUi.greetingStr
                color: "#FFFFFF"
                font.family: "Adwaita Sans"
                font.pixelSize: 23
                font.weight: Font.Normal
                font.letterSpacing: 1.4
                style: Text.Raised
                styleColor: Qt.rgba(0.02, 0.01, 0.06, 0.62)
            }

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 44
                height: 1
                color: Qt.rgba(0.84, 0.72, 1.0, 0.76)
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "build quietly, ship cleanly"
                color: Qt.rgba(0.95, 0.93, 1.0, 0.90)
                font.family: "Adwaita Sans"
                font.pixelSize: 13
                font.weight: Font.Medium
                font.letterSpacing: 2.2
                style: Text.Raised
                styleColor: Qt.rgba(0.02, 0.01, 0.06, 0.62)
            }
        }

        // Subtle fingerprint badge or unlock hint when idle
        Column {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 32
            spacing: 10
            opacity: lockScreenRoot.uiVisible ? 0.0 : 1.0
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: 220 } }

            Item {
                visible: lockScreenUi.hasFingerprint
                anchors.horizontalCenter: parent.horizontalCenter
                width: 48
                height: 48

                Rectangle {
                    anchors.centerIn: parent
                    width: 48
                    height: 48
                    radius: 24
                    color: Qt.rgba(0.08, 0.06, 0.14, 0.36)
                    border.width: 1
                    border.color: "#CFA0FF"
                    opacity: 0.42

                    SequentialAnimation on opacity {
                        running: !lockScreenRoot.uiVisible && lockScreenUi.hasFingerprint && activeScreenMonitor.active
                        loops: Animation.Infinite
                        NumberAnimation { from: 0.30; to: 0.78; duration: 1300; easing.type: Easing.InOutSine }
                        NumberAnimation { from: 0.78; to: 0.30; duration: 1300; easing.type: Easing.InOutSine }
                    }
                }

                Image {
                    anchors.centerIn: parent
                    source: Qt.resolvedUrl("fingerprint.svg")
                    width: 24
                    height: 24
                    sourceSize.width: 48
                    sourceSize.height: 48
                    smooth: true
                    opacity: 0.90
                }
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: lockScreenUi.hasFingerprint ? "Touch sensor or press any key" : "Press any key to unlock"
                color: Qt.rgba(0.93, 0.91, 0.99, 0.72)
                font.family: "Adwaita Sans"
                font.pixelSize: 12
                font.weight: Font.Normal
                font.letterSpacing: 2.0
                style: Text.Raised
                styleColor: Qt.rgba(0.02, 0.01, 0.06, 0.72)
            }
        }

        ListModel {
            id: users

            Component.onCompleted: {
                users.append({
                    name: kscreenlocker_userName,
                    realName: kscreenlocker_userName,
                    icon: kscreenlocker_userImage !== ""
                          ? "file://" + kscreenlocker_userImage.split("/").map(encodeURIComponent).join("/")
                          : "",
                });
            }
        }

        // Main Auth Stack (fades + glides slightly up when active)
        StackView {
            id: mainStack
            anchors.fill: parent
            focus: true
            opacity: lockScreenRoot.uiVisible ? 1.0 : 0.0
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }

            initialItem: MainBlock {
                id: mainBlock
                lockScreenUiVisible: lockScreenRoot.uiVisible
                userListModel: users
                showUserList: true

                StackView.onStatusChanged: {
                    if (StackView.status === StackView.Activating) {
                        mainPasswordBox.clear();
                        mainPasswordBox.focus = true;
                        root.notification = "";
                    }
                }

                authenticationTypeItem: RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 8
                    visible: authenticationTypeRepeater.count > 1

                    Repeater {
                        id: authenticationTypeRepeater
                        model: ScreenLocker.AuthenticatorModel

                        delegate: PlasmaComponents3.Button {
                            required property int type
                            required property string iconName
                            required property bool passwordField
                            required property bool expectingPrompt
                            required property string tooltip
                            required property bool showPrompt
                            required property bool functional

                            onFunctionalChanged: {
                                if (functional) return;
                                root.notification = "";
                                mainBlock.passwordInputVisible = false;
                                lockScreenUi.handleMessage("Authentication method unavailable.");
                            }

                            enabled: functional
                            icon.name: iconName
                            icon.color: functional ? undefined : Kirigami.Theme.negativeTextColor
                            checked: authenticator.authenticator === type
                            onClicked: {
                                authenticator.authenticator = type;
                                root.notification = "";
                                mainBlock.passwordInputVisible = passwordField;
                                lockScreenUi.expectingPrompt = expectingPrompt;
                                lockScreenUi.showPrompt = showPrompt;
                            }

                            PlasmaComponents3.ToolTip.text: tooltip
                            PlasmaComponents3.ToolTip.delay: Kirigami.Units.toolTipDelay
                            PlasmaComponents3.ToolTip.visible: hovered

                            Component.onCompleted: {
                                if (checked) clicked();
                            }
                        }
                    }
                }

                notificationMessage: {
                    const parts = [];
                    if (capsLockState.locked) {
                        parts.push("Caps Lock is on");
                    }
                    if (accessibilityStatus.slowKeysEnabled) {
                        parts.push("Slow Keys are enabled");
                    }
                    if (root.notification) {
                        parts.push(root.notification);
                    }
                    return parts.join(" · ");
                }

                onPasswordResult: password => {
                    if (authenticator.inPasswordDelay) {
                        lockScreenUi.pendingPassword = password;
                        mainBlock.enabled = false;
                    } else {
                        authenticator.respond(password);
                    }
                }

                onSleepRequested: sessionManagement.suspend()
                onHibernateRequested: sessionManagement.hibernate()
                onSwitchUserRequested: sessionManagement.switchUser()
                canSuspend: sessionManagement.canSuspend
                canHibernate: sessionManagement.canHibernate
                canSwitchUser: sessionManagement.canSwitchUser
                hasFingerprint: lockScreenUi.hasFingerprint
                fpStatus: lockScreenUi.fpStatus
                fpState: lockScreenUi.fpState
            }
        }

        // Ambient Album-Art Media Deck at bottom-left (mirrors Control Centre & desktop widget)
        Loader {
            anchors.left: parent.left
            anchors.leftMargin: 36
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 26
            width: 348
            height: item ? item.implicitHeight : 0
            active: config.showMediaControls
            source: "MediaControls.qml"
            opacity: lockScreenRoot.uiVisible ? 0.98 : 0.92
            Behavior on opacity { NumberAnimation { duration: 220 } }
        }

        Loader {
            z: 2
            active: root.viewVisible
            source: "LockOsd.qml"
            anchors {
                horizontalCenter: parent.horizontalCenter
                bottom: parent.bottom
                bottomMargin: 72
            }
        }

        // Minimal Bottom Bar (keyboard controls + slim outline battery tucked cleanly on bottom-right)
        Item {
            id: footer
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 64

            RowLayout {
                anchors.right: batRow.left
                anchors.rightMargin: 18
                anchors.verticalCenter: batRow.verticalCenter
                spacing: 8
                opacity: lockScreenRoot.uiVisible ? 0.86 : 0.0
                visible: opacity > 0.01 && (virtualKeyboardButton.visible || keyboardButton.visible)
                Behavior on opacity { NumberAnimation { duration: 220 } }

                PlasmaComponents3.ToolButton {
                    id: virtualKeyboardButton
                    focusPolicy: Qt.TabFocus
                    display: AbstractButton.IconOnly
                    icon.name: Keyboards.KWinVirtualKeyboard.visible ? "input-keyboard-virtual-on" : "input-keyboard-virtual-off"
                    Accessible.name: "Virtual Keyboard"
                    onClicked: {
                        if (Keyboards.KWinVirtualKeyboard.visible) {
                            Keyboards.KWinVirtualKeyboard.active = false;
                        } else {
                            mainBlock.mainPasswordBox.forceActiveFocus();
                            Keyboards.KWinVirtualKeyboard.forceActivate();
                        }
                    }
                }

                PlasmaComponents3.ToolButton {
                    id: keyboardButton
                    focusPolicy: Qt.TabFocus
                    icon.name: "input-keyboard"
                    PW.KeyboardLayoutSwitcher {
                        id: keyboardLayoutSwitcher
                        anchors.fill: parent
                        acceptedButtons: Qt.NoButton
                    }
                    text: keyboardLayoutSwitcher.layoutNames.shortName
                    onClicked: keyboardLayoutSwitcher.keyboardLayout.switchToNextLayout()
                    visible: keyboardLayoutSwitcher.hasMultipleKeyboardLayouts
                }
            }

            // Custom slim outline Battery matching our top bar
            Row {
                id: batRow
                anchors.right: parent.right
                anchors.rightMargin: 36
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 32
                spacing: 10
                visible: batteryControl.hasInternalBatteries
                opacity: lockScreenRoot.uiVisible ? 0.96 : 0.80
                Behavior on opacity { NumberAnimation { duration: 220 } }

                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2
                    Rectangle {
                        width: 24; height: 13; radius: 3
                        color: "transparent"
                        border.width: 1.5
                        border.color: batteryControl.pluggedIn ? "#5CE0A4" : (batteryControl.percent <= 20 ? "#F46C88" : "#F2F0FA")
                        Rectangle {
                            anchors.left: parent.left; anchors.leftMargin: 2.5
                            anchors.verticalCenter: parent.verticalCenter
                            height: 8; radius: 1.2
                            width: Math.max(2, Math.round(19 * Math.max(0, Math.min(100, batteryControl.percent)) / 100))
                            color: batteryControl.pluggedIn ? "#5CE0A4" : (batteryControl.percent <= 20 ? "#F46C88" : "#F2F0FA")
                        }
                    }
                    Rectangle {
                        width: 2; height: 5; radius: 1
                        anchors.verticalCenter: parent.verticalCenter
                        color: batteryControl.pluggedIn ? "#5CE0A4" : (batteryControl.percent <= 20 ? "#F46C88" : "#F2F0FA")
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: batteryControl.percent + "%"
                    color: "#F2F0FA"
                    font.family: "Adwaita Sans"
                    font.pixelSize: 13
                    font.weight: Font.Medium
                    style: Text.Raised
                    styleColor: Qt.rgba(0.02, 0.01, 0.06, 0.72)
                }
            }
        }
    }
}
