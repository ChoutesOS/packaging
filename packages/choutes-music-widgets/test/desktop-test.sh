#!/bin/bash
# Desktop test of choutes-music-widgets, run by .github/workflows/test-music-widgets.yml inside
# a D-Bus session on a virtual screen. Pictures and logs go to $OUT.
set -u
here=$(dirname "$(readlink -f "$0")")
OUT=${OUT:?}
mkdir -p "$OUT"
fail=0
check() { if eval "$2"; then echo "PASS: $1"; else echo "FAIL: $1"; fail=1; fi; }
shot() { sleep "${2:-4}"; import -window root "$OUT/$1.png" &>> "$OUT/spectacle.log"; echo "picture: $1"; }
shell() {
    busctl --user call org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell evaluateScript s "$1" 2>/dev/null \
        | sed -e 's/^s "//' -e 's/"$//'
}
count() {
    shell 'var t = ["luisbocanegra.audio.visualizer", "com.github.ocelotshark.spotifylyrics", "com.mcc45tr.musicplayer"];
var n = 0; var all = desktops();
for (var d = 0; d < all.length; d++) for (var i = 0; i < t.length; i++) n += all[d].widgets(t[i]).length;
print(n);'
}

python3 "$here/sample-lyrics.py" "$HOME/.local/share"

pipewire &> "$OUT/pipewire.log" &
sleep 1
wireplumber &> "$OUT/wireplumber.log" &
pipewire-pulse &> "$OUT/pipewire-pulse.log" &
sleep 2
# The desktop runs on a virtual X screen: the runner has no GPU, and KWin's screenshot
# needs one, so the pictures are taken from X without blur.
export QT_FORCE_STDERR_LOGGING=1 QT_QPA_PLATFORM=xcb DISPLAY=:99 LIBGL_ALWAYS_SOFTWARE=1
Xvfb :99 -screen 0 1920x1080x24 -nolisten tcp &> "$OUT/kwin.log" &
sleep 3
gdb -q -batch -ex "handle SIGPIPE SIGUSR1 SIGUSR2 SIGCHLD SIGTERM nostop noprint pass" -ex run -ex "bt 25" --args plasmashell --no-respawn &> "$OUT/plasmashell.log" &
for ((i = 0; i < 90; i++)); do
    [[ "$(shell 'print(panels().length)')" =~ ^[1-9] ]] && break
    sleep 1
done
sleep 10

echo "widgets after the first login: $(count)"
# What the login service does (systemd --user does not run here).
/usr/lib/choutes/music-widgets apply
sleep 5
check "three widgets on the desktop" '[[ "$(count)" == 3 ]]'
check "Settings switch reads on" '[[ "$(/usr/lib/choutes/music-widgets status)" == on ]]'
shot 01-no-music 8

# Music plays: a tone for the visualizer, a test track for the lyrics line and the player card.
python3 - "$OUT/tone.wav" <<'PY'
import math, struct, sys, wave
rate = 44100
with wave.open(sys.argv[1], "w") as w:
    w.setnchannels(2); w.setsampwidth(2); w.setframerate(rate)
    frames = bytearray()
    for n in range(rate * 4):
        t = n / rate
        beat = 0.55 + 0.45 * abs(math.sin(math.pi * 2 * t))
        v = beat * (0.35 * math.sin(2 * math.pi * 110 * t) + 0.25 * math.sin(2 * math.pi * 440 * t)
                    + 0.15 * math.sin(2 * math.pi * 1760 * t) + 0.1 * math.sin(2 * math.pi * 5000 * t))
        s = int(max(-1, min(1, v)) * 20000)
        frames += struct.pack("<hh", s, s)
    w.writeframes(bytes(frames))
PY
( while true; do pw-play "$OUT/tone.wav" 2>/dev/null || paplay "$OUT/tone.wav" 2>/dev/null || sleep 1; done ) &
tone=$!
python3 "$here/fake-player.py" choutes_sample "ChoutesOS Sample Player" "Sample Song" "ChoutesOS Test" "Test Album" &
music=$!
shot 02-music-playing 15
shot 02b-music-playing-later 6

# A video plays instead: the widgets hide.
kill "$music"
python3 "$here/fake-player.py" mpv mpv "Sample Video" "" "" &
video=$!
shot 03-video-playing 9

# Music again, then the Settings switch off and on.
kill "$video"
python3 "$here/fake-player.py" choutes_sample "ChoutesOS Sample Player" "Sample Song" "ChoutesOS Test" "Test Album" &
music=$!
sleep 8
/usr/lib/choutes/music-widgets off
check "switch off takes the widgets off" '[[ "$(count)" == 0 ]]'
check "Settings switch reads off" '[[ "$(/usr/lib/choutes/music-widgets status)" == off ]]'
check "kdeglobals keeps off" '[[ "$(kreadconfig6 --file kdeglobals --group ChoutesOS --key MusicWidgets)" == false ]]'
shot 04-switch-off 4
/usr/lib/choutes/music-widgets apply
check "login keeps them off" '[[ "$(count)" == 0 ]]'
/usr/lib/choutes/music-widgets on
check "switch on puts them back" '[[ "$(count)" == 3 ]]'
shot 05-switch-on 12

# Animations and transparency off in Settings: the widgets still come and go, without a fade.
kwriteconfig6 --file kdeglobals --group KDE --key AnimationDurationFactor 0
kwriteconfig6 --file kdeglobals --group ChoutesOS --key TransparencyEffects false
shot 07-effects-off 6

# After a reset of the desktop layout the login service puts the widgets back.
shell 'var all = desktops(); for (var d = 0; d < all.length; d++) { var w = all[d].widgets(); for (var i = 0; i < w.length; i++) w[i].remove(); }' >/dev/null
check "layout reset removes them" '[[ "$(count)" == 0 ]]'
/usr/lib/choutes/music-widgets apply
check "login puts them back after a reset" '[[ "$(count)" == 3 ]]'
shot 08-after-reset 10

grep -n -i 'hasConfigurationInterface\|ChoutesMusicGate\|choutes' "$OUT/plasmashell.log" | head -40 > "$OUT/qml-messages.txt"
check "no QML error from the ChoutesOS changes" '! grep -q -i "error" "$OUT/qml-messages.txt"'
kill "$music" "$tone" 2>/dev/null
exit "$fail"
