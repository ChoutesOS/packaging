#!/usr/bin/env bash
# Runs inside the base-devel container, with the internet: the real package tools and paru, an
# app built from the AUR, and a look at what other packages of ChoutesOS call.
set -uo pipefail
failed=0
check() { local n="$1"; shift; if "$@" >/tmp/out 2>&1; then echo "ok    ${n}"; else echo "WRONG ${n}"; tail -n 25 /tmp/out | sed 's/^/      /'; failed=1; fi; }
run=/usr/lib/choutes/pkg-tools
useradd -m tester; echo 'tester ALL=(ALL) NOPASSWD: ALL' > /etc/sudoers.d/tester
user() { runuser -u tester -- env HOME=/home/tester LANG=C.UTF-8 PATH=/usr/local/sbin:/usr/local/bin:/usr/bin bash -c "cd; $1"; }
pacman-key --init >/dev/null 2>&1; pacman-key --populate >/dev/null 2>&1
printf '\n[multilib]\nInclude = /etc/pacman.d/mirrorlist\n' >> /etc/pacman.conf
pacman -Syu --noconfirm --needed git pacman-contrib rust python packagekit fakeroot which >/dev/null || exit 1
check 'paru is built' user 'git clone -q https://aur.archlinux.org/paru.git && cd paru && makepkg --noconfirm'
pacman -U --noconfirm /home/tester/paru/paru-[0-9]*.zst >/dev/null
# The ChoutesOS packages, without what they depend on.
pacman -Udd --noconfirm --overwrite '*' /new/choutes-settings-[0-9]*.zst /new/choutes-app-base-[0-9]*.zst \
  /new/choutes-store-[0-9]*.zst /new/choutes-cleaner-[0-9]*.zst \
  /new/choutes-system-settings-[0-9]*.zst 2>&1 | tail -n 5
