#!/usr/bin/env bash
# The disk of a test PC for Android Support: the Choutes Kernel, the firewall on, a plain
# desktop session (KWin with the ChoutesOS theme, window decoration and glass) that runs guest.sh,
# and Settings. PACKAGE_DIR holds choutes-system-settings, choutes-plasma-theme, choutes-settings
# and choutes-pacman-token.sh. Run in a privileged archlinux container.
# Usage: make-image.sh SOURCE_DIR OUT_DIR PACKAGE_DIR
set -euo pipefail
SRC="$1"; OUT="$2"; PKGS="$3"
APP="${SRC}/packages/choutes-system-settings/app"
R=/tmp/rootfs
mkdir -p "${OUT}" "${R}"

pacman-key --init >/dev/null 2>&1
pacman-key --populate archlinux >/dev/null 2>&1
pacman-key --add "${SRC}/packages/choutes-keyring/choutes.gpg" >/dev/null 2>&1
while IFS=: read -r fpr _; do
  [[ -n "${fpr}" && "${fpr}" != \#* ]] && pacman-key --lsign-key "${fpr}" >/dev/null 2>&1
done < "${SRC}/packages/choutes-keyring/choutes-trusted"
# the container leaves out translations and locales
sed -i '/^NoExtract/d' /etc/pacman.conf
cat >> /etc/pacman.conf <<'CONF'

[choutes]
Server = https://packages.choutes.com/$arch
CONF
pacman -Syu --noconfirm --needed arch-install-scripts e2fsprogs >/dev/null

mapfile -t deps < <(bash -c "source '${SRC}/packages/choutes-system-settings/PKGBUILD'; printf '%s\n' \"\${depends[@]}\"")
packages=(base linux-choutes ufw sudo polkit kwin plasma-integration breeze-icons noto-fonts inter-font layer-shell-qt mesa pipewire-pulse wireplumber kdialog)
mapfile -t decoration < <(bash -c "source '${SRC}/packages/choutes-decoration/PKGBUILD'; printf '%s\n' \"\${depends[@]}\"")
packages+=("${deps[@]}" "${decoration[@]}")
echo "== packages"
pacstrap -c -G "${R}" "${packages[@]}" > /tmp/pacstrap.log 2>&1 || { tail -40 /tmp/pacstrap.log; exit 1; }
cp -a /etc/pacman.conf /etc/pacman.d "${R}/etc/"
cp -a /var/lib/pacman/sync "${R}/var/lib/pacman/"
pacman -r "${R}" -Q linux-choutes kwin systemd ufw

echo "== ChoutesOS packages, without what they depend on"
mkdir -p /tmp/none
pacman -r "${R}" --cachedir /tmp/none -Sdd --noconfirm --noscriptlet choutes-decoration choutes-wallpapers | tail -2
pacman -r "${R}" --cachedir /tmp/none -Udd --noconfirm --noscriptlet --overwrite '*' \
  "${PKGS}"/choutes-{system-settings,plasma-theme,settings}-[0-9]*.pkg.tar.zst | tail -2
install -Dm755 -t "${R}/usr/libexec/choutes-settings/" "${APP}/data/libexec/android" "${APP}/data/libexec/android-support"
install -Dm644 -t "${R}/usr/share/polkit-1/actions/" "${APP}/data/polkit/org.choutes.settings.androidsupport.policy"
install -Dm644 "${PKGS}/choutes-pacman-token.sh" "${R}/usr/lib/choutes/pacman-token.sh"
install -Dm644 "${SRC}/packages/choutes-release/os-release" "${R}/usr/share/choutes/os-release"

echo "== the test user, its desktop and the network"
systemd-machine-id-setup --root="${R}" >/dev/null 2>&1
arch-chroot "${R}" useradd -m -G wheel tester
echo 'tester ALL=(ALL) NOPASSWD: ALL' > "${R}/etc/sudoers.d/tester"
install -Dm644 /dev/stdin "${R}/etc/polkit-1/rules.d/00-test.rules" <<'RULES'
polkit.addRule(function(action, subject) { if (subject.user == "tester") return polkit.Result.YES; });
RULES
install -Dm644 /dev/stdin "${R}/etc/systemd/system/getty@tty1.service.d/autologin.conf" <<'UNIT'
[Service]
ExecStart=
ExecStart=-/usr/bin/agetty --autologin tester --noclear %I $TERM
UNIT
install -Dm644 /dev/stdin "${R}/etc/systemd/network/20-wired.network" <<'NET'
[Match]
Name=en*
[Network]
DHCP=yes
NET
echo 'KERNEL=="ttyS0", MODE="0666"' > "${R}/etc/udev/rules.d/99-test.rules"
echo '/dev/vda / ext4 rw 0 1' > "${R}/etc/fstab"
ln -sf /run/systemd/resolve/stub-resolv.conf "${R}/etc/resolv.conf"
sed -i 's/^ENABLED=.*/ENABLED=yes/' "${R}/etc/ufw/ufw.conf"
arch-chroot "${R}" systemctl enable systemd-networkd systemd-resolved ufw >/dev/null 2>&1
arch-chroot "${R}" systemctl mask serial-getty@ttyS0 systemd-networkd-wait-online >/dev/null 2>&1
install -Dm755 "${SRC}/scripts/android-support-test/guest.sh" "${R}/opt/test/guest.sh"
install -Dm644 "${SRC}/scripts/android-support-test/wallpaper.qml" "${R}/opt/test/wallpaper.qml"
cp /apk/*.apk "${R}/opt/test/"
cat > "${R}/home/tester/.bash_profile" <<'PROFILE'
if [[ "$(tty)" == /dev/tty1 && ! -e /tmp/started ]]; then
  touch /tmp/started
  export XDG_CURRENT_DESKTOP=KDE XDG_SESSION_TYPE=wayland QT_QPA_PLATFORMTHEME=kde
  export KWIN_COMPOSE=O2   # without a graphics card KWin would draw without blur
  exec kwin_wayland --drm --no-lockscreen --exit-with-session /opt/test/guest.sh > /tmp/kwin.log 2>&1
fi
PROFILE
install -d -o 1000 -g 1000 "${R}/home/tester/.config"
cfg="${R}/home/tester/.config"
printf '[Icons]\nTheme=Choutes\n[KDE]\nwidgetStyle=Klassy\n[General]\nColorScheme=ChoutesDark\n' > "${cfg}/kdeglobals"
sed '/^\[General\]/,/^\[/ { /^\[General\]/d; /^\[/!d }' "${R}/usr/share/color-schemes/ChoutesDark.colors" >> "${cfg}/kdeglobals"
printf '[Plugins]\nblurEnabled=true\n' > "${cfg}/kwinrc"
# Settings is a window in the middle of the screen, always in the same place (see click in guest.sh)
cat > "${cfg}/kwinrulesrc" <<'RULES'
[1]
Description=Settings
wmclass=org.choutes.settings
wmclassmatch=2
types=1
position=160,100
positionrule=2
size=1280,800
sizerule=2
maximizehoriz=false
maximizehorizrule=2
maximizevert=false
maximizevertrule=2

[General]
count=1
rules=1
RULES
echo 'de_DE.UTF-8 UTF-8' >> "${R}/etc/locale.gen" && arch-chroot "${R}" locale-gen | tail -2
chown -R 1000:1000 "${R}/home/tester"

cp "$(ls -d "${R}"/usr/lib/modules/*/vmlinuz | head -1)" "${OUT}/vmlinuz"
truncate -s 24G "${OUT}/disk.img"
mkfs.ext4 -q -F -d "${R}" "${OUT}/disk.img"
du -sh "${R}" "${OUT}/disk.img"
