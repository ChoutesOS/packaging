#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Every app shows its official icon: only ChoutesOS's own apps have icons of ChoutesOS.

An icon theme wins over the icon that an app installs, so a theme with restyled app icons
hides the official ones. This takes the restyled icons of other apps out of the base theme,
so the lookup goes on to the icon of the app itself (the hicolor theme, where packages,
Flatpak and AppImage apps put it). What stays in the theme:

  - names that describe a thing and not an app (accessories-calculator, preferences-system);
  - the parts of the desktop, which ChoutesOS gives its own names (choutes-desktop-names);
  - folders, file types, devices, actions and the status icons of the system itself.

It also makes the hidden themes Choutes-extra and Choutes-extra-dark: the file types, devices
and actions of the Papirus package without its app icons. Nothing of Papirus is copied; its
folders are linked.

  choutes-official-icons.py ICONS_DIR    prints the names it removed, one on each line
  choutes-official-icons.py --test
"""
import re
import shutil
import sys
from pathlib import Path

# Words of the icon naming specification that start the name of a thing, never of an app.
GENERIC = re.compile(
    r"(accessories|applications?|audio|default|dialog|document|drive|edit|emblem|emoji|find|folder"
    r"|graphics|help|image|input|internet|mail|media|multimedia|network|office|package|preferences"
    r"|printer|security|system|text|tools|user|utilities|video|view|x-office)(-[A-Za-z0-9]+)*")
# Names with such a first word that are an app, or the settings of another desktop.
NOT_GENERIC = re.compile(
    r"application-(vidiot|x-.*)|audio-recorder|internet-archive|media-player-.*|network-manager"
    r"|preferences-(ubuntu|tweaks|web-browser-identification).*|printer-driver-.*|system-config-.*")
# Single words that the desktop and its settings ask for.
WORDS = set("""
accessibility application-vnd.iccprofile applets-screenshooter applets-template battery bluetooth
bluetooth-active bluetooth-inactive bookmarks-organize calculator calendar camera camera-photo
camera-web clock color color-management color-picker colors contacts debug-run desktop
device-notifier display documentation fonts info keyboard language locale lock lock-screen
map-globe mark-location-symbolic mediacontrol monitor mouse nocover notifications password
passwords photo plasma plasma-search podcast preferences rss scanner script-error show-background
start-here start-here-kde start-here-kde-plasma terminal time users wallpaper
weather web-browser window-duplicate
""".split())
# The apps and parts of the desktop, as org.kde.NAME or NAME: the apps of BY_WHAT_THEY_DO in
# choutes-desktop-names, and the parts that have no launcher of their own.
DESKTOP = set("""
ark baloo discover dolphin dragonplayer drkonqi elisa emojier filelight gwenview haruna
isoimagewriter kaccess kamoso kate kcalc kcharselect kcolorchooser kdeconnect kded5 kded6 kde-gtk-config
kdialog kfind kgpg khelpcenter kinfocenter kleopatra klipper kmag kmenuedit kmix kmousetool
knetattach konsole krdc krfb krunner kruler ksmserver ksysguard ksystemlog kwalletmanager
kwalletmanager5 kwin kwrite okular partitionmanager plasmashell skanlite skanpage spectacle
sweeper systemmonitor systemsettings
""".split())
# Outside the app folders a theme has icons of the system, except for these: the tray icons of
# other apps, and the apps among the categories.
OTHER_APPS = re.compile(
    r"(arch-|blueberry|blueman|budgie-|bumblebee|caffeine|cinnamon-|clipit|clipman|cloudstatus|com\."
    r"|crow-translate|discord|dropboxstatus|ephy-|fcitx|firewall-applet|flameshot|haguichi|ibus"
    r"|ime-|kalarm|kget|knemo|konv_message|kpackagekit|ktorrent|liferea|manjaro|microsoft-edge"
    r"|mintupdate|motrix|my-caffeine|mymail|nemo-|obs-tray|onboard|optimus|org\.(?!kde\.(plasma|dolphin))"
    r"|pamac|pidgin|qbittorrent|quassel|revolt|riot|safeeyes|slack|solaar|steam_|telegram"
    r"|tomboy|transmission|uget|ulauncher|vlc|whiskermenu|wine$|wine-symbolic|wps-office|xfce|xfpm|xfsm"
    r"|yakuake|yum-indicator).*")

# The folders of the Papirus package with no app icons (its categories and panel folders have
# app names too), by size. Sizes from 64 up have no actions or status icons.
SMALL = ("actions", "devices", "emblems", "emotes", "mimetypes", "places", "status")
LARGE = ("devices", "mimetypes", "places")
PAPIRUS = {8: ("emblems",), 16: SMALL, 18: ("actions",), 22: SMALL + ("animations",),
           24: SMALL + ("animations",), 32: SMALL, 48: SMALL, 64: LARGE, 96: LARGE, 128: LARGE}
CONTEXT = {"actions": "Actions", "animations": "Animations", "devices": "Devices",
           "emblems": "Emblems", "emotes": "Emotes", "mimetypes": "MimeTypes",
           "places": "Places", "status": "Status"}


def stays_in_apps(name):
    """Whether an icon of an app folder is the theme's to give."""
    plain = name.removesuffix("-symbolic")
    if name in WORDS or plain in WORDS or plain.startswith("org.kde.plasma."):
        return True
    if plain.removeprefix("org.kde.") in DESKTOP or plain.startswith(("kdeconnect-", "org.kde.kdeconnect")):
        return True
    return bool(GENERIC.fullmatch(plain)) and not NOT_GENERIC.fullmatch(plain)


