// SPDX-License-Identifier: GPL-3.0-or-later
// The bar at the top of a page whose part isn't on this PC yet, with an
// Install button that gets it (see InstallButton). When installing fails,
// it says why and the button tries again.
//
//   InstallBar {
//       open: !access.screenReaderInstalled
//       title: i18n("The screen reader isn't installed")
//       packages: ["orca"]
//   }
import QtQuick

InfoBar {
    id: bar

    property alias packages: button.packages
    // what the part does, shown before installing
    property string about: i18nc("@info", "Install it here. ChoutesOS downloads it, so stay connected to the internet.")

    severity: button.error !== "" ? "error" : "informational"
    closable: false
    message: button.error !== "" ? i18nc("@info %1 is the reason", "It wasn't installed: %1", button.error)
                                 : about

    InstallButton { id: button }
}
