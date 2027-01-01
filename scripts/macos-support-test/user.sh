#!/usr/bin/env bash
# The part of container.sh that runs as a plain user.
export PATH="/opt/darling/bin:${PATH}" XDG_RUNTIME_DIR=/tmp/run DISPLAY=:7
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
step list 120 darling-desktop list --json
for app in Chess TextEdit; do
  step "open-${app}" 90 darling open -a "${app}"; sleep 15; shot "${app}"
done
step shutdown 60 darling shutdown
curl -fsSL -o vlc.dmg "$(curl -fsSL https://get.videolan.org/vlc/last/macosx/ | grep -oE 'vlc-[0-9.]+-intel64\.dmg' | sort -u | tail -1 | sed 's|^|https://get.videolan.org/vlc/last/macosx/|')" ; ls -l vlc.dmg
step attach 180 darling shell hdiutil attach "/Volumes/SystemRoot${HOME}/vlc.dmg"
step volumes 60 darling shell ls /Volumes
step copy 180 darling shell sh -c 'cp -R /Volumes/VLC*/VLC.app /Applications/ && ls /Applications'
step list2 120 darling-desktop list --json
step open-VLC 90 darling open -a VLC; sleep 25; shot VLC
step ps 30 ps aux
step shutdown2 60 darling shutdown
tail -40 .darling/private/var/log/dserver.log