def stays(path):
    folder = path.parent.name
    if folder == "apps":
        return stays_in_apps(path.stem)
    return folder == "mimetypes" or not OTHER_APPS.fullmatch(path.stem)


def remove_restyled(icons):
    files = [p for p in icons.rglob("*.svg") if p.is_symlink() or p.is_file()]
    gone = {p for p in files if not stays(p)}
    real = {p.parent.resolve() / p.name for p in gone}
    # A name that stays may be a link to an icon that goes (calculator to an app's): it keeps
    # its picture as a file of its own. First all the copies, then the removal.
    copies = {}
    for link in files:
        if link.is_symlink() and link not in gone:
            step = link
            while step.is_symlink():
                step = step.parent.resolve() / step.readlink()
                step = step.parent.resolve() / step.name
                if step in real:
                    copies[link] = link.resolve()
                    break
    for link, target in copies.items():
        data = target.read_bytes()
        link.unlink()
        link.write_bytes(data)
    for path in gone:
        path.unlink(missing_ok=True)
    return sorted({p.stem for p in gone})


def extra_theme(icons, name, papirus, parent):
    theme = icons / name
    sections = []
    for size, folders in PAPIRUS.items():
        for scale in (1, 2) if 8 < size < 96 else (1,):
            box = f"{size}x{size}" + ("@2x" if scale == 2 else "")
            (theme / box).mkdir(parents=True, exist_ok=True)
            for folder in folders:
                (theme / box / folder).symlink_to(f"../../{papirus}/{size}x{size}/{folder}")
                kind = "Scale=2\nType=Fixed" if scale == 2 else "Type=Fixed"
                if size == 128:
                    kind = "MinSize=128\nMaxSize=512\nType=Scalable"
                sections.append((f"{box}/{folder}", f"Context={CONTEXT[folder]}\nSize={size}\n{kind}\n"))
    plain = [s for s, _ in sections if "@" not in s]
    scaled = [s for s, _ in sections if "@" in s]
    (theme / "index.theme").write_text(
        f"[Icon Theme]\nHidden=true\nName={name}\nComment=File types, devices and actions, without app icons\n"
        f"Inherits={parent}\nExample=folder\nDirectories={','.join(plain)}\n"
        f"ScaledDirectories={','.join(scaled)}\n\n" + "\n".join(f"[{s}]\n{body}" for s, body in sections))


def test():
    import tempfile
    for name in ("steam", "com.valvesoftware.Steam", "discord", "firefox", "vlc", "gimp", "spotify", "helium",
                 "libreoffice-writer", "libreoffice-startcenter", "com.obsproject.Studio", "gnome-disks",
                 "org.gnome.Settings-symbolic", "web-discord", "system-config-printer", "krita", "kdenlive",
                 "steam-symbolic", "media-player-banshee", "plasmagik", "zoom", "virtualbox"):
        assert not stays_in_apps(name), name
    for name in ("accessories-calculator", "preferences-system", "preferences-desktop-theme", "help-about",
                 "org.kde.konsole", "konsole", "kate", "systemsettings", "org.kde.plasma.clipboard", "bluetooth",
                 "start-here-kde", "application-pdf", "kdeconnect", "x-office-calendar", "utilities-terminal-symbolic"):
        assert stays_in_apps(name), name
    for name in ("steam_tray_mono", "discord-tray-muted", "wine", "org.gnome.Boxes"):
        assert OTHER_APPS.fullmatch(name), name
    for name in ("battery-full", "audio-volume-high", "klipper", "start-here", "org.kde.plasma.weather", "window-new"):
        assert not OTHER_APPS.fullmatch(name), name
    with tempfile.TemporaryDirectory() as tmp:
        base, dark = Path(tmp, "a/scalable/apps"), Path(tmp, "b")
        base.mkdir(parents=True)
        dark.mkdir()
        (dark / "scalable").symlink_to("../a/scalable")
        (base / "steam.svg").write_text("steam")
        (base / "qalculate.svg").write_text("sum")
        (base / "gnome-calculator.svg").symlink_to("qalculate.svg")
        (base / "accessories-calculator.svg").symlink_to("gnome-calculator.svg")
        assert remove_restyled(Path(tmp)) == ["gnome-calculator", "qalculate", "steam"]
        assert [p.name for p in base.iterdir()] == ["accessories-calculator.svg"]
        assert (base / "accessories-calculator.svg").read_text() == "sum"
    print("choutes-official-icons: all tests passed")


if __name__ == "__main__":
    if sys.argv[1:] == ["--test"]:
        test()
    elif len(sys.argv) == 2:
        root = Path(sys.argv[1])
        print("\n".join(remove_restyled(root)))
        extra_theme(root, "Choutes-extra", "Papirus", "breeze,hicolor")
        extra_theme(root, "Choutes-extra-dark", "Papirus-Dark", "breeze-dark,hicolor")
    else:
        sys.exit(__doc__)
