#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# Gaming > Windows App Support: the root helper that installs and removes
# Wine, with a stand-in for pacman that records what it is asked to do.
set -u
SOURCE_DIR=${SOURCE_DIR:-$(cd "$(dirname "$0")/.." && pwd)}
helper="$SOURCE_DIR/data/libexec/windows-support"
dir=$(mktemp -d) || exit 1
trap 'rm -rf "$dir"' EXIT
fail() { echo "FAIL: $*"; exit 1; }

# the stand-in: -Si answers from $dir/repo, -Qq from $dir/installed, the rest is logged
cat > "$dir/pacman" <<'PAC'
#!/bin/sh
case "$1" in
-Si) grep -qx "$2" "$DIR/repo" ;;
-Qq) grep -qx "$2" "$DIR/installed" ;;
*) echo "$*" >> "$DIR/log" ;;
esac
PAC
chmod +x "$dir/pacman"
export DIR="$dir" CHOUTES_PACMAN="$dir/pacman"
unset PKEXEC_UID

run() { : > "$dir/log"; bash "$helper" "$@"; }

# Choutes Wine when the package lists have it
echo choutes-wine > "$dir/repo"; : > "$dir/installed"
run install || fail "install returned $?"
grep -qx -- "-S --needed --noconfirm choutes-wine winetricks" "$dir/log" || fail "install: $(cat "$dir/log")"

# plain Wine otherwise
: > "$dir/repo"
run install || fail "install (plain) returned $?"
grep -qx -- "-S --needed --noconfirm wine wine-mono wine-gecko winetricks" "$dir/log" || fail "plain install: $(cat "$dir/log")"

# remove takes only what is installed, winetricks included
printf 'winetricks\nwine\nwine-mono\n' > "$dir/installed"
run remove || fail "remove returned $?"
grep -qx -- "-Rs --noconfirm winetricks wine wine-mono" "$dir/log" || fail "remove: $(cat "$dir/log")"

# nothing installed: nothing to do
: > "$dir/installed"
run remove || fail "empty remove returned $?"
[ -s "$dir/log" ] && fail "empty remove ran pacman: $(cat "$dir/log")"

# a wrong command is an error
run bogus 2>/dev/null; [ $? -eq 2 ] || fail "bogus command did not return 2"

# the package tools are off every PATH on ChoutesOS: the helper looks for them in their folder
# first, and hooks that run during the change find them too
grep -q '^PACMAN=\$PKG/pacman$' "$helper" || fail "the helper no longer looks in /usr/lib/choutes/pkg first"
echo choutes-wine > "$dir/repo"
cat > "$dir/path-pacman" <<'PAC'
#!/bin/sh
case "$1" in -S*) echo "$PATH" > "$DIR/path" ;; esac
PAC
chmod +x "$dir/path-pacman"
CHOUTES_PACMAN="$dir/path-pacman" bash "$helper" install || fail "install (PATH) returned $?"
case "$(cat "$dir/path")" in /usr/lib/choutes/pkg:*) ;; *) fail "pacman runs without the package tools on PATH: $(cat "$dir/path")" ;; esac

# pacman never replaces the helper, so the one-time key is removed when it ends,
# and its exit status is the helper's
grep -q 'exec "\$PACMAN"' "$helper" && fail "the helper replaces itself with pacman"
printf '#!/bin/sh\nexit 3\n' > "$dir/bad-pacman"; chmod +x "$dir/bad-pacman"
CHOUTES_PACMAN="$dir/bad-pacman" bash "$helper" install; [ $? -eq 3 ] || fail "install hides a pacman failure"

# the stand-in is never used under pkexec
grep -q 'PKEXEC_UID' "$helper" || fail "the helper no longer checks PKEXEC_UID"
echo "windows-support: all checks passed"
