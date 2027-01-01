#!/usr/bin/env bash
# Screenshots of the Task Manager (choutes-task-manager) in a container: dark and light
# colours, three pages, and the dark Processes page with the UI module it used before.
# Usage: shots.sh SOURCE_DIR OUT_DIR
set -euo pipefail
SRC="$1"; OUT="$2"
mkdir -p "${OUT}"; chmod 777 "${OUT}"
sed -i 's/^#\?ParallelDownloads.*/ParallelDownloads = 10/' /etc/pacman.conf
pacman -Syu --noconfirm --needed base-devel git python xorg-server-xvfb imagemagick xdotool \
  noto-fonts ttf-jetbrains-mono inter-font dbus mesa plasma-integration breeze >/dev/null
useradd -m builder
cp -r "${SRC}" /tmp/src && chown -R builder: /tmp/src
P=/tmp/src/packages/choutes-task-manager
deps="$(bash -c "source ${P}/PKGBUILD; printf '%s\n' \"\${depends[@]}\" \"\${makedepends[@]}\"")"
pacman -S --noconfirm --needed ${deps} >/dev/null
runuser -u builder -- bash -c "cd ${P} && makepkg --nodeps --force --noconfirm" >/tmp/build.log 2>&1 \
  || { tail -80 /tmp/build.log; echo "FAIL  choutes-task-manager does not build"; exit 1; }
echo "ok    choutes-task-manager builds"
pacman -U --noconfirm "$(ls ${P}/choutes-task-manager-*.pkg.tar.zst | head -1)" >/dev/null

# The ChoutesOS colours, as the theme package makes them.
A=/tmp/src/packages/choutes-plasma-theme/choutes-plasma-theme-assets-0.7.0.tar.gz
tar -xzOf "${A}" assets/usr/share/color-schemes/ChoutesDark.colors | awk '
    /^\[/ { group = $0 }
    group ~ /^\[Colors:(Window|View|Header|Complementary)\]/ { sub(/^BackgroundNormal=.*/, "BackgroundNormal=0,0,0"); sub(/^BackgroundAlternate=.*/, "BackgroundAlternate=13,13,13") }
    group == "[Colors:Button]" { sub(/^BackgroundNormal=.*/, "BackgroundNormal=28,28,28"); sub(/^BackgroundAlternate=.*/, "BackgroundAlternate=36,36,36") }
    group == "[Colors:Tooltip]" { sub(/^BackgroundNormal=.*/, "BackgroundNormal=22,22,22"); sub(/^BackgroundAlternate=.*/, "BackgroundAlternate=28,28,28") }
    group == "[WM]" { sub(/^activeBackground=.*/, "activeBackground=0,0,0"); sub(/^inactiveBackground=.*/, "inactiveBackground=0,0,0") }
    { print }' > /tmp/dark.colors
cp /tmp/src/packages/choutes-plasma-theme/ChoutesLight.colors /tmp/light.colors

useradd -m -s /bin/bash wafiq
Xvfb :99 -screen 0 1280x800x24 +extension GLX >/dev/null 2>&1 &
sleep 2
cat > /tmp/session.sh <<'EOS'
#!/usr/bin/env bash
set -uo pipefail
OUT="$1"; TAG="$2"
mkdir -p ~/.config/choutes
for mode in dark light; do
  [[ "${TAG}" == before && "${mode}" == light ]] && continue
  cp "/tmp/${mode}.colors" ~/.config/kdeglobals
  printf '\n[ChoutesOS]\nTransparencyEffects=false\n' >> ~/.config/kdeglobals
  for page in 0 1 6; do
    [[ "${TAG}" == before && "${page}" != 0 ]] && continue
    printf '[TaskManager]\nstartPage=%s\nspeed=normal\nnavOpen=true\n' "${page}" > ~/.config/choutes/choutes-taskmanager.conf
    QT_QPA_PLATFORMTHEME=kde choutes-task-manager >>"${OUT}/taskmanager.log" 2>&1 &
    pid=$!; wid=""
    for _ in $(seq 1 60); do wid="$(xdotool search --onlyvisible --pid "${pid}" 2>/dev/null | tail -1)"; [[ -n "${wid}" ]] && break; sleep 0.5; done
    sleep 6
    if [[ -n "${wid}" ]]; then import -window "${wid}" "${OUT}/taskmanager-${TAG}-${mode}-page${page}.png" && echo "shot ${TAG} ${mode} ${page}"
    else import -window root "${OUT}/taskmanager-${TAG}-${mode}-page${page}.png"; echo "no window (root shot) ${TAG} ${mode} ${page}"; fi
    kill "${pid}" 2>/dev/null; wait "${pid}" 2>/dev/null; sleep 1
  done
done
EOS
chmod 755 /tmp/session.sh
mkdir -p /tmp/xdg && chown wafiq: /tmp/xdg && chmod 700 /tmp/xdg
run() { runuser -u wafiq -- env HOME=/home/wafiq DISPLAY=:99 XDG_RUNTIME_DIR=/tmp/xdg LANG=C.UTF-8 dbus-run-session bash /tmp/session.sh "${OUT}" "$1"; }
run after

# The same window with the UI module it was built with before (ui 9b94633).
git clone -q https://github.com/ChoutesOS/ui /tmp/oldui && git -C /tmp/oldui checkout -q 9b94633d17540a4cfe95fa2772d63f7398bc60c8
cmake -S /tmp/oldui -B /tmp/oldui-build -G Ninja -DCMAKE_BUILD_TYPE=None -DCMAKE_INSTALL_PREFIX=/usr \
  -DKDE_INSTALL_QMLDIR=lib/choutes-task-manager/qml -DBUILD_TESTING=OFF >/dev/null && cmake --build /tmp/oldui-build >/dev/null \
  && DESTDIR=/tmp/oldui-root cmake --install /tmp/oldui-build >/dev/null \
  && cp -a /tmp/oldui-root/usr/lib/choutes-task-manager/qml/. /usr/lib/choutes-task-manager/qml/ && run before || echo "note: no before shot"

grep -iE "warning|error|TypeError" "${OUT}/taskmanager.log" | sort | uniq -c | head -20 || true
ls -la "${OUT}"
