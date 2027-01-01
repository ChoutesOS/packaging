// SPDX-License-Identifier: GPL-3.0-or-later
// Apps > macOS Support: Mac apps on ChoutesOS, which Darling runs. Install
// it, install the app in a .dmg, .pkg or .zip, open and delete Mac apps, and
// remove it all again. It is experimental, and the page says what works.
import QtQuick
import QtQuick.Layouts
import org.choutes.settings

PageScaffold {
    id: page

    crumbs: [{ text: i18nc("@title settings category", "Apps"), target: "apps" },
             { text: i18nc("@title settings page", "macOS Support") }]

    MacosSupport { id: mac }

    readonly property var info: mac.info
    readonly property bool installed: info.installed === true
    readonly property bool usable: installed && info.problem === ""
    readonly property bool working: mac.busy !== ""
    readonly property var apps: info.apps || []
    readonly property string why: mac.result.startsWith("failed:") ? mac.result.slice(7) : ""

    function stateText() {
        if (!mac.loaded)
            return i18nc("@info", "Checking…")
        if (mac.busy === "install")
            return mac.step === "setup" ? i18nc("@info", "Setting up…")
                 : mac.totalMb > 0 ? i18nc("@info, megabytes", "Downloading… %1 of %2 MB", mac.doneMb, mac.totalMb)
                 : i18nc("@info", "Downloading…")
        if (mac.busy === "remove")
            return i18nc("@info", "Removing macOS Support…")
        if (!installed)
            return i18nc("@info", "Not installed")
        return info.version ? i18nc("@info, %1 is a version number", "Installed · Darling %1", info.version)
                            : i18nc("@info", "Installed")
    }

    function failure() {
        switch (why) {
        case "disk": return i18nc("@info", "There isn't enough free space. macOS Support needs about 4 GB.")
        case "space": return i18nc("@info", "There isn't enough free space for this app.")
        case "download": return i18nc("@info", "The download stopped. Check your internet connection and try again.")
        case "blocked": return i18nc("@info", "This PC is set up to refuse what Mac apps need to run (user namespaces).")
        case "file": return i18nc("@info", "This file holds no Mac app that can be read. Download it again, or choose another one.")
        case "empty": return i18nc("@info", "There is no app in this file.")
        case "arm": return i18nc("@info", "This app is made for Apple silicon only. Look for its Intel or Universal version.")
        case "pkg": return i18nc("@info", "The installer in this file stopped before it was done. It may not work with macOS Support yet.")
        case "install":
        case "remove": return i18nc("@info", "The password was not given, so nothing changed.")
        case "packages": return i18nc("@info", "Another installation may be running. Wait for it to finish, then try again.")
        default: return i18nc("@info", "Open the log to see what happened, then try again.")
        }
    }

    // a .dmg or .pkg opened from Files (or choutes-settings --open-mac): asks first
    function takeRequest() {
        if (!mac.loaded || working)
            return
        const path = MacOpenRequest.take()
        if (path === "")
            return
        if (usable)
            addDialog.openWith(path)
    }
    Connections {
        target: MacOpenRequest
        function onPendingChanged() { page.takeRequest() }
    }
    Connections {
        target: mac
        function onChanged() { page.takeRequest() }
    }

    InfoBar {
        objectName: "macExperimental"
        Layout.fillWidth: true
        closable: false
        severity: "informational"
        title: i18nc("@title", "Experimental")
        message: i18nc("@info", "Some Mac apps run, many don't yet. Nothing here changes the rest of your PC.")
    }

    InfoBar {
        objectName: "macBlocked"
        Layout.fillWidth: true
        open: mac.loaded && page.info.problem === "blocked"
        closable: false
        severity: "warning"
        title: i18nc("@title", "Mac apps can't run on this PC")
        message: i18nc("@info", "This PC is set up to refuse what Mac apps need to run (user namespaces).")
    }

    InfoBar {
        objectName: "macResult"
        Layout.fillWidth: true
        open: mac.result !== "" && mac.result !== "done:stop" && page.why !== "canceled"
        severity: page.why === "" ? "success" : "error"
        title: page.why === "" ? i18nc("@title", "Done") : i18nc("@title", "It didn't work")
        message: page.why !== "" ? page.failure()
               : mac.result === "done:install" ? i18nc("@info", "macOS Support is ready. Choose a Mac app to install below.")
               : mac.result === "done:remove" ? i18nc("@info", "macOS Support was removed. You can install it again here at any time.")
               : mac.result === "done:delete" ? i18nc("@info", "The app was deleted.")
               : mac.added.length > 0 ? i18nc("@info, %1 is one or more app names", "%1 is installed. You'll find it here and in Start.", mac.added.join(", "))
               : i18nc("@info", "It is installed, but it has no app to open.")
        onClosed: mac.clearResult()
    }

    InfoBar {
        objectName: "macFailedApp"
        Layout.fillWidth: true
        open: mac.failedApp !== ""
        severity: "warning"
        title: i18nc("@title, %1 is an app name", "%1 closed right away", mac.failedApp)
        message: i18nc("@info", "It may not work with macOS Support yet.")
        onClosed: mac.clearResult()
    }

    Card {
        Layout.fillWidth: true
        searchId: "macos-support"
        iconName: "org.choutes.settings-macos-support"
        iconFallback: "computer"
        title: i18nc("@title", "macOS Support")
        description: page.stateText()
        Button {
            objectName: "installMacosSupport"
            visible: mac.loaded && !page.installed && !page.working
            enabled: page.info.problem !== "blocked"
            accent: true
            text: i18nc("@action:button", "Install")
            onClicked: mac.install()
        }
        Button {
            objectName: "cancelMacosSupport"
            visible: mac.busy === "install" && mac.step === "download"
            text: i18nc("@action:button", "Cancel")
            onClicked: mac.cancel()
        }
    }
    ProgressBar {
        objectName: "macProgress"
        Layout.fillWidth: true
        visible: mac.busy === "install" || mac.busy === "remove"
        indeterminate: mac.totalMb <= 0
        value: mac.totalMb > 0 ? mac.doneMb / mac.totalMb : 0
    }

    SectionHeader { text: i18nc("@title:group", "Mac apps") }
    ButtonCard {
        searchId: "macos-add"
        Layout.fillWidth: true
        iconName: "application-x-apple-diskimage"
        iconFallback: "package-x-generic"
        title: i18nc("@title", "Install a Mac app")
        description: mac.busy !== "add" ? i18nc("@info", "From a .dmg, .pkg or .zip file made for Intel Macs")
                   : mac.step === "setup" ? i18nc("@info", "Getting ready for the first Mac app…")
                   : mac.step === "copy" ? i18nc("@info", "Installing the app… This can take a while.")
                   : i18nc("@info", "Opening the file…")
        enabled: page.usable && !page.working
        accent: page.usable && page.apps.length === 0
        buttonText: i18nc("@action:button", "Choose file")
        onButtonClicked: mac.chooseFile()
    }
    ProgressBar {
        Layout.fillWidth: true
        visible: mac.busy === "add"
        indeterminate: true
    }

    Repeater {
        model: page.apps
        delegate: Card {
            id: row
            required property var modelData
            Layout.fillWidth: true
            iconSource: modelData.icon.startsWith("/") ? "file://" + encodeURI(modelData.icon).replace(/#/g, "%23").replace(/\?/g, "%3F") : ""
            iconName: "application-x-executable"
            title: modelData.name
            description: modelData.runs ? modelData.version : i18nc("@info", "Made for Apple silicon only, so it can't run here")
            RowLayout {
                spacing: Theme.s2
                Button {
                    text: i18nc("@action:button", "Open")
                    visible: row.modelData.runs
                    enabled: page.usable && !page.working
                    Accessible.description: row.modelData.name
                    onClicked: mac.open(row.modelData.id, row.modelData.name)
                }
                Button {
                    text: i18nc("@action:button", "Delete")
                    enabled: page.usable && !page.working
                    Accessible.description: row.modelData.name
                    onClicked: deleteDialog.openFor(row.modelData)
                }
            }
        }
    }

    ButtonCard {
        searchId: "macos-try"
        Layout.fillWidth: true
        iconName: "applications-games"
        title: i18nc("@title", "Try it with Chess")
        description: i18nc("@info", "The chess game of macOS comes with macOS Support.")
        enabled: page.usable && !page.working
        buttonText: i18nc("@action:button", "Open")
        onButtonClicked: mac.openDemo()
    }
    ButtonCard {
        objectName: "stopMacApps"
        Layout.fillWidth: true
        visible: page.info.running === true
        iconName: "process-stop"
        title: i18nc("@title", "Close all Mac apps")
        description: i18nc("@info", "Also frees the memory they use. Save your work first.")
        enabled: !page.working
        buttonText: i18nc("@action:button", "Close all")
        onButtonClicked: mac.stopAll()
    }

    SectionHeader { text: i18nc("@title:group", "What to expect") }
    Expander {
        searchId: "macos-works"
        iconName: "org.choutes.settings-status-ok"
        title: i18nc("@title", "What works")
        description: i18nc("@info", "Small and simple apps, mostly")
        ExpanderRow {
            title: i18nc("@title", "Simple apps")
            description: i18nc("@info", "VLC and LocalSend open, for example. Parts of an app can still be missing or look wrong.")
        }
        ExpanderRow {
            title: i18nc("@title", "Apps made for Intel Macs")
            description: i18nc("@info", "Files named Intel, x64 or Universal.")
        }
        ExpanderRow {
            title: i18nc("@title", "Memory")
            description: i18nc("@info", "An open Mac app can use more than 1 GB of memory. On a PC with little memory, open one at a time.")
        }
    }
    Expander {
        searchId: "macos-doesnt-work"
        iconName: "org.choutes.settings-status-error"
        title: i18nc("@title", "What doesn't work yet")
        description: i18nc("@info", "Most big apps")
        ExpanderRow {
            title: i18nc("@title", "Big apps")
            description: i18nc("@info", "Photoshop, Illustrator, Discord, Logic Pro, GarageBand and Xcode, for example.")
        }
        ExpanderRow {
            title: i18nc("@title", "Apps made for Apple silicon only")
            description: i18nc("@info", "Files named Apple silicon, arm64 or M1 can't run on this PC.")
        }
        ExpanderRow {
            title: i18nc("@title", "App Store and iCloud")
            description: i18nc("@info", "There is no App Store and no signing in with an Apple Account.")
        }
    }

    SectionHeader { text: i18nc("@title:group", "More") }
    ButtonCard {
        Layout.fillWidth: true
        iconName: "text-x-log"
        title: i18nc("@title", "Log")
        description: i18nc("@info", "What happened the last time a Mac app was installed or opened")
        enabled: page.info.data === true
        buttonText: i18nc("@action:button", "Open")
        onButtonClicked: mac.openLog()
    }
    ButtonCard {
        searchId: "macos-remove"
        objectName: "removeMacosSupport"
        Layout.fillWidth: true
        iconName: "edit-delete"
        title: i18nc("@title", "Remove macOS Support")
        description: i18nc("@info", "Frees about 2 GB. You can install it again here.")
        enabled: page.installed && !page.working
        buttonText: i18nc("@action:button", "Remove")
        onButtonClicked: { deleteFiles.checked = false; removeDialog.open() }
    }
    LinkCard {
        Layout.fillWidth: true
        iconName: "help-about"
        title: i18nc("@title", "Made with Darling")
        description: i18nc("@info", "macOS Support runs Mac apps with Darling, free software under the GPL 3. It is not made or supported by Apple.")
        url: "https://www.darlinghq.org"
    }

    ContentDialog {
        id: addDialog
        property string path: ""
        function openWith(file) { path = file; open() }
        title: i18nc("@title:window", "Install this Mac app?")
        text: i18nc("@info, %1 is a file name", "%1 will be installed for you only. Install Mac apps only from people you trust.",
                    path.split("/").pop())
        primaryText: i18nc("@action:button", "Install")
        onAccepted: mac.addFile(path)
    }

    ContentDialog {
        id: deleteDialog
        property var app: ({})
        function openFor(what) { app = what; open() }
        title: i18nc("@title:window, %1 is an app name", "Delete %1?", app.name || "")
        text: i18nc("@info", "The app goes away. Files you made with it stay.")
        primaryText: i18nc("@action:button", "Delete")
        onAccepted: mac.deleteApp(app.id)
    }

    ContentDialog {
        id: removeDialog
        title: i18nc("@title:window", "Remove macOS Support?")
        text: i18nc("@info", "Mac apps close now and stop opening until you install it again.")
        primaryText: i18nc("@action:button", "Remove")
        onAccepted: mac.remove(deleteFiles.checked)
        NetworkCheckBox {
            id: deleteFiles
            Layout.topMargin: Theme.s4
            text: i18nc("@option:check", "Also delete my Mac apps and their files")
        }
    }
}
