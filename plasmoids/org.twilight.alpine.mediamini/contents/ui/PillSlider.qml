import QtQuick
import QtQuick.Layouts

// High-contrast tactile Pearl Mist pill slider inspired by clean dark Control Centers.
// - When `label === ""` it renders a pure full-capsule slider with an auto-contrasting
//   leading icon inside the fill and a subtle readout on hover/drag (or when muted).
// - When `label !== ""` it places the label and live readout cleanly above the capsule
//   so text never collides with the fill edge.
ColumnLayout {
    id: gs
    property int value: 50
    property int minValue: 0
    property int maxValue: 100
    property string label: ""
    property string valueText: ""
    property string iconSource: ""
    property string iconSourceDark: ""
    property bool showIconDot: false
    property bool showChevron: false
    property bool muted: false
    property bool interactive: true
    property int boostMark: -1
    property int barHeight: 40
    property int cornerRadius: -1 // -1 = full capsule (height / 2)
    property color fillColor: "#ECEAF4"
    property color fillEdgeColor: Qt.rgba(0.08, 0.07, 0.14, 0.45)
    property color trackColor: Qt.rgba(1, 1, 1, 0.085)
    property color mutedFillColor: Qt.rgba(0.95, 0.42, 0.53, 0.28)
    property color mutedEdgeColor: "#F7A2B4"
    property int fontSize: 13
    property bool alwaysShowValue: false

    signal valueChangedByUser(int newVal)
    signal iconClicked()
    signal chevronClicked()

    property bool dragging: false
    property int dragVal: 0
    readonly property int displayVal: dragging ? dragVal : value
    readonly property real norm: Math.max(0, Math.min(1, (displayVal - minValue) / Math.max(1, maxValue - minValue)))
    readonly property int effectiveRadius: cornerRadius >= 0 ? cornerRadius : Math.round(barHeight / 2)
    readonly property string shownValue: valueText !== "" ? valueText : (displayVal + "%")
    readonly property bool iconOnLightFill: !muted && iconSourceDark !== "" && fillBar.width >= 38

    Layout.fillWidth: true
    spacing: label !== "" ? 6 : 0
    opacity: interactive ? 1.0 : 0.45

    // Clean header row above slider when a label is supplied (never half-covered by fill!)
    RowLayout {
        visible: gs.label !== ""
        Layout.fillWidth: true
        Layout.leftMargin: 2
        Layout.rightMargin: 2
        spacing: 8

        Text {
            text: gs.label
            color: "#ECEAF5"
            font.family: "Adwaita Sans"
            font.pixelSize: gs.fontSize
            font.weight: Font.Medium
            elide: Text.ElideRight
            Layout.fillWidth: true
        }

        Text {
            text: gs.shownValue
            color: gs.muted ? "#F7A2B4" : "#9D99B5"
            font.family: "Adwaita Sans"
            font.pixelSize: gs.fontSize - 1
            font.weight: Font.Medium
        }

        Item {
            visible: gs.showChevron
            Layout.preferredWidth: 18
            Layout.preferredHeight: 18
            Image {
                anchors.centerIn: parent
                source: gs.iconSource !== "" ? gs.iconSource.replace(/[^\/]+$/, "cc-chevron.svg") : ""
                width: 13; height: 13
                sourceSize.width: 13; sourceSize.height: 13
                smooth: true
                opacity: chMa.containsMouse ? 1.0 : 0.72
            }
            MouseArea {
                id: chMa
                anchors.fill: parent
                anchors.margins: -4
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: gs.chevronClicked()
            }
        }
    }

    // Full-capsule pill track (clean borderless tonal elevation)
    Rectangle {
        id: capsule
        Layout.fillWidth: true
        Layout.preferredHeight: gs.barHeight
        implicitHeight: gs.barHeight
        radius: gs.effectiveRadius
        color: (dragMa.containsMouse || gs.dragging) ? Qt.rgba(1, 1, 1, 0.115) : gs.trackColor
        clip: true
        Behavior on color { ColorAnimation { duration: 110 } }

        // Luminous Pearl Mist fill
        Rectangle {
            id: fillBar
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            radius: gs.effectiveRadius
            width: {
                if (gs.norm <= 0.005) return 0;
                var minPill = Math.min(parent.width, gs.barHeight);
                var raw = parent.width * gs.norm;
                return gs.iconSource !== "" ? Math.max(minPill, raw) : Math.max(Math.min(parent.width, 14), raw);
            }
            color: gs.muted ? gs.mutedFillColor : gs.fillColor

            // Crisp tactile vertical grip bar inside the right edge of the fill
            Rectangle {
                visible: fillBar.width >= 30 && !gs.muted
                anchors.right: parent.right
                anchors.rightMargin: Math.round(gs.barHeight * 0.24)
                anchors.verticalCenter: parent.verticalCenter
                width: 3
                height: Math.max(12, Math.round(parent.height * 0.36))
                radius: 1.5
                color: gs.fillEdgeColor
                opacity: gs.dragging ? 0.95 : (dragMa.containsMouse ? 0.80 : 0.62)
                Behavior on opacity { NumberAnimation { duration: 100 } }
            }

            Rectangle {
                visible: fillBar.width >= 16 && gs.muted
                anchors.right: parent.right
                anchors.rightMargin: 7
                anchors.verticalCenter: parent.verticalCenter
                width: 3
                height: Math.max(12, Math.round(parent.height * 0.36))
                radius: 1.5
                color: gs.mutedEdgeColor
            }
        }

        // Subtle 100% boost mark when 150% max volume is enabled
        Rectangle {
            visible: gs.boostMark > gs.minValue && gs.boostMark < gs.maxValue
            width: 1.5
            height: parent.height - 16
            radius: 1
            anchors.verticalCenter: parent.verticalCenter
            color: (parent.width * ((gs.boostMark - gs.minValue) / Math.max(1, gs.maxValue - gs.minValue))) < fillBar.width && !gs.muted
                ? Qt.rgba(0.08, 0.07, 0.14, 0.32)
                : Qt.rgba(1, 1, 1, 0.28)
            x: parent.width * ((gs.boostMark - gs.minValue) / Math.max(1, gs.maxValue - gs.minValue)) - 0.75
        }

        // Full-bar scrub mouse area (under clickable icon)
        MouseArea {
            id: dragMa
            anchors.fill: parent
            hoverEnabled: true
            enabled: gs.interactive
            cursorShape: gs.interactive ? Qt.SizeHorCursor : Qt.ArrowCursor

            function emitFromX(mx) {
                var ratio = Math.max(0, Math.min(1, mx / Math.max(1, width)));
                var nv = Math.round(gs.minValue + ratio * (gs.maxValue - gs.minValue));
                if (!gs.dragging || nv !== gs.dragVal) {
                    gs.dragVal = nv;
                    gs.valueChangedByUser(nv);
                }
            }

            onPressed: function(m) {
                gs.dragging = true;
                gs.dragVal = gs.value;
                emitFromX(m.x);
            }
            onPositionChanged: function(m) {
                if (pressed) emitFromX(m.x);
            }
            onReleased: gs.dragging = false
            onCanceled: gs.dragging = false
        }

        // Clickable auto-contrasting leading icon inside the capsule
        Item {
            visible: gs.iconSource !== ""
            anchors.left: parent.left
            anchors.leftMargin: Math.round((gs.barHeight - 32) / 2)
            anchors.verticalCenter: parent.verticalCenter
            width: 32
            height: 32

            Rectangle {
                anchors.fill: parent
                radius: 16
                color: icMa.containsMouse
                    ? (gs.iconOnLightFill ? Qt.rgba(0, 0, 0, 0.10) : Qt.rgba(1, 1, 1, 0.14))
                    : "transparent"
            }

            Image {
                anchors.centerIn: parent
                source: gs.iconOnLightFill ? gs.iconSourceDark : gs.iconSource
                width: 18; height: 18
                sourceSize.width: 18; sourceSize.height: 18
                smooth: true
            }

            Rectangle {
                visible: gs.showIconDot
                width: 7; height: 7; radius: 3.5
                color: "#5CE0A4"
                border.width: 1.5
                border.color: gs.iconOnLightFill ? "#F2F0FA" : "#1A1826"
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.topMargin: 3
                anchors.rightMargin: 2
            }

            MouseArea {
                id: icMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: gs.iconClicked()
            }
        }

        // Quiet inline percentage readout on pure icon sliders (shown on hover, drag, or muted)
        Text {
            visible: gs.label === "" && (gs.alwaysShowValue || gs.dragging || dragMa.containsMouse || gs.muted)
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            text: gs.shownValue
            color: (!gs.muted && gs.norm > 0.80) ? "#141122" : (gs.muted ? "#F7A2B4" : Qt.rgba(0.95, 0.94, 0.99, 0.86))
            font.family: "Adwaita Sans"
            font.pixelSize: 12
            font.weight: Font.DemiBold
        }
    }
}
