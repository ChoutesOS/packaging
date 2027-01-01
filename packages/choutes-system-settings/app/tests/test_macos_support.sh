#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# data/libexec/macos-support (root) and data/libexec/macos (user) against a
# folder that stands for the computer, with pacman and Darling played by
# small programs.
[ -n "${BASH_VERSION:-}" ] || exec bash "$0"
set -u
SOURCE_DIR=${SOURCE_DIR:-$(cd "$(dirname "$0")/.." && pwd)}
root_helper=$SOURCE_DIR/data/libexec/macos-support
user_helper=$SOURCE_DIR/data/libexec/macos
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
failures=0
check() { if eval "$1"; then :; else failures=$((failures + 1)); echo "FAIL: $2"; fi; }

R=$tmp/r
H=$tmp/home
log=$tmp/log
export log R tmp H
mkdir -p "$tmp/bin" "$R/opt/darling/bin" "$R/proc/sys/user" "$R/var/cache/pacman/pkg" "$H"
echo 60000 > "$R/proc/sys/user/max_user_namespaces"
: > "$log"

program() { { echo '#!/bin/bash'; cat; } > "$1"; chmod +x "$1"; }
program "$tmp/bin/df" <<'EOS'
printf 'Filesystem 1048576-blocks Used Available Capacity Mounted\nx 1 1 %s 1%% /\n' "$(cat "$tmp/free" 2>/dev/null || echo 90000)"
EOS
program "$tmp/bin/pacman" <<'EOS'
echo "pacman $*" >> "$log"
case "$1" in
-Sp) [ -e "$tmp/no-network" ] && exit 1; printf '400000000\n5000000\n' ;;
-Sw) head -c 3000000 /dev/zero > "$R/var/cache/pacman/pkg/x.part"
     [ -e "$tmp/slow" ] && exec sleep 60
     sleep 1.5 ;;
-S) touch "$tmp/package" ;;
-Qq) [ -e "$tmp/package" ] ;;
-Rs) rm "$tmp/package" ;;
esac
EOS
program "$tmp/bin/notify-send" <<'EOS'
printf '%s\n' "$@" > "$tmp/notice"
EOS
# nothing of Darling runs, except when the test says so
program "$tmp/bin/pgrep" <<'EOS'
[ -e "$tmp/running" ]
EOS