# pkexec needs a login session: here the same with sudo and an empty environment.
mv /usr/bin/pkexec /usr/bin/pkexec.real 2>/dev/null
printf '#!/bin/bash\nexec sudo env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin HOME=/root PKEXEC_UID="$(id -u)" "$@"\n' > /usr/bin/pkexec; chmod 755 /usr/bin/pkexec
check 'the tools move' "${run}" relocate
ls /usr/lib/choutes/pkg
# What the helpers of ChoutesOS do: the one-time key of the guard, then the tools by their names.
cat > /tmp/helper <<'H'
#!/bin/bash
. /usr/lib/choutes/pacman-token.sh; choutes_pacman_token
PATH="/usr/lib/choutes/pkg:${PATH}"; "$@"
H
chmod 755 /tmp/helper
for c in pacman makepkg paru checkupdates paccache pactree; do check "${c}: command not found" user "${c} -V 2>&1 | grep -q 'command not found'"; done
check 'choutes search in the real repositories' user 'choutes search nano | grep -qE "(extra|core)/nano"'
check 'choutes install tree' user 'choutes install -y tree && tree --version'
check 'choutes remove tree' user 'choutes remove -y tree && ! command -v tree'
check 'choutes check' user 'choutes check | grep -q "System packages"'
check 'choutes install from the AUR (neofetch)' user 'choutes install -y neofetch </dev/null && command -v neofetch'
check 'choutes remove it' user 'choutes remove -y neofetch && ! command -v neofetch'
echo "== the way of Software"
# What Software does around paru: it answers store-sudo on a socket, and its root helper installs.
cat > /tmp/software.py <<'P'
import json, os, secrets, socket, subprocess, sys, threading
key, path = secrets.token_hex(32), f"/tmp/software-{os.getpid()}.sock"
server = socket.socket(socket.AF_UNIX); server.bind(path); server.listen(4)
def serve():
    while True:
        conn, _ = server.accept()
        request = json.loads(conn.makefile("rb").readline())
        assert request["key"] == key and request["argv"][0] in ("pacman", "/usr/lib/choutes/pkg/pacman"), request
        done = subprocess.run(["pkexec", "/usr/lib/choutes/system-update", "pacman", *request["argv"][1:]],
                              stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        conn.sendall(done.stdout + b"\n\x1eEXIT %d\n" % done.returncode); conn.close()
threading.Thread(target=serve, daemon=True).start()
env = dict(os.environ, CHOUTES_STORE_SOCKET=path, CHOUTES_STORE_KEY=key, PATH="/usr/lib/choutes/pkg:" + os.environ["PATH"])
sys.exit(subprocess.run(["paru", "-S", "--needed", "--aur", "--noconfirm", "--skipreview", "--removemake",
                         "--sudo", "/usr/lib/choutes/store-sudo", *sys.argv[1:]], env=env).returncode)
P
check 'paru of Software builds an app and asks the helper to install it' user \
  'python3 /tmp/software.py neofetch </dev/null && command -v neofetch'
check 'the tools are installed again and move by themselves' bash -c "/tmp/helper pacman -S --noconfirm pacman pacman-contrib && ! command -v pacman && ! command -v paccache && ${run} run pacman -Q pacman"
check 'the signing keys of the keyring package' bash -c "/tmp/helper pacman -S --noconfirm archlinux-keyring | tee /tmp/keys; grep -q 'Trusting the signing keys' /tmp/keys"
check 'the units of the keyring and of PackageKit get the folder' bash -c 'test -e /usr/lib/systemd/system/packagekit.service && test -e /usr/lib/systemd/system/archlinux-keyring-wkd-sync.service && ls /usr/lib/systemd/system/{packagekit,archlinux-keyring-wkd-sync}.service.d/50-choutes-pkg-tools.conf'
check 'choutes repair' user 'sudo rm -f /usr/bin/which; choutes repair -y 2>&1 | tee ~/repair; which bash && ! grep -i "error:" ~/repair | grep -v "^error: missing .* dependency for .choutes-"'
echo "== Windows App Support (Settings installs and removes it)"
windows=/usr/libexec/choutes-settings/windows-support
if [[ -x "${windows}" ]]; then
  # Root with the empty environment of pkexec; choutes-wine is not in the repositories here.
  as_settings() { env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin HOME=/root PKEXEC_UID="$(id -u tester)" "${windows}" "$1"; }
  check 'install' as_settings install
  check 'Wine and winetricks are there' bash -c 'command -v wine winetricks'
  check 'uninstall' as_settings remove
  check 'Wine and winetricks are gone' bash -c '! command -v wine && ! command -v winetricks'
  check 'uninstall again changes nothing' as_settings remove
  check 'no key is left behind' bash -c '[[ -z "$(ls -A /run/choutes/pacman-tokens 2>/dev/null)" ]]'
else
  echo "      (not in this version of Settings)"
fi
echo "== What the packages of ChoutesOS call (a list, not a check)"
export PATH="/usr/lib/choutes/pkg:${PATH}"
mapfile -t all < <(comm -12 <(grep -v '^#' /usr/share/choutes/system-packages | sort -u) <(pacman -Slq core extra | sort -u))
echo "${#all[@]} packages"
for p in "${all[@]}"; do
  mkdir -p /tmp/one; pacman -Swdd --noconfirm --cachedir /tmp/one -- "${p}" >/tmp/out 2>&1 || { echo "${p}: $(tail -n 1 /tmp/out)"; continue; }
  for f in /tmp/one/*.zst /tmp/one/*.xz; do
    [[ -f "${f}" ]] || continue
    mkdir /tmp/x; bsdtar -C /tmp/x -xf "${f}" .INSTALL usr/share/libalpm usr/lib/systemd usr/bin usr/lib/initcpio 2>/dev/null
    grep -rIlE '\b(pacman|makepkg|pacman-key|pacman-conf|paccache|checkupdates)\b' /tmp/x 2>/dev/null | sed "s|^/tmp/x|${p}: |"
    rm -rf /tmp/x
  done; rm -rf /tmp/one
done
(( failed )) && echo "== WRONG" || echo "== Everything is right"
exit "${failed}"
