#!/usr/bin/env bash
# One desktop session: a detailed colourful wallpaper, KWin with its blur (Wayland, in a window
# on this Xvfb), then each window with rust-glass on and off. If KWin cannot composite here,
# picom stands in and the pictures say so. Usage: session.sh OUT_DIR APP...
set -uo pipefail
OUT="$1"; shift
HERE="$(dirname "$0")"
export XVFB="${DISPLAY}"
mkdir -p ~/.config
# ChoutesOS Dark as a ChoutesOS account has it.
{ cat /usr/share/color-schemes/ChoutesDark.colors; printf '\n[General]\nColorScheme=ChoutesDark\n[Icons]\nTheme=Choutes\n'; } > ~/.config/kdeglobals
kwriteconfig6 --file kdeglobals --group KDE --key widgetStyle "$(kreadconfig6 --file /etc/xdg/kdeglobals --group KDE --key widgetStyle || echo Klassy)"
for kv in library=org.kde.klassy theme=Klassy; do
  kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key "${kv%%=*}" "${kv#*=}"
done
kwriteconfig6 --file kwinrc --group Plugins --key blurEnabled true
kwriteconfig6 --file kwinrc --group Plugins --key contrastEnabled true
# KWin places the windows: the wallpaper fills the screen at the bottom, the others at one size.
cat > ~/.config/kwinrulesrc <<'RULES'
[General]
count=2
rules=wall,app

[wall]
Description=wallpaper
title=glass-wallpaper
titlematch=1
position=0,0
positionrule=2
size=1280,800
sizerule=2
below=true
belowrule=2
noborder=true
noborderrule=2
acceptfocus=false
acceptfocusrule=2

[app]
Description=windows
types=1
position=90,70
positionrule=3
size=1100,660
sizerule=3
RULES

# A wallpaper with colour and fine detail, so the blur behind the glass can be seen.
magick -size 1280x800 plasma:fractal -modulate 100,170 \
  \( -size 1280x800 xc:none -stroke '#ffffffb0' -strokewidth 3 \
     -draw "$(for x in $(seq 0 64 1280); do printf 'line %d,0 %d,800 ' "$x" "$((x + 300))"; done)" \) -composite \
  -fill '#ffe14d' -stroke black -strokewidth 2 -pointsize 90 -gravity center -annotate +0-180 'ChoutesOS rust-glass' \
  -fill '#3dd6ff' -annotate +0+120 'blur test 0123456789' /tmp/wall.png

kwin_wayland --x11-display "${XVFB}" --width 1280 --height 800 --socket wayland-glass --no-lockscreen \
  --no-global-shortcuts --exit-with-session "bash ${HERE}/apps.sh ${OUT} wayland $*" >"${OUT}/kwin.log" 2>&1
grep -q '^compositor: KWin' "${OUT}/compositor.txt" 2>/dev/null && exit "$(cat "${OUT}/result" 2>/dev/null || echo 1)"
echo "KWin could not composite here:"; tail -20 "${OUT}/kwin.log"

# picom stands in: it blurs behind every see-through window; KWin announces its blur with this
# root property, which KWindowEffects asks for before it turns a window see-through.
feh -x -g 1280x800+0+0 --zoom fill /tmp/wall.png >/dev/null 2>&1 &
sleep 2
picom --backend glx --blur-method dual_kawase --blur-strength 9 --blur-background --no-fading-openclose >"${OUT}/picom.log" 2>&1 &
sleep 4
pgrep -x picom >/dev/null || { picom --backend xrender --blur-method gaussian --blur-size 41 --blur-deviation 20 --blur-background \
  --no-fading-openclose >"${OUT}/picom.log" 2>&1 & sleep 4; }
pgrep -x picom >/dev/null || { echo "no compositor at all"; exit 1; }
xprop -root -f _KDE_NET_WM_BLUR_BEHIND_REGION 32c -set _KDE_NET_WM_BLUR_BEHIND_REGION 0
QT_QPA_PLATFORM=xcb bash "${HERE}/apps.sh" "${OUT}" x11 "$@"
exit "$(cat "${OUT}/result" 2>/dev/null || echo 1)"
