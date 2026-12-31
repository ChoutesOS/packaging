// SPDX-License-Identifier: GPL-3.0-or-later
// Install, for a part of ChoutesOS that this PC doesn't have yet: it
// downloads and installs `packages`, shows how far it got, and builds the
// page again once the part is there, so nobody needs the Terminal.
//
//   InstallButton { packages: ["orca"] }
import QtQuick
import org.choutes.settings

Row {
    id: root

    property alias packages: job.packages
    readonly property bool busy: job.busy
    readonly property string error: job.error

    spacing: Theme.s3

    PackageInstall {
        id: job
        onInstalled: Router.reloadPage()
    }

    ProgressBar {
        anchors.verticalCenter: parent.verticalCenter
        visible: job.busy
        width: 120
        indeterminate: job.percent < 0
        value: job.percent / 100
    }
    Text {
        anchors.verticalCenter: parent.verticalCenter
        visible: job.busy
        text: job.percent < 0 ? i18nc("@info", "Installing…")
                              : i18nc("@info %1 is a number", "Installing… %1 %", job.percent)
        font: Theme.caption
        color: Theme.textSecondary
    }
    Button {
        anchors.verticalCenter: parent.verticalCenter
        visible: !job.busy
        accent: true
        text: job.error !== "" ? i18nc("@action:button", "Try again") : i18nc("@action:button", "Install")
        onClicked: job.install()
    }
}