# Darling: the Mac's own files are those of the folder ~/.darling, and a disk
# image is a folder of the same name with .contents at the end
program "$R/opt/darling/bin/darling" <<'EOS'
echo "darling $*" >> "$log"
[ "$DARLING_ROOTLESS" = 1 ] || { echo "not rootless" >> "$log"; exit 1; }
there() { case "$1" in
    /Volumes/SystemRoot/*) echo "${1#/Volumes/SystemRoot}" ;;
    /Volumes/*) echo "$(cat "$tmp/attached")${1#/Volumes/Some Disk}" ;;
    *) echo "$H/.darling$1" ;; esac; }
case "$1 ${2:-}" in
"prefix detect") [ -d "$H/.darling" ] ;;
"prefix create") mkdir -p "$H/.darling/Applications" "$H/.darling.workdir/work"; echo '{}' > "$H/.darling/.darling-prefix"; chmod 000 "$H/.darling.workdir/work" ;;
"shutdown ") rm -f "$tmp/running" ;;
"exec "*) touch "$tmp/running"
    [ -e "$tmp/stays" ] && while [ -e "$tmp/running" ]; do sleep 0.1; done
    [ ! -e "$tmp/crash" ] ;;
"shell /usr/bin/hdiutil")
    if [ "$3" = attach ]; then
        image=$(there "$4"); [ -d "$image.contents" ] || exit 1
        echo "$image.contents" > "$tmp/attached"
        printf '/dev/disk1          \tGUID_partition_scheme          \t\n/dev/disk1s1        \tApple_HFS                      \t/Volumes/Some Disk\n'
    else rm "$tmp/attached"; fi ;;
"shell /bin/ls") ls -1 "$(there "$4")" ;;
"shell /bin/cp") cp -R "$(there "$4")" "$(there "$5")" ;;
"shell /bin/mv") mv "$(there "$3")" "$(there "$4")" ;;
"shell /bin/rm") rm -rf "$(there "$4")" ;;
"shell /usr/sbin/installer") [ ! -e "$tmp/bad-pkg" ] && touch "$H/.darling/installed-pkg" ;;
*) exit 1 ;;
esac
EOS
# an app of these tests says in a file which processors it is for
program "$R/opt/darling/bin/darling-appinfo" <<'EOS'
app=${!#}
echo "appinfo $app" >> "$log"
[ -e "$app/Contents/Info.plist" ] || { echo '{"apps":[{"error":"no"}]}'; exit 1; }
[ "$2" = --icon-out ] && echo png > "$3"
name=$(basename "$app" .app); name=${name#.choutes-new-}
printf '{"apps":[{"name":"%s","display_name":"%s","version":"1.0","architectures":[%s],"executable":"%s","error":null}]}' \
    "$name" "$name" "$(cat "$app/Contents/Info.plist")" "$app/Contents/MacOS/x"
EOS
app() { mkdir -p "$1/Contents/MacOS"; printf '%s' "${2:-\"x86_64\"}" > "$1/Contents/Info.plist"; }

root() { env -u PKEXEC_UID CHOUTES_ROOT="$R" PATH="$tmp/bin:$PATH" bash "$root_helper" "$@"; }
user() { env -u XDG_DATA_HOME -u XDG_STATE_HOME -u XDG_CACHE_HOME HOME="$H" CHOUTES_ROOT="$R" PATH="$tmp/bin:$PATH" python3 -I "$user_helper" "$@"; }
# the page keeps the helper's standard input open while it installs
install_macos() { root install > "$tmp/out" < <(exec sleep "${1:-60}"); }
last() { tail -n 1 "$tmp/out"; }

# what stops an installation is said before anything is changed
echo 900 > "$tmp/free"
root install > "$tmp/out" </dev/null; check '[ $? -eq 1 ] && [ "$(last)" = error:disk ]' "a full disk was not said"
echo 3700 > "$tmp/free"
root install > "$tmp/out" </dev/null; check '[ "$(last)" = error:disk ]' "the download was not counted in the space"
rm "$tmp/free"; touch "$tmp/no-network"
install_macos; check '[ "$(last)" = error:download ]' "no internet was not said"
rm "$tmp/no-network"; touch "$tmp/slow"
install_macos 1; check '[ "$(last)" = error:canceled ]' "closing the input did not cancel"
check '! grep -q "pacman -S --needed" "$log"' "a canceled installation installed something"
rm "$tmp/slow" "$R/var/cache/pacman/pkg/x.part"
install_macos; check '[ $? -eq 0 ] && [ -e "$tmp/package" ]' "install failed"
check 'grep -q "^progress:[0-9]*:405$" "$tmp/out"' "no progress of the download"
check '[ "$(last)" = step:setup ]' "the set-up was not said"

# the Mac apps
check 'user info | grep -q "\"installed\": true.*\"problem\": \"\".*\"apps\": \[\]"' "wrong info"
echo 0 > "$R/proc/sys/user/max_user_namespaces"
check 'user info | grep -q "\"problem\": \"blocked\""' "a PC that refuses user namespaces was not said"
echo 60000 > "$R/proc/sys/user/max_user_namespaces"

D="$tmp/a b"; mkdir "$D"
echo text > "$D/note.txt"
check '[ "$(user install "$D/note.txt")" = error:file ]' "a text file was taken"
check '[ "$(user install "$D/none.dmg")" = error:file ]' "a missing file was taken"
check '[ ! -e "$H/.darling" ]' "Darling was set up for a file it cannot read"
echo x > "$D/it's \$1.dmg"; app "$D/it's \$1.dmg.contents/My App.app"; ln -s /Applications "$D/it's \$1.dmg.contents/Applications"
user install "$D/it's \$1.dmg" > "$tmp/out"; check '[ $? -eq 0 ]' "an app in a .dmg was not installed"
check 'grep -qx step:setup "$tmp/out" && [ "$(last)" = "app:My App" ]' "the new app was not said: $(cat "$tmp/out")"
check '[ -e "$H/.darling/Applications/My App.app/Contents/Info.plist" ] && [ ! -e "$tmp/attached" ]' "the app is not there, or its disk stayed"
entry=$(ls "$H"/.local/share/applications/choutes-macos-*.desktop)
id=$(basename "$entry" .desktop); id=${id#choutes-macos-}
check 'grep -qx "Name=My App" "$entry" && grep -qx "Exec=/usr/libexec/choutes-settings/macos menu $id" "$entry"' "wrong menu entry"
check 'grep -q "^Icon=$H/.local/share/choutes/macos-icons/$id.png" "$entry"' "the app has no icon"
check '! command -v desktop-file-validate >/dev/null || desktop-file-validate "$entry"' "the menu entry is not valid"
: > "$log"; user info > "$tmp/out"
check 'grep -q "\"id\": \"$id\", \"name\": \"My App\", \"version\": \"1.0\"" "$tmp/out"' "the app is not in the list"
check '! grep -q appinfo "$log"' "an app that did not change was read again"

echo x > "$D/arm.dmg"; app "$D/arm.dmg.contents/Arm.app" '"arm64"'
user install "$D/arm.dmg" > "$tmp/out"; check '[ "$(last)" = error:arm ]' "an app for Apple silicon was taken"
check '[ -z "$(ls -A "$H/.darling/Applications" | grep -i arm)" ] && [ ! -e "$tmp/attached" ]' "the app for Apple silicon stayed"
echo x > "$D/empty.dmg"; mkdir "$D/empty.dmg.contents"
user install "$D/empty.dmg" > "$tmp/out"; check '[ "$(last)" = error:empty ]' "an empty image was not said"
echo x > "$D/bad.dmg"
user install "$D/bad.dmg" > "$tmp/out"; check '[ "$(last)" = error:file ]' "a broken image was not said"
printf 'xar!rest' > "$D/tool.pkg"
user install "$D/tool.pkg" > "$tmp/out"; check '[ $? -eq 0 ] && [ -e "$H/.darling/installed-pkg" ]' "a .pkg was not installed"
touch "$tmp/bad-pkg"
user install "$D/tool.pkg" > "$tmp/out"; check '[ "$(last)" = error:pkg ]' "a .pkg that failed was not said"
if command -v bsdtar >/dev/null; then
    app "$tmp/z/Zipped.app"; ln -s MacOS "$tmp/z/Zipped.app/Contents/Link"
    (cd "$tmp/z" && bsdtar -cf "$D/z.zip" --format zip Zipped.app)
    user install "$D/z.zip" > "$tmp/out"; check '[ "$(last)" = app:Zipped ]' "an app in a .zip was not installed"
    check '[ -L "$H/.darling/Applications/Zipped.app/Contents/Link" ]' "the links in the app are gone"
    check '[ -z "$(ls "$H/.cache")" ]' "the unpacked files stayed"
fi

check 'user launch "$id" && grep -qF "darling exec $H/.darling/Applications/My App.app/Contents/MacOS/x" "$log"' "the app was not opened"
check 'user info | grep -q "\"running\": true"' "an open app was not said"
touch "$tmp/crash"; check '[ "$(user launch "$id")" = error:crash ]' "an app that closed at once was not said"
check '[ ! -e "$tmp/notice" ]' "the page needs no notification"
check '[ "$(LANGUAGE=en user menu "$id")" = error:crash ] && grep -qx "My App closed right away" "$tmp/notice"' "no notification for an app from the menu"
# closed on purpose, by the page or by removing the package: that is no crash
rm -f "$tmp/notice" "$tmp/running"; touch "$tmp/stays"; mkdir -p "$R/run"
closing() {
    user menu "$id" > "$tmp/out" & local app=$!
    for _ in $(seq 100); do [ -e "$tmp/running" ] && break; sleep 0.1; done
    "$@"; wait "$app"
}
package_closes() { touch "$R/run/choutes-darling.closed"; rm "$tmp/running"; }
closing user stop; check '[ ! -s "$tmp/out" ] && [ ! -e "$tmp/notice" ]' "an app closed by the page was said to have crashed"
closing package_closes; check '[ ! -s "$tmp/out" ] && [ ! -e "$tmp/notice" ]' "an app closed by the removal was said to have crashed"
rm "$tmp/stays"; sleep 0.1; check '[ "$(user launch "$id")" = error:crash ]' "a crash after that was not said"
rm "$tmp/crash"; touch "$tmp/running"
check '[ "$(user launch ../../x)" = error:missing ]' "a wrong app was opened"
check 'user stop && [ ! -e "$tmp/running" ]' "the Mac apps were not closed"
check 'user remove "$id" && [ ! -e "$H/.darling/Applications/My App.app" ] && [ ! -e "$entry" ]' "the app was not deleted"

# removing: the person's Mac apps stay unless asked for
root remove > "$tmp/out"; check '[ $? -eq 0 ] && [ ! -e "$tmp/package" ]' "remove failed"
root remove > "$tmp/out"; check '[ $? -eq 0 ]' "removing twice failed"
app "$H/.darling/Applications/Last.app"; user info >/dev/null
mv "$R/opt/darling" "$R/opt/gone"
check 'user info | grep -q "\"installed\": false"' "Darling was still said to be there"
user tidy; check '[ -z "$(ls "$H/.local/share/applications")" ] && [ -d "$H/.darling" ]' "tidy did not leave it as it should"
user purge; check '[ $? -eq 0 ] && [ ! -e "$H/.darling" ] && [ ! -e "$H/.darling.workdir" ]' "the Mac files stayed"
mkdir -p "$tmp/other/keep" && touch "$tmp/other/.darling-prefix"; ln -s "$tmp/other" "$H/.darling"
user purge; check '[ -d "$tmp/other/keep" ]' "purge followed a link"
root 2>/dev/null; check '[ $? -eq 2 ]' "no command was accepted"

[ "$failures" -eq 0 ] && echo "macos support: ok"
exit "$failures"
