/*
    Background of the ChoutesOS applications since 5.5.14, as on the ChoutesOS login and lock
    screens: black rust-glass over the blurred desktop (dark, Jan 2027) or Choutes Day Lock (light), the blurred login backgrounds
    of choutes-plasma-theme (without the logo, which looked like a button behind the cards),
    behind the see-through glass of rust-glass. Without those pictures it
    is the same night (or day) as a soft gradient. The background never moves by itself: an idle
    window costs no drawing time, also on older computers (pack 157 removed an animated glow).
    When the window opens, its parts come in as the cards of the lock screen do (rust-glass):
    they rise a little and grow to their size with a spring, one after the other.
    SPDX-License-Identifier: GPL-3.0-or-later
*/
import QtQuick

Item {
    id: backdrop
    anchors.fill: parent
    z: -1

    property bool dark: theme.dark      // Setup sets it: Setup is always dark
    property bool entrance: true
    // Jan 2027: dark rust-glass is see-through black (80 %) over the desktop the compositor
    // blurs (theme.see); solid black without the blur, with rust-glass off or in Setup
    readonly property color night: theme.see && !setupLook ? "#CC000000" : "#000000"
    property bool setupLook: false      // Setup sets it

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: backdrop.dark ? backdrop.night : "#F4F1FA" }
            GradientStop { position: 0.55; color: backdrop.dark ? backdrop.night : "#EEEAF6" }
            GradientStop { position: 1; color: backdrop.dark ? backdrop.night : "#E7E2F1" }
        }
    }
    // the Rust-glass effect off in Settings: the plain window colour of Settings
    Rectangle {
        anchors.fill: parent
        visible: !theme.glass
        color: theme.c.bg
    }
    Image {
        anchors.fill: parent
        source: backdrop.dark ? "file:///usr/share/sddm/themes/choutes/background-blur.jpg"
                              : "file:///usr/share/sddm/themes/choutes/background-light-blur.jpg"
        sourceSize.width: Math.max(1, width)
        sourceSize.height: Math.max(1, height)
        fillMode: Image.PreserveAspectCrop
        horizontalAlignment: Image.AlignRight
        smooth: true
        // with rust-glass off in Settings the window is a plain colour; dark windows are
        // plain black (Dec 2026), so the purple login picture shows only behind light ones
        visible: status === Image.Ready && theme.glass && !backdrop.dark
    }

    // --- The entrance (rust-glass): every other part of the window rises into place ------------
    Component {
        id: rise
        SequentialAnimation {
            id: anim
            property Item item
            property int order: 0
            property Translate lift
            property Scale grow
            PauseAnimation { duration: Math.min(anim.order, 3) * 55 }
            ParallelAnimation {
                NumberAnimation { target: anim.lift; property: "y"; to: 0; duration: 380; easing.type: Easing.OutBack; easing.overshoot: 1.1 }
                NumberAnimation { target: anim.grow; property: "xScale"; to: 1; duration: 380; easing.type: Easing.OutBack; easing.overshoot: 1.5 }
                NumberAnimation { target: anim.grow; property: "yScale"; to: 1; duration: 380; easing.type: Easing.OutBack; easing.overshoot: 1.5 }
            }
            ScriptAction {
                script: {
                    anim.item.transform = [];
                    anim.lift.destroy();
                    anim.grow.destroy();
                    anim.destroy();
                }
            }
        }
    }
    Component { id: liftMaker; Translate { y: 18 } }
    Component { id: growMaker; Scale { xScale: 0.97; yScale: 0.97 } }

    NumberAnimation {
        id: fade
        target: backdrop.parent
        property: "opacity"
        from: 0
        to: 1
        duration: 240
        easing.type: Easing.OutCubic
    }

    function enter() {
        var order = 0;
        var kids = backdrop.parent.children;
        for (var i = 0; i < kids.length; i++) {
            var kid = kids[i];
            // Only the plain parts of the window; a part with its own transform keeps it.
            if (kid === backdrop || !kid.visible || kid.width <= 0 || kid.transform.length > 0)
                continue;
            var lift = liftMaker.createObject(kid);
            var grow = growMaker.createObject(kid, { "origin.x": kid.width / 2, "origin.y": kid.height / 2 });
            kid.transform = [grow, lift];
            rise.createObject(backdrop, { item: kid, order: order, lift: lift, grow: grow }).start();
            order++;
        }
    }

    Component.onCompleted: {
        if (!backdrop.entrance || !backdrop.parent || theme.motion === 0)
            return;
        fade.start();
        if (theme.glass)
            Qt.callLater(backdrop.enter);
    }
}
