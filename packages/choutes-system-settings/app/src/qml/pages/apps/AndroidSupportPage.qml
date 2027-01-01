// SPDX-License-Identifier: GPL-3.0-or-later
// Apps > Android Support: Android apps on ChoutesOS, through Waydroid.
// It is downloaded from here, never part of the system: Install with its
// progress, then start and stop Android, add an .apk file, open and remove
// Android apps, and uninstall all of it, with or without the user's files.
import QtQuick
import QtQuick.Layouts
import org.choutes.settings

PageScaffold {
    id: page

    crumbs: [{ text: i18nc("@title settings category", "Apps"), target: "apps" },
             { text: i18nc("@title settings page", "Android Support") }]

    readonly property var info: AndroidSupport.info
    readonly property bool installed: info.installed === true
    readonly property bool running: info.running === true
    readonly property string problem: info.problem || ""
    readonly property string busy: AndroidSupport.busy
    readonly property bool working: busy !== ""
    readonly property var apps: info.apps || []
    readonly property bool hasResult: AndroidSupport.result.startsWith("failed:")
                                      || ["done:install", "done:uninstall", "done:add"].includes(AndroidSupport.result)
    readonly property string why: AndroidSupport.result.startsWith("failed:") ? AndroidSupport.result.split(":")[2] : ""

    // the app Android asks about; it leaves the list once Android has removed it
    property string removing
    Timer {
        id: removal
        property int ticks
        interval: 2000
        repeat: true
        onTriggered: {
            if (page.working)
                return
            AndroidSupport.refresh()
            if (++ticks > 30 || !page.apps.some(app => app.package === page.removing)) {
                page.removing = ""
                stop()
            }
        }
    }

    // Android may have been used since this page was last open
    Component.onCompleted: AndroidSupport.refresh()

    function failure(why) {
        switch (why) {
        case "cpu": return i18nc("@info", "The processor of this PC is too old to run Android.")
        case "kernel": return i18nc("@info", "This PC started with a kernel that can't run Android. Update ChoutesOS, restart, then try again.")
        case "disk": return i18nc("@info", "There isn't enough free space. Android Support needs 5 GB. Free up some space, then try again.")
        case "packages":
        case "download": return i18nc("@info", "The download stopped. Check your internet connection, then try again.")
        case "busy": return i18nc("@info", "Android is still in use. Restart this PC, then try again.")
        case "data": return i18nc("@info", "Android Support was removed, but some of its files could not be deleted.")
        case "start": return i18nc("@info", "Android did not start. Restart this PC, then try again.")
        case "stop": return i18nc("@info", "Android did not stop. Restart this PC to stop it.")
        case "file": return i18nc("@info", "This file is not an Android app, or it is damaged. Download it again.")
        case "bundle": return i18nc("@info", "This file holds an app in several parts, which can't be installed here. Look for a single .apk file of the same app.")
        case "arm": return i18nc("@info", "This app is made only for phone processors (ARM). Look for a version for x86_64, or for all devices.")
        case "app": return i18nc("@info", "Android did not accept this change. Open Android to see why.")
        case "slow": return i18nc("@info", "Android is taking too long to answer. Stop it, then try again.")
        }
        return i18nc("@info", "Try again. If it keeps failing, restart this PC first.")
    }

    Text {
        Layout.fillWidth: true
        Layout.bottomMargin: Theme.s4
        text: i18nc("@info", "Use Android apps next to your other apps, each in its own window and in the Start menu.")
        font: Theme.body
        color: Theme.textSecondary
        wrapMode: Text.Wrap
    }

    InfoBar {
        objectName: "androidProblem"
        Layout.fillWidth: true
        open: AndroidSupport.loaded && page.problem !== ""
        closable: false
        severity: "warning"
        title: i18nc("@title", "This PC can't run Android")
        message: page.failure(page.problem)
    }

    InfoBar {
        objectName: "androidResult"
        Layout.fillWidth: true
        open: page.hasResult
        severity: page.why === "canceled" ? "informational"
                : AndroidSupport.result.startsWith("failed:") ? "error" : "success"
        title: page.why === "canceled" ? i18nc("@title", "Installation canceled")
             : AndroidSupport.result.startsWith("failed:") ? i18nc("@info", "That didn't work")
             : i18nc("@action:button", "Done")
        message: page.why === "canceled" ? i18nc("@info", "Nothing was left on this PC.")
               : AndroidSupport.result === "done:install" ? i18nc("@info", "Android Support is ready. Add an app to begin.")
               : AndroidSupport.result === "done:uninstall" ? i18nc("@info", "Android Support was removed. You can install it again here at any time.")
               : AndroidSupport.result === "done:add" ? i18nc("@info", "The app is installed. It is also in the Start menu.")
               : page.failure(page.why)
        onClosed: {
            AndroidSupport.clearResult()
            // closing it broke the binding
            open = Qt.binding(() => page.hasResult)
        }
    }

    Card {
        id: main
        objectName: "androidSupport"
        searchId: "android-support"
        Layout.fillWidth: true
        iconName: "org.choutes.settings-android"
        iconFallback: "phone"
        title: i18nc("@title settings page", "Android Support")
        description: !AndroidSupport.loaded ? i18nc("@info", "Checking…")
                   : page.busy === "install"
                     ? (AndroidSupport.step === "download" && AndroidSupport.total > 0
                        ? i18nc("@info %1 is 1 or 2, %2 and %3 are sizes in MB", "Downloading, part %1 of 2: %2 of %3 MB",
                                AndroidSupport.part, Math.round(AndroidSupport.received), Math.round(AndroidSupport.total))
                        : AndroidSupport.step === "setup" ? i18nc("@info", "Setting up Android…")
                        : i18nc("@info", "Getting ready…"))
                   : page.busy === "uninstall" ? i18nc("@info", "Removing…")
                   : page.busy === "start" || !page.running && (page.busy === "open" || page.busy === "launch" || page.busy === "add")
                     ? i18nc("@info", "Starting Android… This can take a minute.")
                   : page.busy === "stop" ? i18nc("@info", "Stopping Android…")
                   : !page.installed ? i18nc("@info", "Download about 1.1 GB. It takes about 2.5 GB on this PC.")
                   : page.running ? i18nc("@info", "Android is running")
                   : i18nc("@info", "Android is stopped. It starts when you open an Android app.")

        RowLayout {
            anchors.verticalCenter: parent ? parent.verticalCenter : undefined
            spacing: Theme.s3
            ProgressBar {
                visible: page.busy === "install" || page.busy === "uninstall" || page.busy === "start" || page.busy === "stop"
                Layout.preferredWidth: 140
                indeterminate: page.busy !== "install" || AndroidSupport.step !== "download" || AndroidSupport.total <= 0
                value: AndroidSupport.total > 0 ? AndroidSupport.received / AndroidSupport.total : 0
            }
            Button {
                objectName: "installAndroid"
                visible: AndroidSupport.loaded && !page.installed && !page.working
                enabled: page.problem === ""
                accent: true
                text: i18nc("@action:button", "Install")
                Accessible.description: main.title
                onClicked: AndroidSupport.install()
            }
            Button {
                objectName: "cancelAndroid"
                visible: page.busy === "install"
                text: i18nc("@action:button", "Cancel")
                onClicked: AndroidSupport.cancel()
            }
            Button {
                objectName: "startAndroid"
                visible: page.installed && !page.working
                text: page.running ? i18nc("@action:button", "Stop") : i18nc("@action:button", "Start")
                Accessible.description: main.title
                onClicked: page.running ? AndroidSupport.stop() : AndroidSupport.start()
            }
        }
    }

    Text {
        Layout.fillWidth: true
        Layout.topMargin: Theme.s3
        visible: AndroidSupport.loaded && page.busy === "install"
        text: i18nc("@info", "You can keep using this PC. Keep Settings open until it is done.")
        font: Theme.caption
        color: Theme.textSecondary
        wrapMode: Text.Wrap
    }

    SectionHeader {
        visible: page.installed
        text: i18nc("@title:group", "Android apps")
    }
    ButtonCard {
        objectName: "addAndroidApp"
        Layout.fillWidth: true
        visible: page.installed
        iconName: "list-add"
        title: i18nc("@title", "Add an app")
        description: page.busy === "add" && page.running ? i18nc("@info", "Installing…")
                   : i18nc("@info", "Choose an .apk file you downloaded. Only install apps from sources you trust.")
        enabled: !page.working
        accent: true
        buttonText: i18nc("@action:button", "Choose file")
        onButtonClicked: AndroidSupport.chooseApp()
    }
    Repeater {
        model: page.installed ? page.apps : []
        delegate: Card {
            id: row
            required property var modelData
            Layout.fillWidth: true
            iconSource: modelData.icon ? "file://" + modelData.icon : ""
            iconFallback: "application-x-executable"
            title: modelData.name
            description: page.removing === modelData.package ? i18nc("@info", "Android asks you to confirm in its own window.") : ""
            Row {
                spacing: Theme.s3
                Button {
                    text: i18nc("@action:button", "Open")
                    enabled: !page.working
                    Accessible.description: row.title
                    onClicked: AndroidSupport.launch(row.modelData.package)
                }
                Button {
                    text: i18nc("@action:button", "Remove")
                    enabled: !page.working
                    Accessible.description: row.title
                    onClicked: {
                        page.removing = row.modelData.package
                        removal.ticks = 0
                        removal.start()
                        AndroidSupport.remove(row.modelData.package)
                    }
                }
            }
        }
    }

    SectionHeader {
        visible: page.installed
        text: i18nc("@title:group", "More options")
    }
    ButtonCard {
        objectName: "openAndroid"
        Layout.fillWidth: true
        visible: page.installed
        iconName: "org.choutes.settings-phone"
        title: i18nc("@title", "Android screen")
        description: i18nc("@info", "The whole Android screen, with its own settings and browser")
        enabled: !page.working
        buttonText: i18nc("@action:button", "Open")
        onButtonClicked: AndroidSupport.open()
    }
    ButtonCard {
        objectName: "uninstallAndroid"
        Layout.fillWidth: true
        visible: page.installed
        iconName: "edit-delete"
        title: i18nc("@title", "Uninstall Android Support")
        description: i18nc("@info", "Frees its space on this PC. You can install it again here.")
        enabled: !page.working
        buttonText: i18nc("@action:button", "Uninstall")
        onButtonClicked: { deleteFiles.checked = false; uninstallDialog.open() }
    }

    SectionHeader { text: i18nc("@title:group", "Good to know") }
    Repeater {
        model: [
            i18nc("@info", "Google Play and Google's own apps are not included. Apps that need them may not work."),
            i18nc("@info", "Apps made only for phone processors (ARM) don't run on this PC."),
            page.info.graphics === "processor"
                ? i18nc("@info", "Android can't use the graphics card of this PC, so the processor draws its apps. Games will be slow.") : "",
            page.info.memoryGB > 0 && page.info.memoryGB < 4.5
                ? i18nc("@info", "Android uses about 1.5 GB of memory while it runs. Stop it when you don't need it.") : ""
        ].filter(line => line !== "")
        delegate: Text {
            required property string modelData
            Layout.fillWidth: true
            Layout.bottomMargin: Theme.s3
            text: modelData
            font: Theme.body
            color: Theme.textSecondary
            wrapMode: Text.Wrap
        }
    }

    ContentDialog {
        id: uninstallDialog
        title: i18nc("@title:window", "Uninstall Android Support?")
        primaryText: i18nc("@action:button", "Uninstall")
        text: i18nc("@info", "Android apps stop opening and leave the Start menu. They come back if you install it again, unless you delete them now.")
        onAccepted: AndroidSupport.uninstall(deleteFiles.checked)
        NetworkCheckBox {
            id: deleteFiles
            Layout.topMargin: Theme.s4
            text: i18nc("@option:check", "Also delete my Android apps and their files")
            // once ticked there is no way back, so Enter alone does not answer
            Keys.onReturnPressed: {}
            Keys.onEnterPressed: {}
        }
    }
}
