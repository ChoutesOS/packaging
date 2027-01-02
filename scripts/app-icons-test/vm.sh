#!/usr/bin/env bash
# One user account in a Plasma session with real apps: pictures with the icon theme before the
# change, then the update and a restart, then the same pictures. Usage: vm.sh OUT PACKAGES SOURCE
set -u
out="$1" pkg="$2" src="$3"
W=1600 H=900
here="$(cd "$(dirname "$0")" && pwd)"
work=/tmp/vm
mkdir -p "${out}" "${work}"
q() { python3 "${here}/qmp.py" "$@"; }
sshopt=(-q -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=5 -i "${work}/key")
vm() { ssh "${sshopt[@]}" -p 2222 tester@127.0.0.1 "$@"; }
session='export XDG_RUNTIME_DIR=/run/user/$(id -u) QT_QPA_PLATFORM=wayland DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/$(id -u)/bus; export WAYLAND_DISPLAY=$(cd /run/user/$(id -u) && ls | grep -m1 -x "wayland-[0-9]");'
vs() { vm "${session} $1"; }
wait_ssh() { for _ in $(seq 1 120); do vm true 2> /dev/null && return 0; sleep 5; done; echo "the VM did not answer"; tail -50 "${out}"/serial-*.log; return 1; }
shot() { q shot "${out}/$1.png"; echo "screenshot $1"; }
start_vm() {
  local common=(-enable-kvm -cpu host -machine q35 -m 8192 -smp 4
    -drive "file=${work}/disk.qcow2,if=virtio" -drive "file=${work}/seed.iso,if=virtio,format=raw"
    -nic user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:2222-:22 -device qemu-xhci -device usb-tablet -device usb-mouse
    -qmp unix:/tmp/qmp.sock,server=on,wait=off -serial "file:${out}/serial-$1.log" -daemonize)
  qemu-system-x86_64 "${common[@]}" -vga none -device "virtio-vga-gl,xres=${W},yres=${H}" -display egl-headless,gl=on \
  || qemu-system-x86_64 "${common[@]}" -vga none -device "virtio-vga,xres=${W},yres=${H}" -display none
}
login() {
  for _ in $(seq 1 40); do vm 'pgrep -x plasmashell > /dev/null' && break; sleep 5; done
  sleep 45
  vs 'for e in blur choutes_windows; do echo "$e: $(qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects.isEffectLoaded $e)"; done'
}
stop_vm() { vm 'sudo poweroff' || true; for _ in $(seq 1 40); do pgrep qemu-system > /dev/null || break; sleep 2; done; }

ssh-keygen -q -t ed25519 -N '' -f "${work}/key"
cat > "${work}/user-data" <<CLOUD
#cloud-config
users:
  - name: tester
    shell: /bin/bash
    sudo: ALL=(ALL) NOPASSWD:ALL
    lock_passwd: true
    ssh_authorized_keys:
      - $(cat "${work}/key.pub")
CLOUD
echo "instance-id: icons-test" > "${work}/meta-data"
cloud-localds "${work}/seed.iso" "${work}/user-data" "${work}/meta-data"
curl -fsSLo "${work}/disk.qcow2" https://geo.mirror.pkgbuild.com/images/latest/Arch-Linux-x86_64-cloudimg.qcow2
qemu-img resize -q "${work}/disk.qcow2" 40G

echo "=== first boot: packages"
start_vm 1; wait_ssh || exit 1
scp "${sshopt[@]}" -P 2222 "${pkg}"/before/*.pkg.tar.zst "${src}"/packages/choutes-keyring/choutes.gpg "${src}"/packages/choutes-keyring/choutes-trusted "${here}/setup.sh" "${here}/icons.sh" tester@127.0.0.1:
vm 'mkdir after'; scp "${sshopt[@]}" -P 2222 "${pkg}"/after/*.pkg.tar.zst tester@127.0.0.1:after/
vm 'bash ~/setup.sh'
stop_vm

pictures() {
  local tag="$1"
  echo "=== ${tag}: which picture each icon name gives"
  vs 'bash ~/icons.sh' | tee "${out}/${tag}-icons.txt"
  q move $((W / 2)) $((H / 3)); sleep 3
  shot "${tag}-1-taskbar"
  q keys meta_l; sleep 6; shot "${tag}-2-start"
  q type "s"; sleep 2; q type "team"; sleep 6; shot "${tag}-3-search-steam"
  q keys esc; sleep 1; q keys esc; sleep 2
  q keys alt+spc; sleep 4; q type "discord"; sleep 6; shot "${tag}-4-search-bar"
  q keys esc; sleep 1; q keys esc; sleep 2
  for a in vlc firefox; do vs "systemd-run --user -q --collect ${a}"; sleep 6; done
  vs 'systemd-run --user -q --collect flatpak run org.telegram.desktop'; sleep 25
  q keys meta_l+d; sleep 5; q move $((W / 2)) $((H / 3)); sleep 2; shot "${tag}-5-running"
  vs 'systemd-run --user -q --collect choutes-task-manager'; sleep 12
  q move 800 125; sleep 1; q click; sleep 1; q type "firefox"; sleep 5; shot "${tag}-6-task-manager"
  q keys ctrl+a; sleep 1; q type "telegram"; sleep 5; shot "${tag}-6b-task-manager"
  vs 'pkill -f choutes-task-manager; pkill firefox; pkill vlc; flatpak kill org.telegram.desktop; true'; sleep 4
  vs 'systemd-run --user -q --collect choutes-store'; sleep 40; shot "${tag}-7-software"
  vs 'pkill -f choutes-store; true'; sleep 3
}

echo "=== before"
start_vm 2; wait_ssh || exit 1; login
pins=$(vm 'cat ~/pins')
cat > "${work}/pins.js" <<JS
var p = panels();
for (var i = 0; i < p.length; i++) { var w = p[i].widgets("org.kde.plasma.icontasks");
  for (var j = 0; j < w.length; j++) { w[j].currentConfigGroup = ["General"]; w[j].writeConfig("launchers", "${pins}"); w[j].reloadConfig(); print("pinned"); } }
JS
scp "${sshopt[@]}" -P 2222 "${work}/pins.js" tester@127.0.0.1:
vs 'qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript "$(cat ~/pins.js)"; sleep 3; systemctl --user restart plasma-plasmashell; sleep 25'
pictures before

echo "=== the update, then a restart"
vm 'sudo pacman -Udd --noconfirm ~/after/choutes-plasma-theme-*.pkg.tar.zst 2>&1 | tail -4; ls /usr/share/icons'
sleep 5; shot updated-no-restart
stop_vm
start_vm 3; wait_ssh || exit 1; login
pictures after
vs 'plasma-apply-lookandfeel -a org.choutes.light.desktop'; sleep 15
q move $((W / 2)) $((H / 3)); sleep 2; q keys meta_l; sleep 6; shot after-8-start-light; q keys esc; sleep 2
vs 'journalctl --user -b --no-pager -o cat | grep -iE "icon" | sort | uniq -c | sort -rn | head -20'
stop_vm

cd "${out}" || exit 1
for f in *.png; do
  convert "${f}" -quality 85 "${f%.png}.jpg"
  echo "===== IMAGE ${f%.png}.jpg"; base64 -w 0 "${f%.png}.jpg"; echo; echo "===== END IMAGE"
done
ls -l
