#!/usr/bin/env bash
# Temporary test: the packages of the branch in a real Plasma Wayland session in QEMU.
# Usage: vm.sh OUTPUT_DIRECTORY SOURCE_DIRECTORY PACKAGE_FILE...
set -u
out="$1"; src="$2"; shift 2
W=1600; H=900
here="$(cd "$(dirname "$0")" && pwd)"
work=/tmp/vm
mkdir -p "${out}" "${work}"
fails=0
q() { python3 "${here}/qmp.py" "$@"; }
vm() { ssh -q -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=5 -i "${work}/key" -p 2222 tester@127.0.0.1 "$@"; }
session='export XDG_RUNTIME_DIR=/run/user/$(id -u) QT_QPA_PLATFORM=wayland DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/$(id -u)/bus; export WAYLAND_DISPLAY=$(cd /run/user/$(id -u) && ls | grep -m1 -x "wayland-[0-9]");'
vs() { vm "${session} $1"; }
wait_ssh() { for _ in $(seq 1 120); do vm true 2> /dev/null && return 0; sleep 5; done; tail -50 "${out}/serial-$1.log"; return 1; }
start_vm() {
  local accel="-enable-kvm -cpu host"; [[ -w /dev/kvm ]] || accel="-accel tcg"
  # shellcheck disable=SC2086
  qemu-system-x86_64 ${accel} -machine q35 -m 8192 -smp 4 \
    -drive "file=${work}/arch.qcow2,if=virtio" -drive "file=${work}/seed.iso,if=virtio,format=raw" \
    -nic user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:2222-:22 \
    -vga none -device "virtio-vga-gl,xres=${W},yres=${H}" -display egl-headless,gl=on -device qemu-xhci -device usb-tablet \
    -qmp unix:/tmp/qmp.sock,server=on,wait=off -serial "file:${out}/serial-$1.log" -daemonize
}
shot() {
  q shot "${out}/$1.png"
  convert "${out}/$1.png" -quality 88 "${out}/$1.jpg"
  echo "=== BEGIN $1.jpg"; base64 -w0 "${out}/$1.jpg"; echo; echo "=== END"
}
key() { vs "kreadconfig6 --file $1 --group $2 --key $3"; }
# want NAME FILE GROUP KEY VALUE
want() {
  local is; is="$(key "$2" "$3" "$4")"
  if [[ "${is}" == "$5" ]]; then echo "ok    $1: $4=${is:-unset}"; else echo "FAIL  $1: $4=${is:-unset}, want ${5:-unset}"; fails=$((fails + 1)); fi
}
blur() {
  local is; is="$(vs 'qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects.isEffectLoaded blur')"
  if [[ "${is}" == "$2" ]]; then echo "ok    $1: blur loaded=${is}"; else echo "FAIL  $1: blur loaded=${is}, want $2"; fails=$((fails + 1)); fi
}
# A new sign-in of the same account.
signin() {
  echo "=== sign-in: $1"
  vm 'sudo systemctl restart sddm'; sleep 15
  for _ in $(seq 1 30); do vm 'pgrep -x plasmashell > /dev/null' && break; sleep 5; done
  sleep 60
  vs 'qdbus6 org.kde.KWin /KWin supportInformation | grep -iE "^Compositing Type|OpenGL (renderer|version)" | head -4; pgrep -af "choutes-settings|choutes-store" | head -4'
}
open() { vs "systemd-run --user -q --collect $3 $2"; sleep "$1"; }
close() { vs "pkill -f '$1'" || true; sleep 2; }
pictures() { # TAG: desktop, start menu, quick settings, then the apps
  q move $((W / 2)) $((H / 3)); sleep 1; shot "$1-desktop"
  q keys meta_l; sleep 4; shot "$1-start"; q keys esc; sleep 2
  q keys meta_l+a; sleep 4; shot "$1-quick"; q keys esc; sleep 2
  open 12 "dolphin /home/tester" ""; shot "$1-files"; close dolphin
  open 10 "choutes-terminal" ""; shot "$1-terminal"; close choutes-terminal
  open 20 "choutes-store --app store" ""; shot "$1-software"; vs "qdbus6 org.kde.kglobalaccel /component/kwin org.kde.kglobalaccel.Component.invokeShortcut 'Window Close'"; sleep 2
  open 10 "choutes-task-manager" ""; shot "$1-taskmanager"; close choutes-task-manager
  open 12 "choutes-settings --page system/performance" ""; shot "$1-settings"; vs "qdbus6 org.kde.kglobalaccel /component/kwin org.kde.kglobalaccel.Component.invokeShortcut 'Window Close'"; sleep 2
}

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
echo "instance-id: weak-pc" > "${work}/meta-data"
cloud-localds "${work}/seed.iso" "${work}/user-data" "${work}/meta-data"
curl -fsSLo "${work}/arch.qcow2" https://geo.mirror.pkgbuild.com/images/latest/Arch-Linux-x86_64-cloudimg.qcow2
qemu-img resize -q "${work}/arch.qcow2" 24G

