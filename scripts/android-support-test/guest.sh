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
seconds() { local from=$SECONDS; "$@"; local code=$?; echo "took $((SECONDS - from)) s, exit $code: $*"; return "$code"; }

say "the PC"
for _ in $(seq 60); do curl -fsI https://ota.waydro.id >/dev/null 2>&1 && break; sleep 1; done
uname -r; grep binder /proc/filesystems; zgrep ANDROID /proc/config.gz
sudo ufw status verbose
"$H/android" info
memory; df -h / | tail -1
shot desktop
# the page of Settings, as it is now
page() {
  choutes-settings --page apps/android >/tmp/settings.log 2>&1 & local settings=$!
  shot "$1" 12
  grep -i android /tmp/settings.log
  kill "$settings"; wait "$settings" 2>/dev/null
}
page page-before

say "install"
# Settings keeps the helper's input open; closing it cancels
install_android() { sudo "$H/android-support" install < <(exec sleep 3600) | awk -F: '/^progress/ { if ($3 - last > 100 || $3 < last) { print; last = $3 } next } { print }'; return "${PIPESTATUS[0]}"; }
seconds install_android; check "Android Support installs" [ $? -eq 0 ]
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
seconds "$H/android" remove "$package" & removal=$!
sleep 20
if there; then
  # Android asks in a window of its own
  sudo waydroid shell -- logcat -d | grep -iE "$package|PackageInstaller|uninstall|waydroid|platformservice|denied" | tail -40
  echo "@@SHOT remove"; sleep 2
  echo "@@KEY tab"; sleep 1; echo "@@KEY tab"; sleep 1; echo "@@SHOT remove-keys"; sleep 2; echo "@@KEY ret"
fi
wait "$removal"; check "the app is removed" [ $? -eq 0 ]
if there; then
  sudo waydroid shell -- logcat -d | tail -60
  seconds sudo waydroid shell -- pm uninstall "$package"
  there || echo "pm uninstall removed it"
fi
check "its Start menu entry is gone" [ ! -e ~/.local/share/applications/waydroid."$package".desktop ]

say "stop and remove"
seconds "$H/android" stop; check "Android stops" [ $? -eq 0 ]
sleep 3; memory
seconds sudo PKEXEC_UID=1000 "$H/android-support" remove-data; check "Android Support is removed" [ $? -eq 0 ]
"$H/android" tidy
sudo cat /var/log/choutes-android-support.log | tail -30
check "the package is gone" bash -c '! pacman -Qq waydroid 2>/dev/null'
check "the Android image is gone" [ ! -e /var/lib/waydroid ]
check "the Android files are gone" [ ! -e ~/.local/share/waydroid ]
check "the firewall is as before" bash -c '! sudo ufw status | grep -q waydroid0'
ip link show waydroid0 2>&1 | head -1
"$H/android" info
cat /tmp/kwin.log | tail -20
echo "failures: $failures"
echo "@@DONE $((failures > 0))"
sleep 60
