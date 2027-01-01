#!/usr/bin/env bash
# The part of container.sh that runs as a plain user.
export PATH="/opt/darling/bin:${PATH}" XDG_RUNTIME_DIR=/tmp/run DISPLAY=:7 DARLING_ROOTLESS=1
mkdir -p -m 700 "${XDG_RUNTIME_DIR}"; cd "${HOME}" || exit 1
step() { # NAME SECONDS COMMAND...
  local name="$1" limit="$2" from=${SECONDS} code; shift 2
  echo "== ${name}: $*"; timeout -k 5 "${limit}" "$@" < /dev/null 2>&1 | head -60; code=${PIPESTATUS[0]}
  echo "-- ${name}: exit ${code}, $((SECONDS - from)) s"
}
shot() { import -window root "${OUT}/$1.png" 2>/dev/null; xwininfo -root -tree | grep '"' | head -20; }
Xvfb :7 -screen 0 1280x800x24 >/dev/null 2>&1 & sleep 1; openbox >/dev/null 2>&1 &
step status 30 darling status --json
step create 240 darling prefix create
du -sh .darling
step version 120 darling shell sw_vers
step uname 60 darling shell uname -a
step apps 60 darling shell ls /Applications /System/Library/CoreServices
curl -fsSL -o jq https://github.com/jqlang/jq/releases/latest/download/jq-macos-amd64 && chmod +x jq && file jq 2>/dev/null
step jq 60 darling exec "${HOME}/jq" -n '{answer: (6*7)}'
for app in Chess TextEdit; do
  step "open-${app}" 90 darling open -a "${app}"; sleep 15; shot "${app}"
done
step shutdown 60 darling shutdown
page=https://get.videolan.org/vlc/last/macosx/
file=$(curl -fsSL "${page}" | grep -oE 'vlc-[0-9.]+-intel64\.dmg' | sort -u | tail -1)
curl -fsSL -o vlc.dmg "${page}${file}"; ls -l vlc.dmg
echo "== the disk image opened from the desktop"
step dmg-open 120 darling open "${HOME}/vlc.dmg"; sleep 10; shot dmg
step attach 180 darling shell hdiutil attach "/Volumes/SystemRoot${HOME}/vlc.dmg"
step info 60 darling shell hdiutil info -plist
step copy 180 darling shell sh -c 'cp -R "/Volumes/VLC media player/VLC.app" /Applications/'
step detach 60 darling shell hdiutil detach "/Volumes/VLC media player"
find .darling -maxdepth 3 | head -40; stat -c '%U %a %n' .darling .darling.workdir .darling/Applications 2>/dev/null
step appinfo 30 darling-appinfo --json "${HOME}/.darling/Applications/VLC.app"
step sync 120 darling-desktop sync
ls -l .local/share/applications; cat .local/share/applications/*.desktop | tail -20
id=$(darling-desktop list --json | jq -r '.apps[] | select(.name == "VLC") | .app_id'); scope=$(darling-desktop list --json | jq -r .scope)
step launch-VLC 60 darling-desktop launch "${scope}" "${id}"; sleep 20; shot VLC
step kill 60 darling shutdown
curl -fsSL -o node.pkg "https://nodejs.org/dist/latest-v22.x/$(curl -fsSL https://nodejs.org/dist/latest-v22.x/ | grep -oE 'node-v[0-9.]+\.pkg' | head -1)"; ls -l node.pkg
step pkg 240 darling shell installer -pkg "/Volumes/SystemRoot${HOME}/node.pkg" -target /
step node 90 darling shell /usr/local/bin/node -e 'console.log(process.platform, process.version, 6*7)'
curl -fsSL -o localsend.dmg "$(curl -fsSL https://api.github.com/repos/localsend/localsend/releases/latest | jq -r '[.assets[].browser_download_url | select(endswith(".dmg"))][0]')"; ls -l localsend.dmg
step attach2 120 darling shell hdiutil attach "/Volumes/SystemRoot${HOME}/localsend.dmg"
step copy2 120 darling shell sh -c 'cp -R /Volumes/LocalSend*/*.app /Applications/; ls /Applications'
step open-LocalSend 60 darling open -a LocalSend; sleep 25; shot LocalSend
step prefs 60 darling open -a "System Preferences"; sleep 10; shot Preferences
ffmpeg -loglevel error -f lavfi -i "sine=440:duration=3" sound.mp3; ffmpeg -loglevel error -f lavfi -i "sine=440:duration=3" sound.m4a; ls -l sound.*
step afinfo 60 darling shell afinfo "/Volumes/SystemRoot${HOME}/sound.mp3"
step afconvert 60 darling shell afconvert -f WAVE -d LEI16 "/Volumes/SystemRoot${HOME}/sound.mp3" /tmp/out.wav
step afinfo-m4a 60 darling shell afinfo "/Volumes/SystemRoot${HOME}/sound.m4a"
step wav 30 darling shell sh -c 'ls -l /tmp/out.wav; file /tmp/out.wav; test -s /tmp/out.wav'
step usage 30 du -sh .darling; free -m
step shutdown2 60 darling shutdown
echo "== the prefix taken away"
step delete 60 darling prefix delete --force; ls -la
