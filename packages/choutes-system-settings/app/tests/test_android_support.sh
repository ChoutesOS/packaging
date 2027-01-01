#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# data/libexec/android-support (root) and data/libexec/android (user) against a
# folder that stands for the computer, with pacman, waydroid and ufw played by
# small programs.
[ -n "${BASH_VERSION:-}" ] || exec bash "$0"
set -u
SOURCE_DIR=${SOURCE_DIR:-$(cd "$(dirname "$0")/.." && pwd)}
root_helper=$SOURCE_DIR/data/libexec/android-support
user_helper=$SOURCE_DIR/data/libexec/android
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
failures=0
check() { if eval "$1"; then :; else failures=$((failures + 1)); echo "FAIL: $2"; fi; }

R=$tmp/r
H=$tmp/home
log=$tmp/log
export log R tmp
mkdir -p "$tmp/bin" "$R/proc" "$R/var/lib" "$H/.local/share"
printf 'nodev\tproc\nnodev\tbinder\n' > "$R/proc/filesystems"
printf 'flags\t\t: fpu sse2 ssse3 sse4_2\n' > "$R/proc/cpuinfo"
printf 'MemTotal:       16000000 kB\n' > "$R/proc/meminfo"

program() { { echo '#!/bin/bash'; cat; } > "$tmp/bin/$1"; chmod +x "$tmp/bin/$1"; }
program ufw <<'EOS'
echo "ufw $*" >> "$log"
EOS
for quiet in busctl systemctl umount; do program $quiet </dev/null; done
program mountpoint <<'EOS'
exit 1
EOS
program df <<'EOS'
printf 'Filesystem 1048576-blocks Used Available Capacity Mounted\nx 1 1 %s 1%% /\n' "$(cat "$tmp/free" 2>/dev/null || echo 90000)"
EOS
program pacman <<'EOS'
echo "pacman $*" >> "$log"
case "$1" in
-S) touch "$tmp/package" ;;
-Qq) [ -e "$tmp/package" ] ;;
-Rs) rm "$tmp/package" ;;
esac
EOS
# init draws the progress as Waydroid 1.6 does
program waydroid <<'EOS'
echo "waydroid $*" >> "$log"
case "$1 ${2:-}" in
"init -s")
    [ -e "$tmp/no-network" ] && { echo "Failed to get system OTA channel"; exit 1; }
    printf '\r[Downloading]    0.0 MB/800.5 MB       0.0 kB/s(approx.) '
    printf '\r[Downloading]  400.2 MB/800.5 MB      20.0 MB/s(approx.) '
    [ -e "$tmp/slow" ] && exec sleep 60
    printf '[12:00:00] Validating system image\n[12:00:01] Extracting to x\n'
    printf '\r[Downloading]   10.0 MB/190.1 MB      20.0 MB/s(approx.) '
    mkdir -p "$R/var/lib/waydroid/rootfs" ;;
"status ") if [ -e "$tmp/running" ]; then printf 'Session:\tRUNNING\n'; else printf 'Session:\tSTOPPED\n'; fi ;;
"session start") touch "$tmp/running"; echo "[1] Android with user 0 is ready"; exec sleep 0.2 ;;
"session stop") rm -f "$tmp/running" ;;
"app install") cp "$3" "$tmp/app"
    { sleep 2; mkdir -p "$HOME/.local/share/applications"; touch "$HOME/.local/share/applications/waydroid.org.example.notes.desktop"; } >/dev/null 2>&1 & ;;
"app intent") [ "$3 $4" = "android.intent.action.DELETE package:org.example.notes" ] && rm -f "$tmp/app" ;;
"app list") [ -e "$tmp/app" ] && printf 'Name: Notes\npackageName: org.example.notes\ncategories:\n' ;;
esac
exit 0
EOS

