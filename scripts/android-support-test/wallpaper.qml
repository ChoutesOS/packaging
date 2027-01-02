// The wallpaper of the test PC, which has no taskbar and no desktop of its own.
import QtQuick
import org.kde.layershell as LayerShell

Window {
    visible: true
    width: Screen.width
    height: Screen.height
    LayerShell.Window.layer: LayerShell.Window.LayerBackground
    LayerShell.Window.exclusionZone: -1
    LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityNone
    Image {
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        source: "file:///usr/share/wallpapers/Choutes-Dusk/contents/images/1920x1080.jpg"
    }
}
