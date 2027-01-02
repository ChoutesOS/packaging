#!/usr/bin/env bash
# The disk of a test PC for macOS Support: the Choutes Kernel, the ChoutesOS desktop, which
# starts guest.sh, Settings, and a package source on the disk with choutes-darling in it.
# Run in a privileged archlinux container.
# Usage: make-image.sh SOURCE_DIR OUT_DIR PACKAGE_DIR FILES_DIR
set -euo pipefail
SRC="$1"; OUT="$2"; PKGS="$3"; FILES="$4"
APP="${SRC}/packages/choutes-system-settings/app"
R=/tmp/rootfs
mkdir -p "${OUT}" "${R}"

pacman-key --init >/dev/null 2>&1
pacman-key --populate archlinux >/dev/null 2>&1
pacman-key --add "${SRC}/packages/choutes-keyring/choutes.gpg" >/dev/null 2>&1
while IFS=: read -r fpr _; do
  [[ -n "${fpr}" && "${fpr}" != \#* ]] && pacman-key --lsign-key "${fpr}" >/dev/null 2>&1
done < "${SRC}/packages/choutes-keyring/choutes-trusted"
cat >> /etc/pacman.conf <<'CONF'

[choutes]
Server = https://packages.choutes.com/$arch
CONF
pacman -Syu --noconfirm --needed arch-install-scripts e2fsprogs python >/dev/null

mapfile -t deps < <(bash -c "source '${SRC}/packages/choutes-system-settings/PKGBUILD'; printf '%s\n' \"\${depends[@]}\"")
packages=(base linux-choutes sudo polkit kwin xorg-xwayland plasma-integration breeze-icons noto-fonts mesa vulkan-swrast
          pipewire-pulse wireplumber kdialog desktop-file-utils choutes-plasma-theme plasma-desktop "${deps[@]}")
echo "== packages"
pacstrap -c -G "${R}" "${packages[@]}" > /tmp/pacstrap.log 2>&1 || { tail -40 /tmp/pacstrap.log; exit 1; }
cp -a /etc/pacman.conf /etc/pacman.d "${R}/etc/"
cp -a /var/lib/pacman/sync "${R}/var/lib/pacman/"
pacman -r "${R}" -Q linux-choutes kwin systemd

echo "== Settings, and where choutes-darling comes from"
mkdir -p /tmp/none
# Settings takes its place, as on ChoutesOS
pacman -r "${R}" -Q systemsettings >/dev/null 2>&1 && pacman -r "${R}" -Rdd --noconfirm systemsettings | tail -1
pacman -r "${R}" --cachedir /tmp/none -Udd --noconfirm --overwrite '*' "${PKGS}"/choutes-system-settings-[0-9]*.pkg.tar.zst | tail -2
pacman -r "${R}" --cachedir /tmp/none -Udd --noconfirm --overwrite '*' "${PKGS}"/choutes-plasma-theme-[0-9]*.pkg.tar.zst > /tmp/theme.log 2>&1 \
  || { tail -40 /tmp/theme.log; exit 1; }
tail -12 /tmp/theme.log
install -Dm644 -t "${R}/opt/test/repo/" "${PKGS}"/choutes-darling-[0-9]*.pkg.tar.zst
repo-add -q "${R}/opt/test/repo/macos-test.db.tar.gz" "${R}"/opt/test/repo/*.pkg.tar.zst
sed -i 's|^\[choutes\]|[macos-test]\nSigLevel = Optional TrustAll\nServer = file:///opt/test/repo\n\n&|' "${R}/etc/pacman.conf"
arch-chroot "${R}" pacman -Sy >/dev/null
# the package tools, where ChoutesOS keeps them
install -d "${R}/usr/lib/choutes/pkg"; mv "${R}"/usr/bin/pacman "${R}"/usr/bin/pacman-* "${R}/usr/lib/choutes/pkg/"
install -Dm644 "${SRC}/packages/choutes-apps/choutes-pacman-token.sh" "${R}/usr/lib/choutes/pacman-token.sh"
install -Dm644 "${SRC}/packages/choutes-release/os-release" "${R}/usr/share/choutes/os-release"

# colour and fine lines behind the windows, so the pictures show whether the glass blurs
python3 "${SRC}/scripts/macos-support-test/wallpaper.py" > "${R}/opt/test/wallpaper.svg"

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
arch-chroot "${R}" systemctl enable systemd-networkd systemd-resolved >/dev/null 2>&1
arch-chroot "${R}" systemctl mask serial-getty@ttyS0 systemd-networkd-wait-online >/dev/null 2>&1
install -Dm755 "${SRC}/scripts/macos-support-test/guest.sh" "${R}/opt/test/guest.sh"
install -d -o 1000 -g 1000 "${R}/home/tester/Downloads"; install -m644 -o 1000 -g 1000 -t "${R}/home/tester/Downloads" "${FILES}"/*
cat > "${R}/home/tester/.bash_profile" <<'PROFILE'
if [[ "$(tty)" == /dev/tty1 && ! -e /tmp/started ]]; then
  touch /tmp/started
  exec /usr/lib/plasma-dbus-run-session-if-needed /usr/bin/startplasma-wayland > /tmp/kwin.log 2>&1
fi
PROFILE
install -Dm644 /dev/stdin "${R}/home/tester/.config/autostart/macos-support-test.desktop" <<'START'
[Desktop Entry]
Type=Application
Name=macOS Support test
Exec=/opt/test/guest.sh
START
# nobody is there to wake the screen
printf '[Daemon]\nAutolock=false\nLockOnResume=false\n' > "${R}/home/tester/.config/kscreenlockerrc"
printf '[AC][Display]\nDimDisplayWhenIdle=false\nTurnOffDisplayWhenIdle=false\n' > "${R}/home/tester/.config/powerdevilrc"
# KWin leaves its blur out when the processor draws the desktop, unless it is asked for by name
printf '[Plugins]\nblurEnabled=true\n' > "${R}/home/tester/.config/kwinrc"
chown -R 1000:1000 "${R}/home/tester"

cp "$(ls -d "${R}"/usr/lib/modules/*/vmlinuz | head -1)" "${OUT}/vmlinuz"
truncate -s 24G "${OUT}/disk.img"
mkfs.ext4 -q -F -d "${R}" "${OUT}/disk.img"
du -sh "${R}" "${OUT}/disk.img"