root() { env -u PKEXEC_UID CHOUTES_ROOT="$R" CHOUTES_TEST_UID="$(id -u)" CHOUTES_TEST_HOME="$H" PATH="$tmp/bin:$PATH" bash "$root_helper" "$@"; }
user() { env -u XDG_DATA_HOME -u XDG_STATE_HOME HOME="$H" CHOUTES_ROOT="$R" PATH="$tmp/bin:$PATH" python3 -I "$user_helper" "$@"; }
# the page keeps the helper's standard input open while it installs
install_android() { root install > "$tmp/out" < <(exec sleep "${1:-60}" 2>/dev/null); }
last() { tail -n 1 "$tmp/out"; }

# what stops an installation is said before anything is changed
printf 'nodev\tproc\n' > "$R/proc/filesystems"
root install > "$tmp/out" </dev/null; check '[ $? -eq 1 ] && [ "$(last)" = error:kernel ]' "no binder was not said"
printf 'nodev\tproc\nnodev\tbinder\n' > "$R/proc/filesystems"
echo 900 > "$tmp/free"
root install > "$tmp/out" </dev/null; check '[ $? -eq 1 ] && [ "$(last)" = error:disk ]' "a full disk was not said"
rm "$tmp/free"
check '! grep -q pacman "$log" 2>/dev/null' "a package was installed on a PC that cannot run Android"

# no internet: nothing stays
touch "$tmp/no-network"
install_android; check '[ "$(last)" = error:download ]' "a failed download was not said"
check '[ ! -e "$R/var/lib/waydroid" ] && [ ! -e "$tmp/package" ]' "a failed installation left something"
rm "$tmp/no-network"

# closing the input cancels
touch "$tmp/slow"
install_android 1; check '[ "$(last)" = error:canceled ]' "closing the input did not cancel"
check '[ ! -e "$R/var/lib/waydroid" ] && [ ! -e "$tmp/package" ]' "a canceled installation left something"
rm "$tmp/slow"

: > "$log"
install_android; check '[ $? -eq 0 ]' "install failed"
check 'grep -qx "progress:1:400.2:800.5" "$tmp/out"' "no progress of the first part"
check 'grep -qx "progress:2:10.0:190.1" "$tmp/out"' "no progress of the second part"
check '[ "$(last)" = step:setup ]' "the set-up was not said"
check 'grep -qx "waydroid init -s VANILLA" "$log"' "not the image without Google apps"
check 'grep -qx "ufw route allow in on waydroid0" "$log"' "Android cannot go out through the firewall"
check 'grep -qx "Hidden=true" "$R/usr/local/share/applications/Waydroid.desktop"' "Waydroid's own entry shows in the Start menu"
check 'grep -q "multi_windows = true" "$R/var/lib/waydroid/waydroid.cfg"' "apps would share one window"

# the user's side
check 'user info | grep -q "\"installed\": true, \"running\": false, \"problem\": \"\""' "wrong info"
printf 'flags\t\t: fpu sse2\n' > "$R/proc/cpuinfo"
check 'user info | grep -q "\"problem\": \"cpu\""' "an old processor was not said"
check 'user info | grep -q "\"graphics\": \"processor\""' "no graphics card, yet one was said"
mkdir -p "$R/sys/class/drm/renderD128/device" "$R/sys/class/drm/renderD129/device"
echo DRIVER=nvidia > "$R/sys/class/drm/renderD128/device/uevent"
check 'user info | grep -q "\"graphics\": \"processor\""' "Android cannot draw with the NVIDIA driver"
echo DRIVER=amdgpu > "$R/sys/class/drm/renderD129/device/uevent"
check 'user info | grep -q "\"graphics\": \"card\""' "the second card was not found"

python3 -I - "$tmp" <<'PY'
# small .apk files: a manifest in Android's binary form and what each needs
import struct, sys, zipfile
def pool(words):
    data, offsets = b"", []
    for w in words:
        offsets.append(len(data))
        data += struct.pack("<H", len(w)) + w.encode("utf-16-le") + b"\0\0"
    data += b"\0" * (-len(data) % 4)
    start = 28 + 4 * len(words)
    return struct.pack("<HHIIIIII", 1, 28, start + len(data), len(words), 0, 0, start, 0) + struct.pack(f"<{len(words)}I", *offsets) + data
