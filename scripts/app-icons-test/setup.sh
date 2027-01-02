#!/usr/bin/env bash
# Inside the VM: Plasma, real apps of every kind, and the theme before the change.
sudo sed -i '/^#\[multilib\]/,/^#Include/s/^#//' /etc/pacman.conf
sudo pacman -Sy --noconfirm archlinux-keyring > /dev/null
p() { sudo pacman -Su --noconfirm --needed "$@" > /tmp/pacman.log 2>&1; echo "pacman: $? ($1 ...)"; grep -i "^error" /tmp/pacman.log | head; }
p plasma-desktop plasma-workspace kwin sddm dolphin konsole systemsettings breeze papirus-icon-theme \
  inter-font ttf-jetbrains-mono noto-fonts mesa xorg-server xorg-xwayland kactivitymanagerd kglobalacceld qt6-tools \
  kirigami-addons ocean-sound-theme xdg-desktop-portal-kde plasma-nm networkmanager plasma-pa pipewire-pulse \
  wireplumber krunner kdeplasma-addons plasma-integration kiconthemes layer-shell-qt qt6-multimedia-ffmpeg qt6-5compat \
  qt6-websockets plasma5support powerdevil bluez-qt kitemmodels plasma-activities-stats gtk3 flatpak
p firefox discord vlc gimp
p obs-studio libreoffice-fresh blender inkscape thunderbird audacity krita chromium
p steam lib32-mesa vulkan-swrast
sudo pacman-key --add ~/choutes.gpg > /dev/null 2>&1
while read -r line; do sudo pacman-key --lsign-key "${line%%:*}" > /dev/null 2>&1; done < ~/choutes-trusted
printf "\n[choutes]\nServer = https://packages.choutes.com/\$arch\n" | sudo tee -a /etc/pacman.conf > /dev/null
sudo pacman -Sy > /dev/null 2>&1; pacman -Slq choutes | tr '\n' ' '; echo
for n in choutes-wallpapers choutes-task-manager; do
  sudo pacman -S --noconfirm --needed "$n" > /tmp/choutes.log 2>&1; echo "$n: $?"; grep -i "^error" /tmp/choutes.log | head -3
done
sudo pacman -Udd --noconfirm ~/choutes-decoration-*.pkg.tar.zst ~/choutes-motion-*.pkg.tar.zst ~/choutes-plasma-theme-*.pkg.tar.zst 2>&1 | tail -3
sudo pacman -U --noconfirm ~/choutes-app-base-*.pkg.tar.zst ~/choutes-store-*.pkg.tar.zst > /tmp/apps.log 2>&1; echo "choutes-apps: $?"; grep -i "^error\|conflict" /tmp/apps.log | head -5
command -v choutes-store || sudo pacman -Udd --noconfirm ~/choutes-app-base-*.pkg.tar.zst ~/choutes-store-*.pkg.tar.zst 2>&1 | tail -3
sudo flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
for f in org.telegram.desktop com.github.tchx84.Flatseal com.spotify.Client; do
  sudo flatpak install -y --noninteractive flathub "$f" > /tmp/flatpak.log 2>&1; echo "flatpak $f: $?"; tail -1 /tmp/flatpak.log
done
# The apps of the test on the taskbar and in Start, at the first sign in.
layout=/usr/share/plasma/look-and-feel/org.choutes.desktop/contents/layouts/org.kde.plasma.desktop-layout.js
apps="steam discord firefox vlc gimp libreoffice-writer com.obsproject.Studio blender org.inkscape.Inkscape com.spotify.Client org.telegram.desktop com.github.tchx84.Flatseal org.mozilla.Thunderbird chromium helium org.kde.krita audacity"
pins="" favs=""
for a in ${apps}; do
  for d in /usr/share/applications /var/lib/flatpak/exports/share/applications; do
    [[ -e "$d/$a.desktop" ]] && { pins+=",applications:$a.desktop"; favs+=",$a.desktop"; echo "app $a: $(grep -m1 ^Icon= "$d/$a.desktop")"; break; }
  done || true
done
ls /usr/share/applications | tr '\n' ' '; echo
echo "applications:org.kde.dolphin.desktop${pins}" > ~/pins
sudo python3 - "$layout" "$pins" "$favs" <<'PY'
import re, sys
path, pins, favs = sys.argv[1:]
text = open(path).read()
text, a = re.subn(r'writeConfig\("launchers",[^;]*;', f'writeConfig("launchers", "applications:org.kde.dolphin.desktop{pins}");', text)
text, b = re.subn(r'writeConfig\("favorites",[^;]*;', f'writeConfig("favorites", "org.kde.dolphin.desktop{favs}");', text)
open(path, "w").write(text); print("layout:", a, b)
PY
sudo timedatectl set-timezone Asia/Kuala_Lumpur
printf "KWIN_COMPOSE=O2\nKWIN_EFFECTS_FORCE_ANIMATIONS=1\n" | sudo tee -a /etc/environment > /dev/null
sudo mkdir -p /etc/sddm.conf.d
printf "[Autologin]\nUser=tester\nSession=plasma\n" | sudo tee /etc/sddm.conf.d/99-test.conf > /dev/null
mkdir -p ~/.config
printf "[KDE]\nLookAndFeelPackage=org.choutes.desktop\n" > ~/.config/kdeglobals
printf "[Daemon]\nAutolock=false\nLockOnResume=false\n" > ~/.config/kscreenlockerrc
printf "[Plugins]\nblurEnabled=true\n" > ~/.config/kwinrc
sudo systemctl enable sddm NetworkManager 2> /dev/null; sudo systemctl set-default graphical.target 2> /dev/null
df -h / | tail -1; command -v kiconfinder6 choutes-task-manager choutes-store
