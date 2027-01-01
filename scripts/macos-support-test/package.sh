#!/usr/bin/env bash
# Builds choutes-darling in a fresh system. Usage: package.sh SOURCE_DIR OUT_DIR [makepkg options]
set -euo pipefail
SRC="$1"; OUT="$2"; shift 2
pacman -Syu --noconfirm --needed base-devel nasm > /tmp/pacman.log 2>&1 || { tail -20 /tmp/pacman.log; exit 1; }
useradd -m builder; cp -r "${SRC}/packages/choutes-darling" /home/builder/pkg; chown -R builder: /home/builder/pkg "${OUT}"
cd /home/builder/pkg
runuser -u builder -- env PKGDEST="${OUT}" MAKEFLAGS="-j$(nproc)" COMPRESSZST="zstd -c -T0 -9 -" \
  makepkg --nodeps --noconfirm "$@" > /tmp/build.log 2>&1 || { tail -60 /tmp/build.log; sha256sum ./*; exit 1; }
tail -15 /tmp/build.log
echo "== sources"; sha256sum ./*.tar.xz *.desktop COPYRIGHT THIRD-PARTY-NOTICES.md SOURCE
echo "== package"; ls -l "${OUT}"; pacman -Qip "${OUT}"/*.pkg.tar.zst
echo "== libraries"; tar -tf "${OUT}"/*.pkg.tar.zst | grep -E 'lib/ffmpeg|usr/share|etc/'
