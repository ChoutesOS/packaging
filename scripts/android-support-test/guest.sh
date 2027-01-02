#!/bin/bash
# Runs in the test PC, as its user, inside the desktop session: installs Android Support the
# way Settings does, starts Android, installs and opens an app, then removes everything.
exec > >(tee /tmp/guest.log > /dev/ttyS0) 2>&1
H=/usr/libexec/choutes-settings
failures=0
say() { echo "== $*"; }
check() { if "${@:2}"; then echo "ok   $1"; else echo "FAIL $1"; failures=$((failures + 1)); fi; }
shot() { sleep "${2:-2}"; echo "@@SHOT $1"; sleep 2; }
memory() { free -m | awk 'NR == 2 { print "memory used: " $3 " MB" }'; }
# X Y, 0..1 of the Settings window, which a KWin rule keeps at 160,100 and 1280x800 of 1600x1000
click() { awk -v x="$1" -v y="$2" 'BEGIN { printf "@@CLICK %.4f %.4f\n", (160 + x * 1280) / 1600, (100 + y * 800) / 1000 }'; }
# the package tools are off everybody's PATH
waydroid_package() { PATH=/usr/lib/choutes/pkg:$PATH pacman -Qq waydroid >/dev/null 2>&1; }
no_waydroid_package() { ! waydroid_package; }
seconds() { local from=$SECONDS; "$@"; local code=$?; echo "took $((SECONDS - from)) s, exit $code: $*"; return "$code"; }

say "the PC"
/usr/lib/qt6/bin/qml /opt/test/wallpaper.qml >/tmp/wallpaper.log 2>&1 &
for _ in $(seq 60); do curl -fsI https://ota.waydro.id >/dev/null 2>&1 && break; sleep 1; done
uname -r; grep binder /proc/filesystems; zgrep ANDROID /proc/config.gz
sudo ufw status verbose
"$H/android" info
memory; df -h / | tail -1
shot desktop
cat /tmp/wallpaper.log
check "pacman is not found in a terminal" bash -lc '! command -v pacman && ! sudo sh -c "command -v pacman"'
check "the package tools are in their place" [ -x /usr/lib/choutes/pkg/pacman ]
# opens the page of Settings; each step opens it anew, so its buttons are where they are expected
settings=
open_page() {
  [ -n "$settings" ] && { kill "$settings"; wait "$settings"; } 2>/dev/null
  LANG=${1:-C.UTF-8} LANGUAGE=${1%%_*} choutes-settings --page apps/android >/tmp/settings.log 2>&1 & settings=$!
  sleep 10
}
page() { open_page "$2"; shot "$1"; grep -i android /tmp/settings.log; }
# NAME SECONDS COMMAND: waits until COMMAND is true
within() { local end=$((SECONDS + $2)); until "${@:3}"; do [ $SECONDS -gt $end ] && break; sleep 1; done; check "$1" "${@:3}"; }
page page-before
page page-german de_DE.UTF-8
busctl --user call org.kde.KWin /KWin org.kde.KWin supportInformation | sed 's/\\n/\n/g' | grep -iE 'compositing type|opengl renderer|blur' | head

