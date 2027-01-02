#!/usr/bin/env bash
# Temporary: boots the Arch Linux cloud image in QEMU, installs Plasma and the choutes-files
# package of the branch, signs a test user in to a Plasma Wayland session (KWin with blur) and
# takes pictures of Files: Home and Documents in ChoutesOS Dark and Light, then in Malay.
# The pictures are printed into the log as base64. Nothing is signed or published.
# Usage: vm.sh OUTPUT_DIRECTORY SOURCE_DIRECTORY FILES_PACKAGE
set -u
out="$1" src="$2" pkg="$3"
W=1600 H=900
here="$(cd "$(dirname "$0")" && pwd)"
work=/tmp/vm
mkdir -p "${out}" "${work}"
q() { python3 "${here}/qmp.py" "$@"; }
vm() { ssh -q -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=5 -i "${work}/key" -p 2222 tester@127.0.0.1 "$@"; }
session='export XDG_RUNTIME_DIR=/run/user/$(id -u) DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/$(id -u)/bus; export WAYLAND_DISPLAY=$(cd /run/user/$(id -u) && ls | grep -m1 -x "wayland-[0-9]");'
vs() { vm "${session} $1"; }
wait_ssh() { for _ in $(seq 1 120); do vm true 2> /dev/null && return 0; sleep 5; done; echo "the VM did not answer"; tail -40 "${out}/serial-$1.log"; return 1; }
start_vm() {
  local accel="-enable-kvm -cpu host"
  [[ -w /dev/kvm ]] || accel="-accel tcg"
  # shellcheck disable=SC2086
  qemu-system-x86_64 ${accel} -machine q35 -m 6144 -smp 4 \
    -drive "file=${work}/arch.qcow2,if=virtio" -drive "file=${work}/seed.iso,if=virtio,format=raw" \
    -nic user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:2222-:22 \
    -vga none -device "virtio-vga-gl,xres=${W},yres=${H}" -display egl-headless,gl=on -device qemu-xhci -device usb-tablet \
    -qmp unix:/tmp/qmp.sock,server=on,wait=off -serial "file:${out}/serial-$1.log" -daemonize \
  || qemu-system-x86_64 ${accel} -machine q35 -m 6144 -smp 4 \
    -drive "file=${work}/arch.qcow2,if=virtio" -drive "file=${work}/seed.iso,if=virtio,format=raw" \
    -nic user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:2222-:22 \
    -vga none -device "virtio-vga,xres=${W},yres=${H}" -device qemu-xhci -device usb-tablet -display none \
    -qmp unix:/tmp/qmp.sock,server=on,wait=off -serial "file:${out}/serial-$1.log" -daemonize
}
shot() {
  q move $((W - 5)) $((H - 5)); sleep 2
  q shot "${out}/$1.png"
  convert "${out}/$1.png" -quality 88 "${out}/$1.jpg"
  echo "--- $1: colour of the file area at 900,600 and of the pane at 100,600:"
  convert "${out}/$1.png" -format "%[pixel:p{900,600}] %[pixel:p{100,600}]\n" info:
  echo "=== BEGIN $1.jpg"; base64 -w0 "${out}/$1.jpg"; echo; echo "=== END"
}
# Files, as from the menu; $1 the folder, $2 extra environment (the language).
files() {
  vs 'pkill -x dolphin; sleep 2'
  vs "systemd-run --user -q --collect $2 dolphin $1"
  sleep 12
}
scheme() { # SCHEME ICONS
  vs "plasma-apply-colorscheme $1; /usr/lib/plasma-changeicons $2 2> /dev/null || plasma-changeicons $2" || true
  sleep 5
}

ssh-keygen -q -t ed25519 -N '' -f "${work}/key"
cat > "${work}/user-data" <<CLOUD
users:
  - name: tester
    shell: /bin/bash
    sudo: ALL=(ALL) NOPASSWD:ALL
    lock_passwd: true
    ssh_authorized_keys:
      - $(cat "${work}/key.pub")
CLOUD
echo "instance-id: files-kwin" > "${work}/meta-data"
cloud-localds "${work}/seed.iso" "${work}/user-data" "${work}/meta-data"
curl -fsSLo "${work}/arch.qcow2" https://geo.mirror.pkgbuild.com/images/latest/Arch-Linux-x86_64-cloudimg.qcow2
qemu-img resize -q "${work}/arch.qcow2" 20G

echo "=== first boot: Plasma and Files"
start_vm 1
wait_ssh 1 || exit 1
scp -q -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -i "${work}/key" -P 2222 \
  "${pkg}" "${src}/packages/choutes-keyring/choutes.gpg" "${src}/packages/choutes-keyring/choutes-trusted" \
  "${src}/packages/choutes-decoration/klassyrc" tester@127.0.0.1:
