#!/usr/bin/env bash
# What Darling does on this system, in a privileged container with a virtual screen.
# Usage: container.sh BUILD_DIR OUT_DIR
set -uo pipefail
IN="$1"; OUT="$2"; HERE=$(cd "$(dirname "$0")" && pwd)
pacman -Syu --noconfirm --needed xz zstd libglvnd glu ocl-icd vulkan-icd-loader vulkan-swrast mesa libx11 libxcursor \
  libxext libxi libxrandr libxkbfile libxkbcommon wayland cairo fontconfig freetype2 libpng libjpeg-turbo giflib \
  libtiff dbus libpulse fuse2 llvm21-libs libatomic python xorg-server-xvfb xorg-xwininfo imagemagick openbox jq file ttf-dejavu \
  librsvg libpipewire xdg-user-dirs > /tmp/pacman.log 2>&1 || { tail -20 /tmp/pacman.log; exit 1; }
pacman -Ss '^ffmpeg' | grep -v '^ '
time (tar -xJf "${IN}"/*-macho.tar.xz -C / && tar -xJf "${IN}"/*-host-x86_64.tar.xz -C /)
du -sh /opt/darling; ls -l /opt/darling/bin
echo "== host libraries missing"
find /opt/darling/bin /opt/darling/libexec/darling/lib -type f -exec sh -c 'ldd "$1" 2>/dev/null | grep "not found" | sed "s|^|$1|"' _ {} \; | sort -u
[[ "${MODE:-root}" == root ]] || { chmod u-s /opt/darling/bin/darling; export DARLING_ROOTLESS=1; }
useradd -m -u 1000 tester 2>/dev/null; chown tester /home/tester "${OUT}"
runuser -u tester -- env HOME=/home/tester OUT="${OUT}" bash "${HERE}/user.sh"
