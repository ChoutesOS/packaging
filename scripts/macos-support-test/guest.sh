#!/bin/bash
# Runs in the test PC, as its user, inside the desktop session: installs macOS Support from its
# page in Settings, installs and opens Mac apps, then removes everything.
exec > >(tee /tmp/guest.log > /dev/ttyS0) 2>&1
H=/usr/libexec/choutes-settings
failures=0
say() { echo "== $*"; }
check() { if "${@:2}"; then echo "ok   $1"; else echo "FAIL $1"; failures=$((failures + 1)); fi; }
shot() { sleep "${2:-2}"; echo "@@SHOT $1"; sleep 2; }
memory() { free -m | awk 'NR == 2 { print "memory used: " $3 " MB" }'; }
seconds() { local from=$SECONDS; "$@"; local code=$?; echo "took $((SECONDS - from)) s, exit $code: $*"; return "$code"; }
page() { killall -q choutes-settings; sleep 1; choutes-settings "$@" >> /tmp/settings.log 2>&1 & sleep 8; }
page_at() { page --page apps/macos-support; }
id_of() { "$H/macos" info | python3 -c 'import json,sys; print(next((a["id"] for a in json.load(sys.stdin)["apps"] if a["name"] == sys.argv[1]), "none"))' "$1"; }

sleep 25; shot desktop
say "the PC"
uname -r; df -h / | tail -1; memory
sysctl user.max_user_namespaces kernel.unprivileged_userns_clone 2>&1
"$H/macos" info; check "this PC can run Darling" bash -c "$H/macos info | grep -q '\"problem\": \"\"'"
page_at; shot page-before

say "install"
install_macos() { sudo "$H/macos-support" install < <(exec sleep 3600); return "${PIPESTATUS[0]}"; }
seconds install_macos; check "macOS Support installs" [ $? -eq 0 ]
sudo tail -5 /var/log/choutes-macos-support.log
"$H/macos" info
page_at; shot page-installed

say "Chess"
"$H/macos" demo > /tmp/chess1 & sleep 45; shot chess
memory; "$H/macos" info
check "Chess is open" pgrep -x darlingserver
seconds "$H/macos" stop; sleep 2
check "Close all closes it" bash -c '! pgrep -x darlingserver'
tail -20 ~/.local/state/choutes/macos-support.log

for file in ~/Downloads/*; do
  say "$file"
  seconds "$H/macos" install "$file"; code=$?
  case "$file" in
  *arm64*) check "an app for Apple silicon is refused" [ $code -eq 1 ] ;;
  *) check "${file##*/} installs" [ $code -eq 0 ]; [ $code -eq 0 ] || tail -40 ~/.local/state/choutes/macos-support.log ;;
  esac
done
"$H/macos" info; ls -l ~/.local/share/applications ~/.local/share/choutes/macos-icons
cat ~/.local/share/applications/choutes-macos-*.desktop
check "the menu entries are valid" desktop-file-validate ~/.local/share/applications/choutes-macos-*.desktop
page_at; shot page-apps
page --open-mac ~/Downloads/vlc.dmg; shot page-open-file; killall choutes-settings

for name in VLC LocalSend; do
  say "$name"
  "$H/macos" menu "$(id_of "$name")" & sleep 35; shot "app-$name"
  check "$name stays open" pgrep -x darlingserver
  memory; "$H/macos" stop; sleep 3
done
tail -60 ~/.local/state/choutes/macos-support.log

say "delete an app"
seconds "$H/macos" remove "$(id_of LocalSend)"; check "LocalSend is deleted" [ ! -e ~/.darling/Applications/LocalSend.app ]
check "its menu entry is gone" bash -c '! grep -lq "^Name=LocalSend" ~/.local/share/applications/*.desktop'

say "remove, with Chess open"
"$H/macos" demo > /tmp/chess2 & chess=$!; sleep 15
du -sh ~/.darling /opt/darling
seconds sudo "$H/macos-support" remove; check "macOS Support is removed" [ $? -eq 0 ]
sudo tail -5 /var/log/choutes-macos-support.log
wait $chess; cat /tmp/chess2; check "closing Chess that way is not called a crash" [ ! -s /tmp/chess2 ]
sleep 2; check "nothing of it still runs" bash -c '! pgrep -x darlingserver'
check "the package is gone" bash -c '! /usr/lib/choutes/pkg/pacman -Qq choutes-darling 2>/dev/null && [ ! -e /opt/darling ]'
"$H/macos" purge; check "the Mac files are deleted" [ ! -e ~/.darling ]
check "its working folder too" [ ! -e ~/.darling.workdir ]
check "no menu entry stays" bash -c '[ -z "$(ls ~/.local/share/applications/choutes-macos-* 2>/dev/null)" ]'
page_at; shot page-removed
cat /tmp/settings.log | sort | uniq -c | tail -30
sudo dmesg | grep -iE 'segfault|oom' | tail; tail -20 /tmp/kwin.log
echo "failures: $failures"
echo "@@DONE $((failures > 0))"
sleep 60
