#!/usr/bin/env bash
# The choutes command and the package tools, on a small ChoutesOS that starts and restarts:
#   run.sh OLD NEW      folders with the packages before and after the change (choutes-settings and
#                       the packages of choutes-apps)
# Needs docker. Nothing of this computer is changed.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"; old="$(realpath "$1")"; new="$(realpath "$2")"
C=choutes-pkg-tools-test; failed=0
ok() { echo "ok    $1"; }
bad() { echo "WRONG $1"; failed=1; }
check() { local n="$1"; shift; if "$@" >/tmp/"${C}.out" 2>&1; then ok "${n}"; else bad "${n}"; tail -n 15 /tmp/"${C}.out" | sed 's/^/      /'; fi; }
in_() { docker exec "${C}" "$@"; }
sh_() { docker exec "${C}" bash -c "$1"; }
user() { docker exec -u tester -e LANG=ms_MY.UTF-8 -e HOME=/home/tester "${C}" bash -lc "$1"; }
start() {   # a start of the system, until it is up
  docker start "${C}" >/dev/null
  local i; for i in $(seq 60); do
    [[ "$(docker inspect -f '{{.State.Running}}' "${C}")" == true ]] || return 1
    sh_ 'systemctl is-system-running' 2>/dev/null | grep -qE 'running|degraded' && return 0; sleep 1
  done; return 1
}
restart_with_update() {   # a restart that installs an update: two starts
  sh_ '[[ -L /system-update ]]' || { echo "no update waits for the restart"; return 1; }
  in_ systemctl reboot >/dev/null 2>&1 || true; timeout 60 docker wait "${C}" >/dev/null
  docker start "${C}" >/dev/null; timeout 180 docker wait "${C}" >/dev/null || { docker logs --tail 30 "${C}"; return 1; }
  start
}
repo() { sh_ "cp /repo/$1/*.zst /repo/choutes/; /usr/lib/choutes/pkg-tools run repo-add -q -R /repo/choutes/choutes.db.tar.gz /repo/$1/*.zst 2>/dev/null || repo-add -q -R /repo/choutes/choutes.db.tar.gz /repo/$1/*.zst"; }
gone() {   # the command does not exist for anyone
  local cmd="$1" out
  out="$(user "${cmd} -V" 2>&1)" && return 1; [[ "${out}" == *"command not found"* ]] || { echo "${out}"; return 1; }
  out="$(sh_ "${cmd} -V" 2>&1)" && return 1; [[ "${out}" == *"command not found"* ]] || { echo "${out}"; return 1; }
  out="$(user "sudo ${cmd} -V" 2>&1)" && return 1; [[ "${out}" == *"command not found"* ]] || { echo "${out}"; return 1; }
  sh_ "! find /usr/bin /usr/local /opt /bin /sbin /usr/sbin -name '${cmd}' | grep ."
}

docker rm -f "${C}" "${C}-setup" >/dev/null 2>&1 || true
docker run --name "${C}-setup" -v "${here}:/test:ro" -v "${old}:/old:ro" -v "${new}:/new:ro" archlinux:base-devel bash /test/setup.sh >/tmp/"${C}.setup" 2>&1 \
  || { tail -n 30 /tmp/"${C}.setup"; exit 1; }
docker commit "${C}-setup" "${C}" >/dev/null; docker rm "${C}-setup" >/dev/null
# systemd needs the unified cgroups; a host with the older ones gives them on a mount of its own.
docker create -t --name "${C}" --privileged --cgroupns=private --tmpfs /run --tmpfs /tmp -e container=docker "${C}" /usr/bin/bash -c \
  '[[ -e /sys/fs/cgroup/cgroup.controllers ]] || { umount -R /sys/fs/cgroup; mount -t cgroup2 none /sys/fs/cgroup; }; exec /usr/lib/systemd/systemd' >/dev/null
start || { docker logs --tail 40 "${C}"; exit 1; }

echo "== The upgrade from the release, with the helpers of the release"
check 'the old system has pacman' user 'pacman -V'
repo next
check 'the old helper downloads the update' in_ /usr/lib/choutes/system-update offline-prepare system
check 'the old helper arms the restart' in_ /usr/lib/choutes/system-update offline-arm
check 'the restart installs it and the system starts' restart_with_update
check 'the result is ok' sh_ 'grep -q "\"state\": \"ok\"" /var/lib/choutes/offline-update/result.json || { cat /var/lib/choutes/offline-update/result.json; tail -n 30 /var/log/choutes-offline-update.log; false; }'
check 'no error in the log of the update' sh_ '! grep -v kernel/sysrq /var/log/choutes-offline-update.log | grep -iE "command not found|No such file|error:|failed to|returned exit"'
check 'the new version is installed' sh_ '/usr/lib/choutes/pkg-tools run pacman -Q choutes-settings choutes-app-base | tee /dev/stderr | grep -q "0.19.0-44"'

