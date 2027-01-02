/*
    The window edge of every ChoutesOS application (choutes-apps 5.5.19-8): the windows have no
    title bar from the desktop, so no title and no icon above the app. This draws what the title
    bar gave: Minimize, Maximize and Close at the top right (a plain X), a band along the top to
    move the window (drag) and to maximize it (double-click), and edges to resize it.
    Colours come from the shared theme (theme.c), so a new look changes every window at once.
    The window sets flags: Qt.Window | Qt.FramelessWindowHint; put this as a direct child of the
    window, so the buttons and edges lie over the page and the band behind it. bandHeight: the height of the top band (the page keeps it free on the
    right for the buttons); bandStart: where the band starts from the left.
    SPDX-License-Identifier: GPL-3.0-or-later
*/
import QtQuick
import QtQuick.Window

Item {
    id: chrome
    anchors.fill: parent
    z: 1000

    property var window: Window.window
    property real bandHeight: 40
    property real bandStart: 0
    property bool canMaximize: true
    readonly property bool maximized: window && (window.visibility === Window.Maximized || window.visibility === Window.FullScreen)
    readonly property real buttonsWidth: buttons.width

    function toggleMaximized() {
        if (!window || !canMaximize) return;
        if (maximized) window.showNormal(); else window.showMaximized();
    }

    // The top band: a press that moves is a window move; a double-click maximizes. It lies under
    // the page (beside the window's other children, behind them), so it only takes the presses
    // that no button or field of the page takes.
    MouseArea {
        id: band
        parent: chrome.parent
        z: -0.4
        x: chrome.bandStart
        width: parent.width - x - buttons.width
        height: chrome.bandHeight
        acceptedButtons: Qt.LeftButton
        property point start
        onPressed: (mouse) => start = Qt.point(mouse.x, mouse.y)
        onPositionChanged: (mouse) => {
            if (pressed && Math.abs(mouse.x - start.x) + Math.abs(mouse.y - start.y) > 4 && chrome.window)
                chrome.window.startSystemMove();
        }
        onDoubleClicked: chrome.toggleMaximized()
    }

    Row {
        id: buttons
        anchors.top: parent.top
        anchors.right: parent.right
        objectName: "windowButtons"    // found by the package check

        component CaptionButton: Item {
            id: cap
            property string glyph
            property bool danger: false
            property string tip
            signal activated()
            width: 46
            height: chrome.bandHeight
            Accessible.role: Accessible.Button
            Accessible.name: tip
            Rectangle {
                anchors.fill: parent
                color: capHover.hovered ? (cap.danger ? theme.c.danger : theme.c.surfaceHover) : "transparent"
                Behavior on color { ColorAnimation { duration: 120 * theme.motion } }
            }
            ChoutesGlyph {
                anchors.centerIn: parent
                name: cap.glyph
                size: 14
                lineWidth: 1.4
                color: capHover.hovered && cap.danger ? "#FFFFFF" : theme.c.text
            }
            HoverHandler { id: capHover }
            TapHandler { onTapped: cap.activated() }
        }

        CaptionButton {
            glyph: "minimize"
            tip: qsTr("Minimize")
            onActivated: if (chrome.window) chrome.window.showMinimized()
        }
        CaptionButton {
            visible: chrome.canMaximize
            glyph: chrome.maximized ? "restore" : "maximize"
            tip: chrome.maximized ? qsTr("Restore") : qsTr("Maximize")
            onActivated: chrome.toggleMaximized()
        }
        CaptionButton {
            glyph: "close"
            danger: true
            tip: qsTr("Close")
            onActivated: if (chrome.window) chrome.window.close()
        }
    }

    // The thin line around the window, where the desktop drew its border.
    Rectangle {
        anchors.fill: parent
        visible: !chrome.maximized
        color: "transparent"
        border.width: 1
        border.color: theme.c.border
    }

    // Resizing from the edges and corners (not when maximized).
    Repeater {
        model: chrome.maximized ? [] : [
            { e: Qt.LeftEdge, c: Qt.SizeHorCursor }, { e: Qt.RightEdge, c: Qt.SizeHorCursor },
            { e: Qt.TopEdge, c: Qt.SizeVerCursor }, { e: Qt.BottomEdge, c: Qt.SizeVerCursor },
            { e: Qt.TopEdge | Qt.LeftEdge, c: Qt.SizeFDiagCursor }, { e: Qt.BottomEdge | Qt.RightEdge, c: Qt.SizeFDiagCursor },
            { e: Qt.TopEdge | Qt.RightEdge, c: Qt.SizeBDiagCursor }, { e: Qt.BottomEdge | Qt.LeftEdge, c: Qt.SizeBDiagCursor }
        ]
        delegate: MouseArea {
            required property var modelData
            readonly property int e: modelData.e
            readonly property int grip: 5
            readonly property int corner: 12
            readonly property bool l: e & Qt.LeftEdge
            readonly property bool r: e & Qt.RightEdge
            readonly property bool t: e & Qt.TopEdge
            readonly property bool b: e & Qt.BottomEdge
            readonly property bool isCorner: (l || r) && (t || b)
            x: r ? chrome.width - (isCorner ? corner : grip) : (l ? 0 : corner)
            y: b ? chrome.height - (isCorner ? corner : grip) : (t ? 0 : corner)
            width: isCorner ? corner : (l || r) ? grip : chrome.width - 2 * corner
            height: isCorner ? corner : (t || b) ? grip : chrome.height - 2 * corner
            cursorShape: modelData.c
            onPressed: if (chrome.window) chrome.window.startSystemResize(e)
        }
    }
}
