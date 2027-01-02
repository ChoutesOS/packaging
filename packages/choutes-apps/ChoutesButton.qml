/*
    Button of the ChoutesOS applications, the same as Software's (software/ui/Button.qml): a
    rounded rectangle with small corners. The main button is the accent colour with a lit top
    edge, the others a quiet fill with a 1 px edge and a darker bottom line. "glyph" names a
    ChoutesOS line icon (ChoutesGlyph.qml).
    SPDX-License-Identifier: GPL-3.0-or-later
*/
import QtQuick

Rectangle {
    id: btn
    property string label
    property string glyph
    property bool primary: false
    property bool active: true
    property bool compact: false
    // A progress ring instead of the line icon while its work runs (Software).
    property bool ring: false
    property real ringValue: -1
    signal activated()

    implicitWidth: Math.max(compact ? 64 : 80, row.implicitWidth + (compact ? 24 : 32))
    implicitHeight: compact ? 28 : 32
    width: implicitWidth
    height: implicitHeight
    radius: theme.windows10 ? 0 : 6
    opacity: active || ring ? 1 : 0.45
    color: btn.primary
           ? (area.pressed ? theme.c.accentPressed : area.containsMouse && btn.active ? theme.c.accentHover : theme.c.accent)
           : (area.pressed ? theme.c.btnPressed : area.containsMouse && btn.active ? theme.c.btnHover : theme.c.btnBg)
    border.width: btn.primary ? 0 : 1
    border.color: theme.c.btnBorder

    Behavior on color { ColorAnimation { duration: 167 * theme.motion; easing.type: Easing.OutQuint } }
    Behavior on opacity { NumberAnimation { duration: 167 * theme.motion } }

    // The elevation edge, as in Software: a lit top line on the main button, a darker
    // bottom line on the others.
    Item {
        width: parent.width
        height: 1
        y: btn.primary ? 0 : parent.height - 1
        clip: true
        visible: btn.active && !area.pressed
        Rectangle {
            width: parent.width
            height: Math.max(2, btn.radius * 2)
            y: btn.primary ? 0 : 1 - height
            radius: btn.radius
            color: "transparent"
            border.width: 1
            border.color: btn.primary ? "#1fffffff" : Qt.rgba(0, 0, 0, 0.35)
        }
    }
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 8
        ChoutesRing {
            anchors.verticalCenter: parent.verticalCenter
            visible: btn.ring
            width: btn.compact ? 14 : 16
            height: width
            lineWidth: 2.2
            value: btn.ringValue
            color: btn.primary ? theme.c.onAccent : theme.c.accent
            trackColor: btn.primary ? Qt.rgba(1, 1, 1, 0.3) : theme.c.track
        }
        ChoutesGlyph {
            anchors.verticalCenter: parent.verticalCenter
            visible: btn.glyph !== "" && !btn.ring
            name: btn.glyph
            size: btn.compact ? 14 : 16
            lineWidth: 1.8
            color: btn.primary ? theme.c.onAccent : theme.c.text
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: btn.label
            color: btn.primary ? theme.c.onAccent : theme.c.text
            font.family: "Inter"
            font.pointSize: btn.compact ? 9 : 10
            font.weight: Font.Normal
        }
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        enabled: btn.active
        cursorShape: Qt.PointingHandCursor
        onClicked: btn.activated()
    }
}
