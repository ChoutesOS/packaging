#!/usr/bin/env bash
# Each window with rust-glass on and off, then a picture of the whole screen (of Xvfb, where
# KWin draws). Usage: apps.sh OUT_DIR wayland|x11 APP...
set -uo pipefail
OUT="$1"; KIND="$2"; shift 2
result=0
if [[ "${KIND}" == wayland ]]; then
  export QT_QPA_PLATFORM=wayland
  act="$(gdbus call --session --dest org.kde.KWin --object-path /KWin --method org.kde.KWin.supportInformation 2>&1)"
  echo "${act}" > "${OUT}/kwin-support.txt"
  blur="$(gdbus call --session --dest org.kde.KWin --object-path /Effects --method org.kde.kwin.Effects.isEffectLoaded blur 2>&1)"
  echo "KWin: $(grep -iE '^Compositing Type|^OpenGL renderer|^Compositing is active' <<<"${act}" | paste -sd';'); blur loaded: ${blur}"
  grep -q true <<<"${blur}" || { echo "compositor: none (KWin without blur)" > "${OUT}/compositor.txt"; exit 0; }
  echo "compositor: KWin (Wayland), blur effect loaded" | tee "${OUT}/compositor.txt"
  cat > /tmp/wall.qml <<'QML'
import QtQuick
import QtQuick.Window
Window { visible: true; width: 1280; height: 800; title: "glass-wallpaper"; flags: Qt.FramelessWindowHint
  Image { anchors.fill: parent; source: "file:///tmp/wall.png" } }
QML
  /usr/lib/qt6/bin/qml /tmp/wall.qml >"${OUT}/wall.log" 2>&1 &
  sleep 4
else
  echo "compositor: picom, standing in for KWin (its blur is weaker)" | tee "${OUT}/compositor.txt"
fi

glass() {   # glass true|false: the Settings switch, as Settings writes it
  kwriteconfig6 --notify --file kdeglobals --group ChoutesOS --key TransparencyEffects "$1"
  /usr/lib/choutes/user-fixes glass-bars
  echo "rust-glass $1: title bar $(kreadconfig6 --file kdeglobals --group WM --key activeBackground)," \
    "tool bar $(kreadconfig6 --file kdeglobals --group Colors:Header --key BackgroundNormal)"
}
cmd() {
  case "$1" in
    terminal)    echo "choutes-terminal --hold -e /usr/lib/choutes/fastfetch-greeting" ;;
    settings)    echo "systemsettings" ;;
    software)    echo "choutes-store" ;;
    taskmanager) echo "choutes-task-manager" ;;
    cleaner)     echo "choutes-cleaner" ;;
  esac
}
for app in "$@"; do
  bin="$(cmd "${app}" | cut -d' ' -f1)"
  command -v "${bin}" >/dev/null || { echo "skip ${app}: ${bin} is not in this build"; continue; }
  for state in true false; do
    glass "${state}"
    name="${app}-glass-$([[ ${state} == true ]] && echo on || echo off)"
    $(cmd "${app}") >"${OUT}/${name}.log" 2>&1 &
    pid=$!
    sleep 14
    if ! kill -0 "${pid}" 2>/dev/null && ! pgrep -f "${bin}" >/dev/null; then
      echo "FAIL  ${name}: it closed"; tail -15 "${OUT}/${name}.log"; result=1; continue
    fi
    if [[ "${KIND}" == x11 ]]; then
      w="$(xdotool search --onlyvisible --name '.' 2>/dev/null | while read -r x; do
             [[ "$(xwininfo -id "$x" | awk '/Width:/{print $2}')" -gt 300 && "$(xwininfo -id "$x" | awk '/Width:/{print $2}')" -lt 1280 ]] && echo "$x"; done | tail -1)"
      [[ -n "${w}" ]] && xdotool windowsize "${w}" 1100 660 windowmove "${w}" 90 70 windowactivate "${w}" 2>/dev/null; sleep 3
    fi
    DISPLAY="${XVFB}" import -window root "${OUT}/${name}.png" && echo "shot ${name}"
    kill "${pid}" 2>/dev/null; sleep 1; pkill -f "${bin}" 2>/dev/null; sleep 2
  done
done
echo "${result}" > "${OUT}/result"
