#!/usr/bin/env bash
# One desktop session: a detailed colourful wallpaper, a compositor that blurs, then each window
# with rust-glass on and off. Usage: session.sh OUT_DIR APP...
set -uo pipefail
OUT="$1"; shift
result=0
mkdir -p ~/.config
# ChoutesOS Dark as a ChoutesOS account has it.
{ cat /usr/share/color-schemes/ChoutesDark.colors; printf '\n[General]\nColorScheme=ChoutesDark\n[Icons]\nTheme=Choutes\n'; } > ~/.config/kdeglobals
kwriteconfig6 --file kdeglobals --group KDE --key widgetStyle "$(kreadconfig6 --file /etc/xdg/kdeglobals --group KDE --key widgetStyle || echo Klassy)"
for kv in library=org.kde.klassy theme=Klassy; do
  kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key "${kv%%=*}" "${kv#*=}"
done
kwriteconfig6 --file kwinrc --group Plugins --key blurEnabled true
kwriteconfig6 --file kwinrc --group Plugins --key contrastEnabled true

# A wallpaper with colour and fine detail, so the blur behind the glass can be seen.
magick -size 1280x800 plasma:fractal -modulate 100,170 \
  \( -size 1280x800 xc:none -stroke '#ffffffb0' -strokewidth 3 \
     -draw "$(for x in $(seq 0 64 1280); do printf 'line %d,0 %d,800 ' "$x" "$((x + 300))"; done)" \) -composite \
  -fill '#ffe14d' -stroke black -strokewidth 2 -pointsize 90 -gravity center -annotate +0-180 'ChoutesOS rust-glass' \
  -fill '#3dd6ff' -annotate +0+120 'blur test 0123456789' /tmp/wall.png
feh -x -g 1280x800+0+0 --zoom fill /tmp/wall.png >/dev/null 2>&1 &
sleep 2

COMP=none
kpid=""
if command -v kwin_x11 >/dev/null; then
  KWIN_COMPOSE=O2 KWIN_X11_NO_SYNC_TO_VBLANK=1 kwin_x11 --replace >"${OUT}/kwin.log" 2>&1 &
  kpid=$!
  sleep 8
fi
if [[ -n "${kpid}" ]] && kill -0 "${kpid}" 2>/dev/null; then
  act="$(gdbus call --session --dest org.kde.KWin --object-path /Compositor --method org.freedesktop.DBus.Properties.Get org.kde.kwin.Compositing active 2>&1)"
  blur="$(gdbus call --session --dest org.kde.KWin --object-path /Effects --method org.kde.kwin.Effects.isEffectLoaded blur 2>&1)"
  echo "KWin compositing: ${act}; blur effect loaded: ${blur}"
  if grep -q true <<<"${act}" && grep -q true <<<"${blur}"; then COMP=kwin; else kill "${kpid}"; sleep 2; fi
else
  echo "KWin did not run:"; tail -15 "${OUT}/kwin.log" 2>/dev/null
fi
if [[ "${COMP}" == none ]]; then
  # a strong blur like KWin's: dual kawase on OpenGL, else gaussian on XRender
  picom --backend glx --blur-method dual_kawase --blur-strength 9 --blur-background \
    --no-fading-openclose >"${OUT}/picom.log" 2>&1 &
  sleep 4
  if pgrep -x picom >/dev/null; then COMP="picom (OpenGL, dual kawase)"; else
    tail -5 "${OUT}/picom.log"
    picom --backend xrender --blur-method gaussian --blur-size 41 --blur-deviation 20 --blur-background \
      --no-fading-openclose >"${OUT}/picom.log" 2>&1 &
    sleep 4
    pgrep -x picom >/dev/null && COMP="picom (XRender, gaussian)" || { echo "picom did not start"; tail -10 "${OUT}/picom.log"; }
  fi
  # KWin announces its window blur with this root property; KWindowEffects (Settings, Task
  # Manager, the ChoutesOS apps) asks for it before it turns a window see-through. picom blurs
  # behind every see-through window, so it stands in for KWin here.
  [[ "${COMP}" == picom* ]] && xprop -root -f _KDE_NET_WM_BLUR_BEHIND_REGION 32c -set _KDE_NET_WM_BLUR_BEHIND_REGION 0
fi
echo "compositor: ${COMP}" | tee "${OUT}/compositor.txt"
[[ "${COMP}" != none ]] || result=1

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
    whatsnew)    echo "choutes-store --app whatsnew --once" ;;
    setup)       echo "choutes-store --app setup" ;;
  esac
}
visible() { xdotool search --onlyvisible --name '.' 2>/dev/null | sort; }

for app in "$@"; do
  command -v "$(cmd "${app}" | cut -d' ' -f1)" >/dev/null || { echo "skip ${app}: $(cmd "${app}" | cut -d' ' -f1) is not in this build"; continue; }
  for state in true false; do
    glass "${state}"
    before="$(visible)"
    $(cmd "${app}") >"${OUT}/${app}-${state}.log" 2>&1 &
    pid=$!
    wid=""
    for _ in $(seq 1 80); do
      wid="$(comm -13 <(echo "${before}") <(visible) | while read -r w; do
               [[ "$(xwininfo -id "$w" 2>/dev/null | awk '/Width:/{print $2}')" -gt 300 ]] && echo "$w"; done | tail -1)"
      [[ -n "${wid}" ]] && break; sleep 0.5
    done
    name="${app}-glass-$([[ ${state} == true ]] && echo on || echo off)"
    if [[ -z "${wid}" ]]; then
      echo "FAIL  ${name}: no window"; tail -20 "${OUT}/${app}-${state}.log"; result=1; kill "${pid}" 2>/dev/null; continue
    fi
    sleep 4; [[ "${app}" == software ]] && sleep 20   # the Flathub catalogue
    xdotool windowsize "${wid}" 1100 660 windowmove "${wid}" 90 70 windowactivate "${wid}" 2>/dev/null; sleep 2
    xdotool windowsize "${wid}" 1100 660 windowmove "${wid}" 90 70 2>/dev/null; sleep 5
    depth="$(xwininfo -id "${wid}" | awk '/Depth:/{print $2}')"
    region="$(xprop -id "${wid}" _KDE_NET_WM_BLUR_BEHIND_REGION 2>/dev/null | grep -q 'not found' && echo no || echo yes)"
    echo "${name}: window $(xprop -id "${wid}" WM_CLASS 2>/dev/null | cut -d= -f2), depth ${depth}, asks for blur: ${region}" | tee -a "${OUT}/windows.txt"
    import -window root "${OUT}/${name}.png" && echo "shot ${name}"
    kill "${pid}" 2>/dev/null; sleep 1; xdotool windowclose "${wid}" 2>/dev/null; sleep 2
    pkill -f "$(cmd "${app}" | cut -d' ' -f1)" 2>/dev/null; sleep 1
  done
done
exit "${result}"
