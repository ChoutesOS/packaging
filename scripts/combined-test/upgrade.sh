#!/usr/bin/env bash
# Runs as root inside the base-devel container: does everything that goes to Beta next install
# together? Nothing is signed or published.
#   upgrade.sh stable|beta|fresh NEW      NEW: a folder with the packages that were built
# stable, beta: a system with every package that the channel has now, updated with pacman -Syu
# fresh: a new system with every package of the next Beta
set -uo pipefail
mode="$1"; new="$2"; T=/target; failed=0
ok() { echo "ok    $1"; }
bad() { echo "WRONG $1"; failed=1; }
pool=https://packages.choutes.com/x86_64
case "${mode}" in stable) live="${pool}" ;; *) live=https://packages.choutes.com/beta/x86_64 ;; esac

pacman-key --init >/dev/null 2>&1; pacman-key --populate >/dev/null 2>&1
pacman-key --add /src/packages/choutes-keyring/choutes.gpg >/dev/null 2>&1
for k in $(cut -d: -f1 /src/packages/choutes-keyring/choutes-trusted); do pacman-key --lsign-key "${k}" >/dev/null 2>&1; done

# The next database: the one of the channel, with the new packages added.
mkdir -p /next; curl -fsSL -o /next/choutes.db.tar.gz.in "${live}/choutes.db" || exit 1
mkdir /tmp/d; bsdtar -C /tmp/d -xf /next/choutes.db.tar.gz.in; rm /next/choutes.db.tar.gz.in
bsdtar -C /tmp/d -czf /next/choutes.db.tar.gz $(ls /tmp/d); ln -sf choutes.db.tar.gz /next/choutes.db
cp "${new}"/*.pkg.tar.zst /next/; rm -f /next/*-debug-*
ls /tmp/d | sort > /tmp/live.txt
repo-add -q /next/choutes.db.tar.gz /next/*.pkg.tar.zst >/dev/null || exit 1
bsdtar -tf /next/choutes.db.tar.gz | sed -n 's|^\([^/]*\)/$|\1|p' | sort > /tmp/next.txt
echo "== What changes against ${mode}"; diff /tmp/live.txt /tmp/next.txt | grep '^[<>]'

conf() {   # conf FILE now|next
  { printf '[options]\nArchitecture = auto\nParallelDownloads = 8\nSigLevel = Required DatabaseOptional\nDisableSandbox\n[choutes]\n'
    if [[ "$2" == now ]]; then printf 'Server = %s\nServer = %s\n' "${live}" "${pool}"
    else printf 'SigLevel = Never\nServer = file:///next\nServer = %s\n' "${pool}"; fi
    printf '[core]\nInclude = /etc/pacman.d/mirrorlist\n[extra]\nInclude = /etc/pacman.d/mirrorlist\n[multilib]\nInclude = /etc/pacman.d/mirrorlist\n'; } > "$1"
}
conf /tmp/now.conf now; conf /tmp/next.conf next
P() { local c="$1"; shift; pacman --root "${T}" --dbpath "${T}/var/lib/pacman" --config "${c}" --cachedir /cache --gpgdir /etc/pacman.d/gnupg \
  --hookdir "${T}/etc/pacman.d/hooks" --logfile /tmp/pacman.log --noconfirm --ask 4 "$@"; }
mkdir -p "${T}"/{proc,sys,dev,run,tmp,etc/pacman.d} "${T}/var/lib/pacman" /cache
mount -t proc proc "${T}/proc"; mount --rbind /sys "${T}/sys"; mount --rbind /dev "${T}/dev"; mount -t tmpfs run "${T}/run"

# What a system never has all at once (Usage Profile picks printing or printing-off), what belongs to
# the kernel, to the install medium, or is big and unchanged.
skip='^(linux-choutes.*|.*nvidia.*|choutes-printing-off|choutes-calamares-config|choutes-proton|choutes-kernel.*|shim-signed|.*-debug)$'
names() { sed -E 's/-[^-]+-[^-]+$//' "$1" | grep -vE "${skip}" | sort -u; }
if [[ "${mode}" == fresh ]]; then mapfile -t set_ < <(names /tmp/next.txt); c=/tmp/next.conf; else mapfile -t set_ < <(names /tmp/live.txt); c=/tmp/now.conf; fi
# A package that another one of the set replaces is not chosen as well.
if [[ "${mode}" == fresh ]]; then
  gone=" $(for p in /next/*.pkg.tar.zst; do bsdtar -xOf "${p}" .PKGINFO | sed -n 's/^replaces = //p'; done | sed 's/[<>=].*//' | tr '\n' ' ')"
  keep=(); for n in "${set_[@]}"; do [[ "${gone}" == *" ${n} "* ]] || keep+=("${n}"); done; set_=("${keep[@]}")
