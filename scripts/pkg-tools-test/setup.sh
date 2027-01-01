#!/usr/bin/env bash
# Runs inside the base-devel container, started by run.sh: makes a small ChoutesOS with the old
# packages of /old, and repositories on the disk: /repo/now (the old packages, what they depend on
# as empty packages, and test apps) and /repo/next (the packages of /new), /repo/later (a newer
# version of the package tools, of an app, and of a signing keyring).
set -euo pipefail
useradd -m builder; useradd -m -u 1000 tester 2>/dev/null || useradd -m tester
echo 'tester ALL=(ALL) NOPASSWD: ALL' > /etc/sudoers.d/tester
mkdir -p /repo/{now,next,later} /work; chown builder /work
make() {   # make DIR: builds /work/DIR into the repository named in it
  chown -R builder "/work/$1"
  runuser -u builder -- bash -c "cd /work/$1 && PKGDEST=/work/$1 makepkg --nodeps --force --noconfirm >log 2>&1" || { tail -n 20 "/work/$1/log"; exit 1; }
}
info() { bsdtar -xOf "$1" .PKGINFO; }

# Empty packages for what the ChoutesOS packages need.
mapfile -t want < <(for p in /old/*.zst /new/*.zst; do info "${p}" | sed -n 's/^depend = //p'; done | sed 's/[<>=].*//' | sort -u)
own=" $(for p in /old/*.zst; do info "${p}" | sed -n 's/^pkgname = //p'; done | tr '\n' ' ')"
stubs=(fwupd baobab choutes-wallpapers choutes-cursors)     # system-update adds them (ADDED_PACKAGES)
for d in "${want[@]}"; do
  [[ "${own}" == *" ${d} "* ]] || pacman -T "${d}" >/dev/null || stubs+=("${d}")
done
mkdir /work/stubs
{ echo "pkgname=(${stubs[*]})"; echo "pkgver=99; pkgrel=1; arch=(any)"
  for d in "${stubs[@]}"; do
    case "${d}" in
      pacman-contrib) echo 'package_pacman-contrib() { install -Dm755 /dev/stdin "$pkgdir/usr/bin/checkupdates" <<<$'"'"'#!/bin/bash\n[[ "$(type -P pacman)" ]] || exit 1\nsudo /usr/lib/choutes/pkg-tools run pacman -Sy >/dev/null; pacman -Qu'"'"'; install -Dm755 /dev/stdin "$pkgdir/usr/bin/paccache" <<<$'"'"'#!/bin/bash\nexit 0'"'"'; }' ;;
      polkit) echo 'package_polkit() { install -Dm755 /dev/stdin "$pkgdir/usr/bin/pkexec" <<<$'"'"'#!/bin/bash\nexec sudo env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin HOME=/root PKEXEC_UID="$(id -u)" "$@"'"'"'; }' ;;
      *) echo "package_${d}() { :; }" ;;
    esac
  done; } > /work/stubs/PKGBUILD
make stubs; cp /work/stubs/*.zst /repo/now/

app() {   # app VERSION REPO: an app with a hook and an install script that ask the package tools
  mkdir "/work/app$1"
  cat > "/work/app$1/PKGBUILD" <<P
pkgname=test-app; pkgver=$1; pkgrel=1; arch=(any); pkgdesc='An app for the test'; install=test-app.install
package() {
  install -Dm644 /dev/stdin "\$pkgdir/usr/share/test-app/file" <<<"$1"
  install -Dm644 /dev/stdin "\$pkgdir/usr/share/libalpm/hooks/test-app.hook" <<<\$'[Trigger]\nType = Package\nOperation = Install\nOperation = Upgrade\nTarget = test-app\n[Action]\nWhen = PostTransaction\nExec = /usr/bin/bash -c "pacman -Q test-app > /var/log/test-app.hook"'
}
P
  printf 'post_install() { pacman -V >/dev/null && vercmp 1 2 >/dev/null && echo "$1" > /var/log/test-app.install; }\npost_upgrade() { post_install "$1"; }\n' > "/work/app$1/test-app.install"
  make "app$1"; cp "/work/app$1"/*.zst "/repo/$2/"
}
app 1 now; app 2 later

# The package tools again, as a newer version.
mkdir /work/tools; v="$(pacman -Q pacman | cut -d' ' -f2)"
pacman -Ql pacman | cut -d' ' -f2- | grep -v '/$' | while read -r f; do [[ ! -e "${f}" ]] || echo "${f#/}"; done > /work/files
tar -C / -cf /work/tools/files.tar -T /work/files
cat > /work/tools/PKGBUILD <<P
pkgname=pacman; pkgver=${v%-*}.1; pkgrel=1; arch=(x86_64); backup=(etc/pacman.conf etc/makepkg.conf); options=(!strip)
provides=($(pacman -Qi pacman | sed -n 's/^Provides *: //p' | sed 's/  */ /g'))
package() { tar -C "\$pkgdir" -xf "\$startdir/files.tar"; }
P
make tools; cp /work/tools/*.zst /repo/later/

# A new signing key.
export GNUPGHOME=/work/gpg; install -d -m 700 "${GNUPGHOME}"
gpg --batch --quick-gen-key --passphrase '' 'Test Key <test@example.org>' rsa2048 sign never 2>/dev/null
mkdir /work/keys; gpg --batch --export > /work/keys/test.gpg
gpg --batch --list-keys --with-colons | awk -F: '$1=="fpr"{print $10":4:"; exit}' > /work/keys/test-trusted; : > /work/keys/test-revoked
cat > /work/keys/PKGBUILD <<'P'
pkgname=choutes-keyring; pkgver=1; pkgrel=1; arch=(any)
package() { install -d "$pkgdir/usr/share/pacman/keyrings"; cd "$startdir"; [[ "$NEXT" ]] || return 0; install -m644 test.gpg test-trusted test-revoked "$pkgdir/usr/share/pacman/keyrings/"; }
P
make keys; cp /work/keys/*.zst /repo/now/; rm /work/keys/*.zst
sed -i 's/pkgver=1/pkgver=2/; s/\[\[ "$NEXT" \]\] || return 0; //' /work/keys/PKGBUILD; make keys; cp /work/keys/*.zst /repo/later/

cp /old/*.zst /repo/now/; cp /new/*.zst /repo/next/
install -d /repo/choutes; cp /repo/now/* /repo/choutes/; repo-add -q /repo/choutes/choutes.db.tar.gz /repo/choutes/*.zst
sed -i '/^\[core\]/,$d; s/^#*SigLevel.*/SigLevel = Never/; s/^DownloadUser/#&/; s/^NoExtract/#&/' /etc/pacman.conf
printf '[choutes]\nServer = file:///repo/choutes\n' >> /etc/pacman.conf
pacman-key --init; pacman-key --populate >/dev/null 2>&1
# The container has no Malay locale: only its name matters here.
[[ -e /usr/share/i18n/locales/ms_MY ]] || cp /usr/share/i18n/locales/en_GB /usr/share/i18n/locales/ms_MY
echo LANG=ms_MY.UTF-8 > /etc/locale.conf; printf 'ms_MY.UTF-8 UTF-8\nen_US.UTF-8 UTF-8\n' > /etc/locale.gen; locale-gen >/dev/null
pacman -Sy --noconfirm $(for p in /old/*.zst; do info "${p}" | sed -n 's/^pkgname = //p'; done) choutes-keyring
systemctl mask systemd-firstboot.service systemd-networkd-wait-online.service >/dev/null 2>&1
mkdir -p /usr/share/plasma/avatars     # a hook of the apps looks there
rm -rf /work
