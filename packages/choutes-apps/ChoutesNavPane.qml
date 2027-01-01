/*
    The navigation pane of the ChoutesOS applications, the one of ChoutesOS Settings: on the
    window colour, the menu button, its parts, and Settings at the bottom. The
    chosen part has an accent tint and its name in accent, with the violet-to-magenta pill; the
    tint slides to the next part with a spring and stretches while it moves (rust-glass; a plain
    slide with the Rust-glass effect off in Settings). Beside it, the layer the page sits on, its
    top left corner round, as the page layer of Settings.
    Used by ChoutesFrame, and on its own by windows with their own page (Software).
    sections: [{label, glyph}]; current: the part shown; chosen(index) when one is clicked.
    bottomSections: parts at the bottom of the pane (Software's Library and Settings), counted
    after sections; a part may carry badge (a number). compact: the icons only, with the name as
    a tooltip (as Settings below 1008 px); the menu button at the top switches it (toggled()).
    pageLayer: false when the window draws its own page layer.
    SPDX-License-Identifier: GPL-3.0-or-later
*/
import QtQuick
import QtQuick.Controls as Controls

Rectangle {
    id: nav
    property string appName
    property url appIcon
    property string appGlyph: "apps"
    property var sections: []
    property int current: 0
    property bool settings: true
    property var bottomSections: []
    property bool compact: false
    property bool pageLayer: true
    readonly property real expandedWidth: 300
    readonly property real compactWidth: 56
    signal chosen(int index)
    signal toggled()

    color: "transparent"

    // The page layer of Settings, drawn here so every window with this pane has it: right of the
    // pane to the window edge, behind the page (the backdrop is further back, z -1).
    Rectangle {
        visible: nav.pageLayer
        parent: nav.parent
        z: -0.5
        x: nav.x + nav.width
        y: nav.y
        width: parent ? parent.width - x + radius : 0
        height: parent ? parent.height - y + radius : 0
        radius: theme.windows10 ? 0 : 16
        color: theme.c.surfaceAlt
        border.width: 1
        border.color: theme.c.border
    }

    // The top of the pane: only the menu button (no name or icon of the app, as the window has none).
    Row {
        id: appRow
        x: 10
        y: 8
        height: 36
        spacing: 8
        // The menu button: the pane shows its icons only, or its names again.
        Rectangle {
            objectName: "paneToggle"    // found by the package check
            width: 36
            height: 36
            radius: theme.windows10 ? 0 : 8
            color: toggleHover.hovered ? theme.c.surfaceHover : "transparent"
            Accessible.role: Accessible.Button
            Accessible.name: nav.compact ? qsTr("Show names") : qsTr("Show icons only")
            ChoutesGlyph {
                anchors.centerIn: parent
                name: "menu"
                size: 18
                lineWidth: 1.8
            }
            HoverHandler { id: toggleHover; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: nav.toggled() }
        }
    }

    // The parts of the page.
    Item {
        id: navList
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: appRow.bottom
        anchors.topMargin: 20
        anchors.leftMargin: 6
        anchors.rightMargin: 6
        height: nav.sections.length * 42

        // The selection: an accent tint that slides with a spring and stretches while it moves.
        Rectangle {
            id: blob
            visible: nav.sections.length > 0 && nav.current >= 0 && nav.current < nav.sections.length
            readonly property real target: nav.current * 42
            property real centre: target
            Behavior on centre { SpringAnimation { spring: theme.glass ? 3.2 : 30; damping: theme.glass ? 0.32 : 1; epsilon: 0.2 } }
            readonly property real stretch: theme.glass ? Math.min(14, Math.abs(target - centre) * 0.4) : 0
            x: 0
            y: centre - stretch / 2
            width: parent.width
            height: 40 + stretch
            radius: theme.windows10 ? 0 : 10
            // the Windows 10 look: no tint, only the full-height bar
            color: theme.windows10 ? "transparent" : Qt.alpha(theme.c.accent, theme.dark ? 0.18 : 0.12)
            Rectangle {
                // the violet-to-magenta pill of Settings (plain accent with the effect off)
                x: theme.windows10 ? 0 : 3
                anchors.verticalCenter: parent.verticalCenter
                width: theme.windows10 ? 4 : 3
                height: theme.windows10 ? parent.height : 18 + blob.stretch * 0.6
                radius: theme.windows10 ? 0 : 1.5
                gradient: Gradient {
                    GradientStop { position: 0; color: theme.c.accent }
                    GradientStop { position: 1; color: theme.glass && !theme.windows10 ? Qt.tint(theme.c.accent, "#8cc040ff") : theme.c.accent }
                }
            }
        }

        Repeater {
            model: nav.sections
            delegate: NavRow {
                y: index * 42
                width: navList.width
            }
        }
    }

    // One part in the pane: its icon and name (the icon only when compact, the name then a tooltip).
    component NavRow: Rectangle {
        id: navItem
        required property var modelData
        required property int index
        property int offset: 0
        property bool pill: false      // its own accent pill (the parts at the bottom)
        readonly property bool chosen: nav.current === index + offset
        height: 40
        radius: theme.windows10 ? 0 : 10
        color: navHover.hovered && !chosen ? theme.c.surfaceHover
             : pill && chosen && !theme.windows10 ? Qt.alpha(theme.c.accent, theme.dark ? 0.18 : 0.12) : "transparent"
        Behavior on color { ColorAnimation { duration: 167 } }
        Accessible.role: Accessible.PageTab
        Accessible.name: modelData.label
        Accessible.selected: chosen
        Rectangle {
            visible: navItem.pill && navItem.chosen
            x: theme.windows10 ? 0 : 3
            anchors.verticalCenter: parent.verticalCenter
            width: theme.windows10 ? 4 : 3
            height: theme.windows10 ? parent.height : 18
            radius: theme.windows10 ? 0 : 1.5
            color: theme.c.accent
        }
        ChoutesGlyph {
            id: rowGlyph
            x: nav.compact ? (parent.width - width) / 2 : 12
            anchors.verticalCenter: parent.verticalCenter
            name: navItem.modelData.glyph || "dot"
            size: 18
            lineWidth: 1.8
            color: navItem.chosen ? theme.c.accentText : theme.c.text
        }
        Text {
            visible: !nav.compact
            x: 44
            width: parent.width - 52 - (badge.visible ? badge.width + 6 : 0)
            anchors.verticalCenter: parent.verticalCenter
            text: navItem.modelData.label
            color: navItem.chosen && !theme.windows10 ? theme.c.accentText : theme.c.text
            font.family: "Inter"
            font.pointSize: 10
            font.weight: navItem.chosen && !theme.windows10 ? Font.DemiBold : Font.Normal
            elide: Text.ElideRight
        }
        // a number beside the name (updates waiting); on the icon when compact
        Rectangle {
            id: badge
            readonly property int count: navItem.modelData.badge || 0
            visible: count > 0
            height: 16
            width: Math.max(16, badgeText.implicitWidth + 8)
            radius: 8
            color: theme.c.accent
            x: nav.compact ? rowGlyph.x + rowGlyph.width - 6 : parent.width - width - 10
            y: nav.compact ? rowGlyph.y - 6 : (parent.height - height) / 2
            Text {
                id: badgeText
                anchors.centerIn: parent
                text: badge.count > 99 ? "99+" : badge.count
                color: "#FFFFFF"
                font.family: "Inter"
                font.pixelSize: 10
                font.weight: Font.DemiBold
            }
        }
        HoverHandler { id: navHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: nav.chosen(navItem.index + navItem.offset) }
        Controls.ToolTip.visible: nav.compact && navHover.hovered
        Controls.ToolTip.delay: 400
        Controls.ToolTip.text: navItem.modelData.label
    }

    // The parts at the bottom of the pane (Software: Library and Settings).
    Column {
        visible: nav.bottomSections.length > 0
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: 6
        anchors.rightMargin: 6
        anchors.bottomMargin: 12
        spacing: 2
        Repeater {
            model: nav.bottomSections
            delegate: NavRow {
                width: parent.width
                offset: nav.sections.length
                pill: true
            }
        }
    }

    // Settings and About of the application, at the bottom of the pane.
    // compact: the same Settings, as an icon
    Rectangle {
        visible: nav.settings && nav.compact
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 14
        width: 40
        height: 40
        radius: theme.windows10 ? 0 : 10
        color: setHover.hovered ? theme.c.surfaceHover : "transparent"
        Accessible.role: Accessible.Button
        Accessible.name: qsTr("Settings")
        ChoutesGlyph { anchors.centerIn: parent; name: "settings"; size: 18; lineWidth: 1.8 }
        HoverHandler { id: setHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: settingsButton.sheetOpen = true }
        Controls.ToolTip.visible: setHover.hovered
        Controls.ToolTip.delay: 400
        Controls.ToolTip.text: qsTr("Settings")
    }
    ChoutesSettingsButton {
        id: settingsButton
        visible: nav.settings && !nav.compact
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.leftMargin: 14
        anchors.bottomMargin: 14
        appTitle: nav.appName
    }
}