echo "== Only choutes"
for c in pacman pacman-key pacman-conf makepkg repo-add paru yay choutes-diag; do check "${c}: command not found" gone "${c}"; done
check 'vercmp stays' user 'vercmp 1 2'
check 'the service that moves the tools is fine' sh_ 'systemctl status choutes-pkg-tools.service | grep -q "status=0/SUCCESS"'

echo "== choutes"
check 'help in Malay' sh_ 'LANG=ms_MY.UTF-8 choutes help | grep -q "pasang aplikasi"'
check 'help in English' sh_ 'LANG=en_US.UTF-8 choutes help | grep -q "install apps"'
check 'search' user 'choutes search test-app | grep -q test-app'
check 'info' user 'choutes info test-app | grep -q "An app for the test"'
check 'install' user 'choutes install -y test-app'
check 'its install script and hook found the tools' sh_ 'grep -q 1-1 /var/log/test-app.install && grep -q "test-app 1-1" /var/log/test-app.hook'
check 'list' user 'choutes list | grep -q test-app'
check 'install again: already installed' user 'choutes install -y test-app | grep -q "sudah dipasang"'
check 'remove' user 'choutes remove -y test-app'
check 'it is gone' sh_ '[[ ! -e /usr/share/test-app/file ]]'
check 'a part of ChoutesOS is not removed' sh_ '! su tester -c "choutes remove -y choutes-settings" && [[ -x /usr/bin/choutes ]]'
check 'an unknown name' sh_ '! su tester -c "choutes install -y no-such-thing"'
check 'install for the next part' user 'choutes install -y test-app'
check 'check says up to date' user 'LANG=en_US.UTF-8 choutes check | grep -q "System packages: up to date"'

echo "== An update of the package tools, of the app, and of the keys, at a restart"
repo later
check 'check lists them' user 'choutes check | grep -q test-app'
check 'choutes update' user 'script -qec "choutes update -y" /dev/null </dev/null | tee /dev/stderr | grep -q "sudah sedia"'
check 'the restart installs it and the system starts' restart_with_update
check 'the result is ok' sh_ 'grep -q "\"state\": \"ok\"" /var/lib/choutes/offline-update/result.json || { tail -n 30 /var/log/choutes-offline-update.log; false; }'
check 'no error in the log of the update' sh_ '! sed "1,/Restarting/d" /var/log/choutes-offline-update.log | grep -v kernel/sysrq | grep -iE "command not found|No such file|error:|failed to|returned exit"'
check 'the new tools are in the private folder' sh_ '/usr/lib/choutes/pkg-tools run pacman -Q pacman | grep -q "\.1-1"'
for c in pacman makepkg pacman-key; do check "${c}: still command not found" gone "${c}"; done
check 'the app is updated' sh_ 'grep -qx 2 /usr/share/test-app/file && grep -q 2-1 /var/log/test-app.hook'
check 'the new key is trusted' sh_ '/usr/lib/choutes/pkg-tools run pacman-key --list-keys test@example.org'

echo "== choutes repair"
sh_ 'rm /usr/share/test-app/file; rm -rf /etc/pacman.d/gnupg; : > /var/lib/pacman/db.lck'
check 'repair in a terminal, in Malay' user 'script -qec "choutes repair -y" /dev/null </dev/null | tee /dev/stderr | grep -q "ChoutesOS telah dibaiki"'
check 'the file is back' sh_ 'grep -qx 2 /usr/share/test-app/file'
check 'the keys are back' sh_ '/usr/lib/choutes/pkg-tools run pacman-key --list-keys test@example.org'
check 'the lock is gone' sh_ '[[ ! -e /var/lib/pacman/db.lck ]]'
check 'pacman: still command not found' gone pacman

(( failed )) && { echo "== WRONG; the container ${C} is kept"; exit 1; }
docker rm -f "${C}" >/dev/null; docker rmi "${C}" >/dev/null
echo "== Everything is right"
