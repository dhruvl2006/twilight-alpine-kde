import QtQuick
import QtQuick.Layouts

RowLayout {
    id: sh
    property string iconBase: ""
    property string titleText: ""
    property string subtitleText: ""
    property string rightIcon: ""
    property string extraRightIcon: ""
    property bool extraRightActive: false
    signal backClicked()
    signal rightClicked()
    signal extraRightClicked()

    Layout.fillWidth: true
    spacing: 11

    Item {
        Layout.preferredWidth: 34
        Layout.preferredHeight: 34
        Layout.alignment: Qt.AlignVCenter
        Rectangle {
            anchors.fill: parent
            radius: 17
            color: backMa.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.085)
            Behavior on color { ColorAnimation { duration: 110 } }
        }
        Image {
            anchors.centerIn: parent
            source: sh.iconBase + "cc-back.svg"
            width: 16; height: 16; sourceSize.width: 16; sourceSize.height: 16; smooth: true
            opacity: backMa.containsMouse ? 1.0 : 0.88
        }
        MouseArea {
            id: backMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: sh.backClicked()
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        Layout.alignment: Qt.AlignVCenter
        spacing: 1
        Text {
            text: sh.titleText
            color: "#F7F6FC"
            font.family: "Adwaita Sans"
            font.pixelSize: 18
            font.weight: Font.DemiBold
            Layout.fillWidth: true
            elide: Text.ElideRight
        }
        Text {
            visible: sh.subtitleText !== ""
            text: sh.subtitleText
            color: "#9D99B5"
            font.family: "Adwaita Sans"
            font.pixelSize: 12
            Layout.fillWidth: true
            elide: Text.ElideRight
        }
    }

    // Joined circular/pill action cluster (per-corner radii — no sharp hover edges!)
    Rectangle {
        visible: sh.extraRightIcon !== "" || sh.rightIcon !== ""
        Layout.preferredHeight: 34
        Layout.preferredWidth: (sh.extraRightIcon !== "" && sh.rightIcon !== "") ? 76 : 34
        Layout.alignment: Qt.AlignVCenter
        radius: 17
        color: Qt.rgba(1, 1, 1, 0.085)

        RowLayout {
            anchors.fill: parent
            spacing: 0

            Item {
                visible: sh.extraRightIcon !== ""
                Layout.fillWidth: true
                Layout.fillHeight: true
                Rectangle {
                    anchors.fill: parent
                    topLeftRadius: 17
                    bottomLeftRadius: 17
                    topRightRadius: sh.rightIcon === "" ? 17 : 0
                    bottomRightRadius: sh.rightIcon === "" ? 17 : 0
                    color: sh.extraRightActive ? "#8E5CD9" : (erMa.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : "transparent")
                }
                Image {
                    anchors.centerIn: parent
                    source: sh.extraRightIcon !== "" ? (sh.iconBase + sh.extraRightIcon) : ""
                    width: 16; height: 16; sourceSize.width: 16; sourceSize.height: 16; smooth: true
                    opacity: (sh.extraRightActive || erMa.containsMouse) ? 1.0 : 0.88
                }
                MouseArea {
                    id: erMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: sh.extraRightClicked()
                }
            }

            Rectangle {
                visible: sh.extraRightIcon !== "" && sh.rightIcon !== ""
                Layout.preferredWidth: 1
                Layout.preferredHeight: 16
                Layout.alignment: Qt.AlignVCenter
                color: Qt.rgba(1, 1, 1, 0.12)
            }

            Item {
                visible: sh.rightIcon !== ""
                Layout.fillWidth: true
                Layout.fillHeight: true
                Rectangle {
                    anchors.fill: parent
                    topRightRadius: 17
                    bottomRightRadius: 17
                    topLeftRadius: sh.extraRightIcon === "" ? 17 : 0
                    bottomLeftRadius: sh.extraRightIcon === "" ? 17 : 0
                    color: rMa.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : "transparent"
                }
                Image {
                    anchors.centerIn: parent
                    source: sh.rightIcon !== "" ? (sh.iconBase + sh.rightIcon) : ""
                    width: 16; height: 16; sourceSize.width: 16; sourceSize.height: 16; smooth: true
                    opacity: rMa.containsMouse ? 1.0 : 0.88
                }
                MouseArea {
                    id: rMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: sh.rightClicked()
                }
            }
        }
    }
}
