#!/usr/bin/env bash
# Rust-glass in ChoutesOS Dark (Jan 2027): builds the windows from this checkout, then takes
# pictures over a detailed, colourful wallpaper in a session with a compositor that blurs
# (KWin when it can composite on this Xvfb, otherwise picom), with rust-glass on and off.
# Usage: test.sh SOURCE_DIR OUT_DIR terminal|apps
set -euo pipefail
SRC="$1"; OUT="$2"; MODE="$3"
mkdir -p "${OUT}"; chmod 777 "${OUT}"
result=0
ok()   { echo "ok    $*"; }
fail() { echo "FAIL  $*"; result=1; }

pacman-key --init >/dev/null 2>&1
pacman-key --add "${SRC}/packages/choutes-keyring/choutes.gpg" >/dev/null 2>&1
while IFS=: read -r fpr _; do
  [[ -n "${fpr}" && "${fpr}" != \#* ]] && pacman-key --lsign-key "${fpr}" >/dev/null 2>&1
done < "${SRC}/packages/choutes-keyring/choutes-trusted"
sed -i 's/^#\?ParallelDownloads.*/ParallelDownloads = 10/' /etc/pacman.conf
cat >> /etc/pacman.conf <<'CONF'

[choutes]
Server = https://packages.choutes.com/$arch
CONF
pacman -Syu --noconfirm --needed base-devel git python gtk-update-icon-cache qt6-declarative \
  xorg-server-xvfb imagemagick xdotool xorg-xprop xorg-xwininfo picom feh dbus mesa noto-fonts \
  ttf-jetbrains-mono plasma-integration breeze qt6-tools kconfig python-pyqt6 qt6-svg qt6-5compat kirigami \
  fastfetch chafa >/dev/null
pacman -S --noconfirm --needed kwin-x11 2>&1 | tail -3 || true
command -v kwin_x11 || echo "no kwin_x11 in the archive: $(pacman -Ss '^kwin' | grep -o '^[^ ]*' | paste -sd' ')"
pacman -S --noconfirm --needed choutes-decoration >/dev/null 2>&1 && ok "ChoutesOS decoration (Klassy) installed" || fail "no choutes-decoration"

useradd -m builder
cp -r "${SRC}" /tmp/src && chown -R builder: /tmp/src
P=/tmp/src/packages
build() {   # build PKG: its needs that the archive has, then makepkg
  local deps d have=()
  deps="$(bash -c "source ${P}/$1/PKGBUILD; printf '%s\n' \"\${depends[@]}\" \"\${makedepends[@]}\"" | sed 's/[<>=].*//')"
  for d in ${deps}; do pacman -Si "$d" >/dev/null 2>&1 && have+=("$d"); done
  ((${#have[@]})) && pacman -S --noconfirm --needed "${have[@]}" >/dev/null
  runuser -u builder -- bash -c "cd ${P}/$1 && makepkg --nodeps --force --noconfirm" >"/tmp/build-$1.log" 2>&1 \
    && ok "$1 builds" || { tail -60 "/tmp/build-$1.log"; fail "$1 does not build"; return 1; }
}
build choutes-plasma-theme
build choutes-apps
if [[ "${MODE}" == terminal ]]; then
  build choutes-terminal
  build choutes-settings
  # the greeting Terminal shows when it opens (fastfetch), as on ChoutesOS
  bsdtar -xpf "$(ls ${P}/choutes-settings/choutes-settings-*.pkg.tar.zst | head -1)" -C / etc/xdg/fastfetch usr/share/choutes/fastfetch \
    usr/lib/choutes/fastfetch-greeting || true
  pacman -Udd --noconfirm ${P}/choutes-terminal/choutes-terminal-1*.pkg.tar.zst >/dev/null
  APPS="terminal"
elif [[ "${MODE}" == choutesapps* ]]; then
  # Software, What's New and ChoutesOS Setup; What's New over the result of a sample update.
  APPS="software whatsnew setup"
  pacman -S --noconfirm --needed flatpak >/dev/null 2>&1 && { flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo && flatpak update --appstream -y flathub >/dev/null; } || echo "no Flathub catalogue"
  install -d /var/lib/choutes/offline-update
  printf '%s' '{"state": "ok", "time": 1797915600, "text": "ChoutesOS is up to date.", "detail": "", "old": "linux-lts 6.18.63-2", "new": "linux-choutes 7.3.8-2,linux-lts 6.18.64-1", "changes": [{"name": "choutes-release", "old": "2026.12.05-2", "new": "2026.12.22-1"}, {"name": "choutes-store", "old": "5.4.8-1", "new": "5.5.19-8"}, {"name": "choutes-plasma-theme", "old": "0.19.0-1", "new": "0.19.4-2"}, {"name": "linux-choutes", "old": "", "new": "7.3.8-2"}, {"name": "mesa", "old": "1:26.2.7-1", "new": "1:26.2.8-1"}]}' > /var/lib/choutes/offline-update/result.json
else
  build choutes-system-settings
  build choutes-task-manager
  pacman -Udd --noconfirm ${P}/choutes-system-settings/choutes-system-settings-*.pkg.tar.zst ${P}/choutes-task-manager/choutes-task-manager-*.pkg.tar.zst >/dev/null
  APPS="settings software taskmanager cleaner"
fi
pacman -Udd --noconfirm ${P}/choutes-apps/*.pkg.tar.zst >/dev/null
# The theme without its install hooks (they expect a whole ChoutesOS system).
bsdtar -xpf "$(ls ${P}/choutes-plasma-theme/choutes-plasma-theme-*.pkg.tar.zst | head -1)" -C / --exclude '.*' --exclude 'usr/share/libalpm/*'
gtk-update-icon-cache -q -f /usr/share/icons/Choutes 2>/dev/null || true
install -Dm644 "${SRC}/packages/choutes-release/os-release" /etc/os-release

# The window blur of the ChoutesOS apps goes through KWindowEffects (ctypes): its names here.
lib="$(ls /usr/lib/libKF6WindowSystem.so.6 2>/dev/null || true)"
if [[ -n "${lib}" ]]; then
  for s in _ZN14KWindowEffects16enableBlurBehindEP7QWindowbRK7QRegion _ZN14KWindowEffects17isEffectAvailableENS_6EffectE; do
    nm -D "${lib}" > /tmp/kf6ws.sym
    grep -q " T ${s}$" /tmp/kf6ws.sym && ok "KWindowEffects has ${s}" || { fail "KWindowEffects lacks ${s}"; nm -D "${lib}" | grep -i "enableBlurBehind\|isEffectAvailable"; }
  done
  h="$(find /usr/include -name kwindoweffects.h 2>/dev/null | head -1)"
  [[ -n "${h}" ]] && grep -nE "BlurBehind = |enum Effect" "${h}" | head -3 || echo "no kwindoweffects.h (headers not installed)"
fi

Xvfb :99 -screen 0 1280x800x24 +extension GLX +extension COMPOSITE >/dev/null 2>&1 &
sleep 2
useradd -m -s /bin/bash wafiq
mkdir -p /tmp/xdg-wafiq && chown wafiq: /tmp/xdg-wafiq && chmod 700 /tmp/xdg-wafiq
GLASS_LANGUAGE=""; [[ "${MODE}" == *-ms ]] && GLASS_LANGUAGE=ms
runuser -u wafiq -- env HOME=/home/wafiq DISPLAY=:99 XDG_RUNTIME_DIR=/tmp/xdg-wafiq LANG=C.UTF-8 LANGUAGE="${GLASS_LANGUAGE}" \
  QT_QPA_PLATFORMTHEME=kde QT_QPA_PLATFORM=xcb dbus-run-session bash "${SRC}/scripts/glass-test/session.sh" "${OUT}" ${APPS} || fail "session"
chmod -R a+rX "${OUT}"
exit "${result}"