say "install"
# Settings keeps the helper's input open; closing it cancels
install_android() { sudo "$H/android-support" install < <(exec sleep 3600) | awk -F: '/^progress/ { if ($3 - last > 100 || $3 < last) { print; last = $3 } next } { print }'; return "${PIPESTATUS[0]}"; }
seconds install_android; check "Android Support installs" [ $? -eq 0 ]
check "its package is there" waydroid_package
sudo tail -30 /var/log/choutes-android-support.log
sudo du -sh /var/lib/waydroid /var/lib/waydroid/images/*; sudo ls -la /var/lib/waydroid
sudo ufw status verbose
"$H/android" info

say "start"
seconds "$H/android" start; check "Android starts" [ $? -eq 0 ]
cat ~/.local/state/choutes/android.log
memory
waydroid status
seconds waydroid app list
sudo dmesg | grep -i binder | tail -20
sudo waydroid shell -- getprop | grep -E 'ro.build.version.(release|sdk)|multi_windows|ro.hardware.(egl|gralloc|vulkan)|boot_completed'
"$H/android" info

say "the internet from Android"
sleep 15
sudo waydroid shell -- dumpsys connectivity | grep -oE 'VALIDATED|EVER_VALIDATED' | sort | uniq -c
check "Android reaches the internet" sudo waydroid shell -- sh -c 'printf "HEAD / HTTP/1.0\r\nHost: example.com\r\n\r\n" | nc -w 10 example.com 80 | head -1 | grep -q HTTP'
sudo nft list ruleset | grep -c waydroid

say "an app"
for apk in /opt/test/*.apk; do
  seconds "$H/android" install "$apk"; check "$(basename "$apk") installs" [ $? -eq 0 ]
done
sleep 5
ls -la ~/.local/share/applications
"$H/android" info
package=$("$H/android" info | python3 -c 'import json,sys; a=json.load(sys.stdin)["apps"]; print(next((x["package"] for x in a if "fossify" in x["package"]), a[0]["package"] if a else ""))')
page page-app
echo "opening $package"
seconds "$H/android" launch "$package"
shot app 25
seconds "$H/android" open
shot full-ui 15
memory
sudo dmesg | grep -iE 'binder|segfault|oom' | tail -20
sudo waydroid shell -- logcat -d -b crash | tail -20
there() { sudo waydroid shell -- pm list packages "$package" | grep -q .; }
sudo waydroid shell -- logcat -c
seconds "$H/android" remove "$package"
sleep 12
# Android asks in a window of its own
echo "@@SHOT remove"; sleep 2
confirm() { echo "@@KEY tab"; sleep 1; echo "@@KEY tab"; sleep 1; echo "@@KEY ret"; }
confirm
entry=~/.local/share/applications/waydroid."$package".desktop
gone() { ! there && [ ! -e "$entry" ]; }
within "the app and its Start menu entry are gone" 30 gone

say "stop and remove"
seconds "$H/android" stop; check "Android stops" [ $? -eq 0 ]
sleep 3; memory
seconds sudo PKEXEC_UID=1000 "$H/android-support" remove-data; check "Android Support is removed" [ $? -eq 0 ]
"$H/android" tidy
sudo cat /var/log/choutes-android-support.log | tail -30
check "the package is gone" no_waydroid_package
check "the Android image is gone" [ ! -e /var/lib/waydroid ]
check "the Android files are gone" [ ! -e ~/.local/share/waydroid ]
check "the firewall is as before" bash -c '! sudo ufw status | grep -q waydroid0'
ip link show waydroid0 2>&1 | head -1
"$H/android" info

say "the same, with the buttons of the page"
working() { pgrep -f "$H/android" >/dev/null; }
ready() { [ -d /var/lib/waydroid/rootfs ] && ! working; }
open_page
click .931 .2267; shot ui-downloading 12
within "Install on the page" 300 ready
shot ui-installed 4
open_page
click .926 .385; sleep 6; echo "@@TYPE /opt/test/calculator.apk"; shot ui-choose 5; echo "@@KEY ret"
shot ui-adding 4
added() { [ -e "$entry" ] && ! working; }
within "Choose file on the page" 240 added
shot ui-added 4
open_page
click .862 .475; shot ui-app 25
check "Open on the page" sh -c "sudo waydroid shell -- dumpsys activity activities | grep -i resumed | grep -q $package"
open_page
click .93 .475; shot ui-remove 12; confirm
within "Remove on the page" 30 gone
shot ui-removed 6
open_page
click .931 .2267
stopped() { waydroid status | head -1 | grep -q STOPPED && ! working; }
within "Stop on the page" 60 stopped
shot ui-stopped 4
open_page
click .93 .638; sleep 2; click .33 .5325; shot ui-uninstall 2
echo "@@KEY ret"; sleep 5; check "Enter alone deletes nothing" [ -d ~/.local/share/waydroid ]
click .40 .6275
removed() { [ ! -e /var/lib/waydroid ] && [ ! -e ~/.local/share/waydroid ] && no_waydroid_package && ! working; }
within "Uninstall on the page, with the files" 120 removed
shot ui-uninstalled 4
cat /tmp/settings.log | tail -20

cat /tmp/kwin.log | tail -20
echo "failures: $failures"
echo "@@DONE $((failures > 0))"
sleep 60