vm 'sudo pacman -Sy --noconfirm archlinux-keyring > /dev/null && sudo pacman -Su --noconfirm --needed \
  plasma-desktop plasma-workspace kwin sddm konsole breeze plasma-integration plasma-workspace-wallpapers \
  papirus-icon-theme noto-fonts mesa xdg-desktop-portal-kde kio-extras ffmpegthumbs > /tmp/pacman.log 2>&1; echo "pacman: $?"; tail -2 /tmp/pacman.log
  sudo pacman -U --noconfirm ~/choutes-files-*.pkg.tar.zst > /tmp/files.log 2>&1; echo "files: $?"; tail -3 /tmp/files.log
  sudo pacman-key --add ~/choutes.gpg > /dev/null 2>&1
  while read -r line; do sudo pacman-key --lsign-key "${line%%:*}" > /dev/null 2>&1; done < ~/choutes-trusted
  printf "\n[choutes]\nServer = https://packages.choutes.com/\$arch\n" | sudo tee -a /etc/pacman.conf > /dev/null
  sudo pacman -Sy > /dev/null 2>&1
  sudo pacman -Sw --noconfirm choutes-plasma-theme choutes-decoration > /tmp/theme.log 2>&1; echo "theme download: $?"; tail -2 /tmp/theme.log
  for f in /var/cache/pacman/pkg/choutes-plasma-theme-*.pkg.tar.zst; do sudo bsdtar -xf "$f" -C / usr/share/icons usr/share/color-schemes; done
  for f in /var/cache/pacman/pkg/choutes-decoration-*.pkg.tar.zst; do sudo bsdtar -xf "$f" -C / usr etc; done
  sudo install -Dm644 ~/klassyrc /etc/xdg/klassy/klassyrc
  ls /usr/share/color-schemes | grep -i choutes; ls /usr/share/icons | grep -i choutes
  sudo sed -i "s/^#ms_MY.UTF-8/ms_MY.UTF-8/; s/^#en_US.UTF-8/en_US.UTF-8/" /etc/locale.gen; sudo locale-gen > /dev/null
  mkdir -p ~/Documents/Invoices ~/Documents/Projects ~/Desktop ~/Downloads ~/Pictures ~/Music ~/Videos
  echo "Belanjawan" > ~/Documents/Budget.ods; echo "Nota" > ~/Documents/Notes.txt; echo "Laporan" > ~/Documents/Report-2026.odt; echo "Slaid" > ~/Documents/Slides.odp
  printf "KWIN_COMPOSE=O2\n" | sudo tee -a /etc/environment > /dev/null
  printf "[Autologin]\nUser=tester\nSession=plasma\n" | sudo tee /etc/sddm.conf.d/99-files-test.conf > /dev/null
  mkdir -p ~/.config; printf "[Daemon]\nAutolock=false\nLockOnResume=false\n" > ~/.config/kscreenlockerrc
  printf "[org.kde.kdecoration2]\nlibrary=org.kde.klassy\ntheme=Klassy\nBorderSize=None\nBorderSizeAuto=false\nButtonsOnLeft=M\nButtonsOnRight=IAX\n" > ~/.config/kwinrc
  sudo systemctl enable sddm 2> /dev/null; sudo systemctl set-default graphical.target 2> /dev/null'
vm 'sudo poweroff' || true
sleep 15

echo "=== second boot: Plasma session"
start_vm 2
wait_ssh 2 || exit 1
for _ in $(seq 1 30); do vm 'pgrep -x plasmashell > /dev/null' && break; sleep 5; done
sleep 40
echo "--- compositing and blur (want OpenGL and blur true):"
vs 'qdbus6 org.kde.KWin /KWin supportInformation | grep -iE "^Compositing|OpenGL renderer|^Platform" | head -5; echo "blur $(qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects.isEffectLoaded blur)"'
# An ordinary detailed wallpaper behind the window.
vs 'for w in Altai BytheWater Canopee Cascade Kite ScarletTree; do [ -d /usr/share/wallpapers/$w ] && { plasma-apply-wallpaperimage /usr/share/wallpapers/$w; echo "wallpaper $w"; break; }; done'
sleep 5

scheme ChoutesDark Choutes
files "\$HOME" ""
vs 'journalctl --user -b --no-pager -o cat | grep -i "choutes glass" | tail -3' || true
shot dark-home
files "\$HOME/Documents" ""
shot dark-documents
scheme ChoutesLight Choutes-Light
files "\$HOME" ""
shot light-home
files "\$HOME/Documents" ""
shot light-documents
scheme ChoutesDark Choutes
files "\$HOME" "-E LANG=ms_MY.UTF-8 -E LANGUAGE=ms"
shot ms-dark-home
files "\$HOME/Documents" "-E LANG=ms_MY.UTF-8 -E LANGUAGE=ms"
shot ms-dark-documents
vs 'pkill -x dolphin' || true
echo "done"