fi
base=(base sudo); [[ "${mode}" == fresh ]] || base+=(plasma-desktop kwin)
echo "== Installing ${#set_[@]} packages of ChoutesOS: ${set_[*]}"
if P "${c}" -Sy "${base[@]}" "${set_[@]}" >/tmp/install.log 2>&1; then ok "the ${mode} system is installed"
else bad "the ${mode} system is installed"; grep -vE '^(installing|downloading| )' /tmp/install.log | tail -n 60; exit 1; fi
df -h / | tail -1

if [[ "${mode}" != fresh ]]; then
  P "${c}" -Q | sort > /tmp/before.txt
  # The one-time key that Software and Settings give to their own updates.
  install -d -m 700 "${T}/run/choutes/pacman-tokens"; key="$(od -An -tx1 -N32 /dev/urandom | tr -d ' \n')"
  (umask 077; : > "${T}/run/choutes/pacman-tokens/${key}"); export CHOUTES_PACMAN_TOKEN="${key}"
  echo "== The update"
  if P /tmp/next.conf -Syu >/tmp/update.log 2>&1; then ok "pacman -Syu finishes"
  else bad "pacman -Syu finishes"; tail -n 80 /tmp/update.log; fi
  grep -nEi 'replace|conflict|warning|error|failed|not found|No such' /tmp/update.log | head -60
  P /tmp/next.conf -Q | sort > /tmp/after.txt
  echo "== Installed versions, before and after"; diff /tmp/before.txt /tmp/after.txt | grep '^[<>]'
  P /tmp/next.conf -Syu >/tmp/again.log 2>&1; grep -q 'there is nothing to do' /tmp/again.log && ok "a second update has nothing to do" || { bad "a second update has nothing to do"; tail -n 20 /tmp/again.log; }
else
  grep -nEi 'warning|error|failed|not found|No such' /tmp/install.log | head -60
fi

echo "== The result"
P /tmp/next.conf -Dk >/tmp/dk 2>&1 && ok "every dependency is there" || { bad "every dependency is there"; cat /tmp/dk; }
for p in $(P /tmp/next.conf -Qq | grep -E '^(choutes|tritron|plasma-setup)'); do
  out="$(P /tmp/next.conf -Qk "${p}" 2>&1 | grep -v ' 0 missing files')"; [[ -z "${out}" ]] || { echo "      ${out}" | head -5; miss=1; }
done; [[ -z "${miss:-}" ]] && ok "no file of ChoutesOS is missing" || bad "no file of ChoutesOS is missing"
# The newest version of each built package is the one that is installed.
for f in /next/*.pkg.tar.zst; do
  n="$(bsdtar -xOf "${f}" .PKGINFO | sed -n 's/^pkgname = //p')"; v="$(bsdtar -xOf "${f}" .PKGINFO | sed -n 's/^pkgver = //p')"
  have="$(P /tmp/next.conf -Q "${n}" 2>/dev/null)"; [[ "${have}" == "${n} ${v}" ]] || echo "      built ${n} ${v}, installed: ${have:-nothing}"
done
for n in choutes-welcome choutesos-welcome; do P /tmp/next.conf -Qq 2>/dev/null | grep -qx "${n}" && bad "${n} is gone" || ok "${n} is gone"; done
# Programs and libraries of the new packages find every library they need.
bsd="$(for f in /next/*.pkg.tar.zst; do bsdtar -tf "${f}"; done | grep -E '(^usr/bin/|\.so(\.[0-9.]+)?$|^usr/lib/)' | sort -u)"
lost=0; while read -r f; do
  [[ -f "${T}/${f}" && ! -L "${T}/${f}" ]] && head -c4 "${T}/${f}" | grep -q ELF || continue
  l="$(LC_ALL=C chroot "${T}" ldd "/${f}" 2>&1 | grep -E 'not found|undefined symbol')"; [[ -z "${l}" ]] || { echo "      /${f}: ${l}" | head -4; lost=1; }
done <<<"${bsd}"; (( lost )) && bad "every library is found" || ok "every library is found"
# The package tools have the place and the links that this version gives them.
chroot "${T}" /usr/lib/choutes/pkg-tools relocate >/tmp/rel 2>&1 && ok "the package tools move" || { bad "the package tools move"; cat /tmp/rel; }
chroot "${T}" /usr/bin/bash -c 'command -v pacman' && bad "pacman is not a command" || ok "pacman is not a command"
chroot "${T}" /usr/bin/bash -c 'choutes --version || choutes help' 2>&1 | head -4
echo "== Files that the update kept beside the new ones"; find "${T}/etc" -name '*.pacnew' -o -name '*.pacsave' | sed "s|^${T}||"
# A system whose owner had the earlier launcher gets the new one with the update.
if grep -q 'echo tritron-launcher' "${T}/usr/lib/choutes/system-update"; then
  P /tmp/next.conf -Sp tritron-launcher >/tmp/tl 2>&1 && ok "tritron-launcher, which system-update adds, is in the repository" \
    || { bad "tritron-launcher, which system-update adds, is in the repository"; tail -n 2 /tmp/tl; }
fi
(( failed )) && echo "== WRONG" || echo "== Everything is right"
exit "${failed}"
