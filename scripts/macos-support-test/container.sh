#!/usr/bin/env bash
# What the package does on this system, in a privileged container with a virtual screen.
# Usage: container.sh PACKAGE_DIR OUT_DIR
set -uo pipefail
IN="$1"; OUT="$2"; HERE=$(cd "$(dirname "$0")" && pwd)
pacman -Syu --noconfirm --needed vulkan-swrast xorg-server-xvfb xorg-xwininfo imagemagick openbox jq file ttf-dejavu ffmpeg \
  > /tmp/pacman.log 2>&1 || { tail -20 /tmp/pacman.log; exit 1; }
pacman -U --noconfirm "${IN}"/*.pkg.tar.zst > /tmp/install.log 2>&1 || { tail -40 /tmp/install.log; exit 1; }
tail -5 /tmp/install.log; du -sh /opt/darling; ls -l /opt/darling/bin; ldconfig -p | grep /opt/darling
echo "== host libraries missing"
find /opt/darling/bin /opt/darling/libexec/darling/lib -type f -exec sh -c 'ldd "$1" 2>/dev/null | grep "not found" | sed "s|^|$1|"' _ {} \; | sort -u
useradd -m -u 1000 tester 2>/dev/null; chown tester /home/tester "${OUT}"
runuser -u tester -- env HOME=/home/tester OUT="${OUT}" bash "${HERE}/user.sh" | tee "${OUT}/user.log"
echo "== removing the package closes what is open"
runuser -u tester -- env HOME=/home/tester DARLING_ROOTLESS=1 DISPLAY=:7 bash -c 'mkdir -p -m 700 /tmp/run; export XDG_RUNTIME_DIR=/tmp/run; /opt/darling/bin/darling open -a Chess; sleep 5'
ps -eo pid,ppid,user,args | grep -E 'darling|launchd|Chess' | grep -v grep | head
pacman -Rs --noconfirm choutes-darling > /tmp/remove.log 2>&1; echo "-- remove: exit $?"; tail -5 /tmp/remove.log
echo "left running:"; ps -eo pid,ppid,user,args | grep -E 'darling|launchd|Chess' | grep -v grep | head
if [[ -e /opt/darling || -e /etc/ld.so.conf.d/choutes-darling.conf ]] || pgrep -x darlingserver >/dev/null; then echo "FAIL something stayed"; exit 1; fi
grep -q "^-- wav: exit 0" "${OUT}/user.log" || { echo "FAIL no sound was decoded"; exit 1; }