words = ["package", "manifest", "org.example.notes"]
element = struct.pack("<HHIIiiIHHHHHH", 0x102, 16, 56, 1, -1, -1, 1, 20, 20, 1, 0, 0, 0) + struct.pack("<iIiHBBI", -1, 0, 2, 8, 0, 3, 2)
body = pool(words) + element
manifest = struct.pack("<HHI", 3, 8, 8 + len(body)) + body
for name, files in {"notes": [], "arm": ["lib/arm64-v8a/x.so"], "both": ["lib/arm64-v8a/x.so", "lib/x86_64/x.so"]}.items():
    with zipfile.ZipFile(f"{sys.argv[1]}/{name}.apk", "w") as z:
        z.writestr("AndroidManifest.xml", manifest)
        for f in files:
            z.writestr(f, b"")
with zipfile.ZipFile(f"{sys.argv[1]}/bundle.xapk", "w") as z:
    z.writestr("base.apk", b"")
PY
echo hello > "$tmp/text.apk"
check '[ "$(user install "$tmp/arm.apk")" = error:arm ]' "an app for ARM only was taken"
check '[ "$(user install "$tmp/bundle.xapk")" = error:bundle ]' "a bundle was taken"
check '[ "$(user install "$tmp/text.apk")" = error:file ]' "a text file was taken"
check '[ "$(user install "$tmp/none.apk")" = error:file ]' "a missing file was taken"
check '[ ! -e "$tmp/running" ]' "Android was started for a file it cannot run"
check 'user install "$tmp/both.apk" && [ -e "$tmp/running" ] && [ -e "$tmp/app" ]' "an app with a PC part was refused"
check '[ -e "$H/.local/share/applications/waydroid.org.example.notes.desktop" ]' "the app was not in the Start menu yet"
check 'user remove org.example.notes && [ ! -e "$tmp/app" ]' "the app was not removed"
user launch '../x' 2>/dev/null; check '[ $? -eq 2 ]' "a wrong package name was accepted"
check 'user stop && [ ! -e "$tmp/running" ]' "Android was not stopped"

mkdir -p "$H/.local/share/applications" "$H/.local/share/waydroid/data"
printf '[Desktop Entry]\nName=Notes\nIcon=/x.png\n[Desktop Action a]\nName=Other\n' > "$H/.local/share/applications/waydroid.org.example.notes.desktop"
printf '[Desktop Entry]\nName=Settings\nNoDisplay=true\n' > "$H/.local/share/applications/waydroid.com.android.settings.desktop"
check 'user info | grep -qF "\"apps\": [{\"package\": \"org.example.notes\", \"name\": \"Notes\", \"icon\": \"/x.png\"}]"' "the Android apps are not listed as they should"

# removing: the user's files stay unless asked for
: > "$log"
root remove > "$tmp/out" 2>&1; check '[ $? -eq 0 ]' "remove failed"
check '[ ! -e "$R/var/lib/waydroid" ] && [ ! -e "$tmp/package" ]' "remove left Android"
check 'grep -qx "ufw route delete allow in on waydroid0" "$log"' "the firewall rule stayed"
check '[ -z "$(ls "$R/usr/local/share/applications")" ]' "the hidden entries stayed"
check '[ -d "$H/.local/share/waydroid/data" ]' "remove deleted the user's files"
root remove-data > "$tmp/out" 2>&1; check '[ $? -eq 0 ]' "remove-data failed on a PC without Android"
check '[ ! -e "$H/.local/share/waydroid" ] && [ -d "$H/.local/share/applications" ]' "remove-data deleted the wrong files"
mkdir -p "$tmp/other/keep"; ln -s "$tmp/other" "$H/.local/share/waydroid"
root remove-data > "$tmp/out" 2>&1
check '[ -d "$tmp/other/keep" ]' "remove-data followed a link"
user tidy; check '[ -z "$(ls "$H/.local/share/applications")" ]' "the Start menu kept Android apps"
root 2>/dev/null; check '[ $? -eq 2 ]' "no command was accepted"

[ "$failures" -eq 0 ] && echo "android support: ok"
exit "$failures"
