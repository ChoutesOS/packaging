#!/usr/bin/env bash
# Rust-glass in ChoutesOS Dark (Jan 2027): builds the windows from this checkout, then takes
# pictures over a detailed, colourful wallpaper in a session with a compositor that blurs
# (KWin on Wayland in a window of this Xvfb, otherwise picom), with rust-glass on and off.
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
pacman -S --noconfirm --needed kwin xorg-xwayland qt6-wayland 2>&1 | tail -2 || true
command -v kwin_wayland || echo "no kwin_wayland"
pacman -S --noconfirm --needed choutes-decoration >/dev/null 2>&1 && ok "ChoutesOS decoration (Klassy) installed" || fail "no choutes-decoration"

useradd -m builder
cp -r "${SRC}" /tmp/src && chown -R builder: /tmp/src
P=/tmp/src/packages
build() {   # build PKG: its needs that the archive has, then makepkg
  local deps d have=()
  deps="$(bash -c "source ${P}/$1/PKGBUILD; printf '%s\n' \"\${depends[@]}\" \"\${makedepends[@]}\"" | sed 's/[<>=].*//')"
  for d in ${deps}; do pacman -Si "$d" >/dev/null 2>&1 && have+=("$d"); done
  ((${#have[@]})) && { pacman -S --noconfirm --needed "${have[@]}" >/dev/null || echo "note: some needs of $1 not installed"; }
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
runuser -u wafiq -- env HOME=/home/wafiq DISPLAY=:99 XDG_RUNTIME_DIR=/tmp/xdg-wafiq LANG=C.UTF-8 \
  QT_QPA_PLATFORMTHEME=kde QT_QPA_PLATFORM=xcb dbus-run-session bash "${SRC}/scripts/glass-test/session.sh" "${OUT}" ${APPS} || fail "session"
chmod -R a+rX "${OUT}"
exit "${result}"
