#!/usr/bin/env bash
# The disk of a test PC for Android Support: the Choutes Kernel, the firewall on, a plain
# desktop session (KWin) that runs guest.sh, and Settings when its package is given.
# Run in a privileged archlinux container.
# Usage: make-image.sh SOURCE_DIR OUT_DIR [SETTINGS_PACKAGE_DIR]
set -euo pipefail
SRC="$1"; OUT="$2"; PKGS="${3:-}"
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
packages=(base linux-choutes ufw sudo polkit kwin plasma-integration breeze-icons noto-fonts mesa pipewire-pulse wireplumber kdialog)
# the colors of ChoutesOS Dark
mkdir -p /tmp/theme && pacman -Swdd --noconfirm --cachedir /tmp/theme choutes-plasma-theme | tail -1
[[ -n "${PKGS}" ]] && packages+=("${deps[@]}")
echo "== packages"
pacstrap -c -G "${R}" "${packages[@]}" > /tmp/pacstrap.log 2>&1 || { tail -40 /tmp/pacstrap.log; exit 1; }
cp -a /etc/pacman.conf /etc/pacman.d "${R}/etc/"
cp -a /var/lib/pacman/sync "${R}/var/lib/pacman/"
pacman -r "${R}" -Q linux-choutes kwin systemd ufw

echo "== Settings and its helpers"
if [[ -n "${PKGS}" ]]; then
  mkdir -p /tmp/none
  pacman -r "${R}" --cachedir /tmp/none -Udd --noconfirm --overwrite '*' "${PKGS}"/choutes-system-settings-[0-9]*.pkg.tar.zst | tail -2
fi
install -Dm755 -t "${R}/usr/libexec/choutes-settings/" "${APP}/data/libexec/android" "${APP}/data/libexec/android-support"
install -Dm644 -t "${R}/usr/share/polkit-1/actions/" "${APP}/data/polkit/org.choutes.settings.androidsupport.policy"
install -Dm644 "${SRC}/packages/choutes-apps/choutes-pacman-token.sh" "${R}/usr/lib/choutes/pacman-token.sh"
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
cp /apk/*.apk "${R}/opt/test/"
cat > "${R}/home/tester/.bash_profile" <<'PROFILE'
if [[ "$(tty)" == /dev/tty1 && ! -e /tmp/started ]]; then
  touch /tmp/started
  export XDG_CURRENT_DESKTOP=KDE XDG_SESSION_TYPE=wayland QT_QPA_PLATFORMTHEME=kde
  exec kwin_wayland --drm --no-lockscreen --exit-with-session /opt/test/guest.sh > /tmp/kwin.log 2>&1
fi
PROFILE
install -d -o 1000 -g 1000 "${R}/home/tester/.config"
printf '[Icons]\nTheme=breeze-dark\n[General]\nColorScheme=ChoutesDark\n' > "${R}/home/tester/.config/kdeglobals"
bsdtar -xOf "$(ls /tmp/theme/choutes-plasma-theme-*.pkg.tar.zst | head -1)" usr/share/color-schemes/ChoutesDark.colors |
  sed '/^\[General\]/,/^\[/ { /^\[General\]/d; /^\[/!d }' >> "${R}/home/tester/.config/kdeglobals"
echo 'de_DE.UTF-8 UTF-8' >> "${R}/etc/locale.gen" && arch-chroot "${R}" locale-gen | tail -2
chown -R 1000:1000 "${R}/home/tester"

cp "$(ls -d "${R}"/usr/lib/modules/*/vmlinuz | head -1)" "${OUT}/vmlinuz"
truncate -s 24G "${OUT}/disk.img"
mkfs.ext4 -q -F -d "${R}" "${OUT}/disk.img"
du -sh "${R}" "${OUT}/disk.img"