echo "=== first boot: Plasma and the packages"
start_vm 1
wait_ssh 1 || exit 1
vm 'mkdir -p ~/pkg'
scp -q -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -i "${work}/key" -P 2222 "$@" tester@127.0.0.1:pkg/
vm 'sudo pacman -Sy --noconfirm archlinux-keyring > /dev/null
  rm -f ~/pkg/*-debug-*
  for f in ~/pkg/*.pkg.tar.zst; do bsdtar -xOf "$f" .PKGINFO | sed -n "s/^depend = //p" | sed "s/[<>=].*//"; done | sort -u | grep -v -E "^(choutes|lib32|systemsettings)" > ~/deps
  : > ~/have; while read -r d; do pacman -Si "$d" > /dev/null 2>&1 && echo "$d" >> ~/have || echo "not in the archive: $d"; done < ~/deps
  sudo pacman -Su --noconfirm --needed plasma-desktop plasma-workspace kwin sddm breeze inter-font ttf-jetbrains-mono noto-fonts mesa \
    qt6-tools xdg-desktop-portal-kde plasma-nm networkmanager plasma-pa pipewire-pulse wireplumber kdeplasma-addons plasma-integration \
    plasma-workspace-wallpapers papirus-icon-theme ocean-sound-theme $(cat ~/have) > /tmp/pacman.log 2>&1; echo "pacman: $?"; tail -3 /tmp/pacman.log
  sudo pacman -Udd --noconfirm --overwrite "*" --ask 4 ~/pkg/*.pkg.tar.zst > /tmp/u.log 2>&1; echo "packages: $?"; grep -iE "error|warning" /tmp/u.log | head; pacman -Q | grep -E "^choutes"
  printf "%s\n" "XDG_DATA_DIRS=/var/lib/choutes/xdg:\${XDG_DATA_DIRS:-/usr/local/share/:/usr/share/}" | sudo tee /usr/lib/environment.d/60-choutes-xdg.conf > /dev/null
  sudo sed -i "s/^#ms_MY.UTF-8/ms_MY.UTF-8/; s/^#en_US.UTF-8/en_US.UTF-8/" /etc/locale.gen; sudo locale-gen > /dev/null; echo LANG=en_US.UTF-8 | sudo tee /etc/locale.conf > /dev/null
  mkdir -p ~/Documents ~/Downloads ~/Pictures ~/Music ~/Videos ~/Desktop ~/.config
  printf "KWIN_COMPOSE=O2\n" | sudo tee -a /etc/environment > /dev/null   # OpenGL also on a software renderer, so that blur can run here
  printf "[Autologin]\nUser=tester\nSession=plasma\nRelogin=true\n" | sudo tee /etc/sddm.conf.d/99-test.conf > /dev/null
  printf "[KDE]\nLookAndFeelPackage=org.choutes.desktop\n" > ~/.config/kdeglobals
  printf "[Daemon]\nAutolock=false\nLockOnResume=false\n" > ~/.config/kscreenlockerrc
  grep -A12 "^\[Plugins\]" /etc/xdg/kwinrc
  sudo systemctl enable sddm NetworkManager 2> /dev/null; sudo systemctl set-default graphical.target 2> /dev/null'
vm 'sudo poweroff' || true
sleep 15

echo "=== second boot: a slow PC (software renderer), a new account"
start_vm 2
wait_ssh 2 || exit 1
for _ in $(seq 1 30); do vm 'pgrep -x plasmashell > /dev/null' && break; sleep 5; done
sleep 75
vs 'qdbus6 org.kde.KWin /KWin supportInformation | grep -iE "^Compositing Type|OpenGL (renderer|version)" | head -4; pgrep -af "choutes-settings|choutes-store"; ls ~/.config/autostart /etc/xdg/autostart | grep -i choutes'
want "slow PC" kdeglobals ChoutesOS VisualEffectsMode auto
want "slow PC" kdeglobals ChoutesOS TransparencyEffects false
want "slow PC" kdeglobals KDE AnimationDurationFactor 0
want "slow PC" kwinrc Plugins blurEnabled false
blur "slow PC" false
vs 'for w in Altai BytheWater Canopee Cascade Kite ScarletTree; do [ -d /usr/share/wallpapers/$w ] && { plasma-apply-wallpaperimage /usr/share/wallpapers/$w; break; }; done'
vs 'plasma-apply-lookandfeel -a org.choutes.desktop' > /dev/null 2>&1; sleep 10
vs 'for w in Altai BytheWater Canopee Cascade Kite ScarletTree; do [ -d /usr/share/wallpapers/$w ] && { plasma-apply-wallpaperimage /usr/share/wallpapers/$w; break; }; done'; sleep 5
pictures slow
open 12 "choutes-settings --page system/performance" "-E LANG=ms_MY.UTF-8 -E LANGUAGE=ms"; shot slow-settings-ms
vs "qdbus6 org.kde.kglobalaccel /component/kwin org.kde.kglobalaccel.Component.invokeShortcut 'Window Close'"; sleep 2

# The same account on a strong PC: Mesa reports another graphics card (only its name changes here).
vm 'printf "%s" "<driconf><device><application name=\"all\"><option name=\"force_gl_renderer\" value=\"AMD Radeon RX 6600 (test)\"/></application></device></driconf>" > ~/.drirc'
signin "the same account on a strong PC"
want "strong PC after auto" kdeglobals ChoutesOS VisualEffectsMode auto
want "strong PC after auto" kdeglobals ChoutesOS TransparencyEffects true
want "strong PC after auto" kdeglobals KDE AnimationDurationFactor 1
blur "strong PC after auto" true

vs 'for k in VisualEffectsMode TransparencyEffects; do kwriteconfig6 --file kdeglobals --group ChoutesOS --key $k --delete; done; kwriteconfig6 --file kdeglobals --group KDE --key AnimationDurationFactor --delete; rm -f ~/.config/kwinrc'
signin "a new account on a strong PC"
want "strong PC, new" kdeglobals ChoutesOS VisualEffectsMode ""
want "strong PC, new" kdeglobals ChoutesOS TransparencyEffects ""
want "strong PC, new" kdeglobals KDE AnimationDurationFactor ""
blur "strong PC, new" true
pictures strong

vm 'rm ~/.drirc'
vs 'for k in VisualEffectsMode TransparencyEffects; do kwriteconfig6 --file kdeglobals --group ChoutesOS --key $k --delete; done; kwriteconfig6 --file kdeglobals --group KDE --key AnimationDurationFactor --delete; rm -f ~/.config/kwinrc'
signin "slow PC again"
want "slow PC again" kdeglobals ChoutesOS TransparencyEffects false
# The user turns both on, in the window of Settings. CLICKS: "x,y x,y" on the Performance page.
open 12 "choutes-settings --page system/performance" ""
for c in ${CLICKS:-}; do q move "${c%,*}" "${c#*,}"; sleep 1; q click; sleep 3; done
shot choice-settings
want "user chose" kdeglobals ChoutesOS VisualEffectsMode custom
want "user chose" kdeglobals ChoutesOS TransparencyEffects true
want "user chose" kdeglobals KDE AnimationDurationFactor 1
blur "user chose" true
signin "slow PC, the user chose"
want "choice kept" kdeglobals ChoutesOS VisualEffectsMode custom
want "choice kept" kdeglobals ChoutesOS TransparencyEffects true
want "choice kept" kdeglobals KDE AnimationDurationFactor 1
blur "choice kept" true
shot choice-desktop
echo "--- QML messages:"
vs 'journalctl --user -b --no-pager -o cat | grep -iE "qml.*(error|TypeError|ReferenceError|Unable)" | sort | uniq -c | sort -rn | head -20'
echo "=== RESULT: ${fails} failed"
exit "$((fails > 0))"
