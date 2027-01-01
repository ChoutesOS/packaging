// The Start of Horizon (one bar with Start and the apps in the middle): the
// person on top, as in the Dynamic Start; below it every app, A to Z, always
// in view on the left, and the pinned apps with the recent files on the
// right. Nothing to switch between: an app is one look away. Like the other
// Starts it has no search box: the taskbar has the search, and typing
// anywhere in Start goes to it (the frame does that).
//
// The frame (StartFrame.qml) uses:
//   signal requestClose()            the view is done (an app started)
//   signal requestSearch(string)     search was asked for
//   property string pendingText      text typed before the view was ready
//   property var backend             Backend.qml, or a stand-in in tests
import QtQuick
import org.choutes.ui
import org.choutes.shell

import ".."
import "../menulogic.js" as Menu

FocusScope {
    id: view

    signal requestClose()
    signal requestSearch(string text)
    property string pendingText: ""
    property var backend: null

    readonly property int sidePadding: 24
    // the list of every app, on the left
    readonly property int listWidth: 300
    readonly property int rightWidth: body.width - listWidth - 25
    readonly property int pinColumns: Math.max(3, Math.min(Menu.columns, Math.floor(rightWidth / 92)))
    readonly property int extraTileHeight: grid.cellHeight - Menu.cellHeight
    readonly property int pinnedRows: Menu.pinnedRows(height - 4 * extraTileHeight, ShellSettings.startLayout)
    readonly property int recentCount: Math.max(0, Math.min(4, Math.floor((body.height - pinnedHeader.height - grid.height
                                                                           - recentHeader.height - 40) / 56)))
    readonly property bool recentShown: recentCount > 0
        && (ShellSettings.startRecommended || ShellSettings.startRecentApps || ShellSettings.startMostUsed)

    // Start opens on the pinned apps, page one, and the list at A, every time
    function reset() {
        grid.page = 0
        grid.currentIndex = 0
        grid.keysUsed = false
        apps.reset()
        header.refresh()
        grid.forceActiveFocus()
    }

    function showMenu(id, inPinned, globalPoint) {
        const p = view.mapFromGlobal(globalPoint.x, globalPoint.y)
        appMenu.openFor(id, inPinned, p)
    }

    // Tab and Shift+Tab: account, pinned, recent, every app, the folder buttons, power
    function focusChain() {
        const chain = [header.accountButton, grid]
        if (recent.visible)
            chain.push(recent)
        chain.push(apps)
        return chain.concat(header.folderItems(), [header.powerButton])
    }
    function cycle(step) {
        const chain = focusChain()
        let i = chain.findIndex(it => it.activeFocus)
        i = (i + step + chain.length) % chain.length
        chain[i].forceActiveFocus(Qt.TabFocusReason)
    }
    Keys.onTabPressed: cycle(1)
    Keys.onBacktabPressed: cycle(-1)

    AppMenu {
        id: appMenu
        backend: view.backend
    }

    StartHeader {
        id: header
        objectName: "startHeader"
        anchors { left: parent.left; right: parent.right; top: parent.top }
        padding: view.sidePadding
        backend: view.backend
    }

    Item {
        id: body
        anchors { left: parent.left; right: parent.right; top: header.bottom; bottom: parent.bottom
                  leftMargin: view.sidePadding; rightMargin: view.sidePadding; topMargin: 16; bottomMargin: 16 }
        clip: true

        // every app, A to Z
        SectionHeader {
            id: appsHeader
            width: view.listWidth
            title: i18nd("choutes_shell_start", "All apps")
        }
        AllAppsView {
            id: apps
            objectName: "allApps"
            anchors { top: appsHeader.bottom; topMargin: 8; bottom: parent.bottom; left: parent.left; leftMargin: -12 }
            width: view.listWidth + 12
            backend: view.backend
            viewKind: "list"
            onMenuRequested: (app, at) => view.showMenu(app.favoriteId, false, at)
            Keys.onRightPressed: grid.forceActiveFocus(Qt.TabFocusReason)
        }

        // a thin line, then the pinned apps and the recent files
        Rectangle {
            x: view.listWidth + 12
            width: 1
            height: body.height
            color: Tokens.strokeDivider
        }

        Item {
            id: right
            x: view.listWidth + 25
            width: view.rightWidth
            height: body.height

            SectionHeader {
                id: pinnedHeader
                width: parent.width
                title: i18nd("choutes_shell_start", "Pinned")
            }
            PinnedGrid {
                id: grid
                objectName: "pinnedGrid"
                anchors { top: pinnedHeader.bottom; topMargin: 8; left: parent.left; right: parent.right }
                model: view.backend ? view.backend.pinnedModel : null
                rows: view.pinnedRows
                columns: view.pinColumns
                focus: true
                onLaunch: row => view.backend.trigger(view.backend.pinnedModel, row)
                onMoved: (from, to) => view.backend.movePin(from, to)
                onMenuRequested: (row, favoriteId, at) => view.showMenu(favoriteId, true, at)
                Keys.onDownPressed: event => {
                    if (recent.visible) recent.forceActiveFocus(Qt.TabFocusReason)
                }
                Keys.onUpPressed: event => header.accountButton.forceActiveFocus(Qt.TabFocusReason)
                Keys.onLeftPressed: event => apps.forceActiveFocus(Qt.TabFocusReason)

                Text {
                    objectName: "pinnedEmpty"
                    anchors { left: parent.left; leftMargin: 4; top: parent.top; topMargin: 12; right: parent.right }
                    visible: grid.count === 0
                    text: i18nd("choutes_shell_start", "Pin apps here: right-click an app on the left and choose Pin to Start.")
                    wrapMode: Text.Wrap
                    font: Tokens.body
                    color: ShellTokens.textSecondary
                }
            }

            SectionHeader {
                id: recentHeader
                anchors { top: grid.bottom; topMargin: 16 }
                width: parent.width
                visible: view.recentShown
                title: i18nd("choutes_shell_start", "Recent")
            }
            RecommendedList {
                id: recent
                objectName: "recommended"
                anchors { top: recentHeader.bottom; topMargin: 8; left: parent.left; right: parent.right }
                visible: view.recentShown
                backend: view.backend
                columns: 1
                count: view.recentCount
                showFiles: ShellSettings.startRecommended
                showNewApps: ShellSettings.startRecentApps
                showMostUsed: ShellSettings.startMostUsed
                Keys.onUpPressed: grid.forceActiveFocus(Qt.TabFocusReason)
            }
        }
    }
}
