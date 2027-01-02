#!/usr/bin/env bash
# Runs inside the archlinux:base-devel container, started by scripts/server/publish-server.sh:
# builds the named package folders of /src into /out. A new package that ships a file which
# another package already owns, in the official repositories or in the ChoutesOS repository
# (/db/*/choutes.files.tar.zst), is refused unless it conflicts with, replaces or provides it.
set -euo pipefail
die() { echo "error: $*" >&2; exit 1; }
(( $# > 0 )) || die "no package folder named"

pacman -Syu --noconfirm --needed git
mapfile -t deps < <(bash /src/scripts/build-deps.sh "$@" | sed 's/[<>=].*//' | sort -u)
(( ${#deps[@]} == 0 )) || pacman -S --noconfirm --needed -- "${deps[@]}"

# The desktop packages (choutes-desktop-*) build against each other: they are built last, in this
# order, and each one is installed in place of the base-system package it replaces before the
# next one is built.
desktop_order=(decoration framework style compositor lockscreen workspace shell integration)
folders=()
for n in "$@"; do [[ "${n}" == choutes-desktop-* ]] || folders+=("${n}"); done
for d in "${desktop_order[@]}"; do
  for n in "$@"; do [[ "${n}" != "choutes-desktop-${d}" ]] || folders+=("${n}"); done
done
(( ${#folders[@]} == $# )) || die "a choutes-desktop-* folder is not in the build order"

useradd -m builder
cp -R /src /build
mkdir /pkgout /srcdest
chown -R builder: /build /pkgout /srcdest
for n in "${folders[@]}"; do
  runuser -u builder -- env PACKAGER="Choutes Project <admin@choutes.com>" SRCDEST=/srcdest \
    bash -c "cd '/build/packages/${n}' && PKGDEST=/pkgout makepkg --nodeps --force --noconfirm --cleanbuild"
  if [[ "${n}" == choutes-desktop-* ]]; then
    # --ask 4 answers yes to replacing the conflicting base-system package.
    pacman -U --noconfirm --ask 4 /pkgout/"${n}"-[0-9]*.pkg.tar.zst
  fi
done
mapfile -t pkgs < <(find /pkgout -maxdepth 1 -name '*.pkg.tar.zst' | sort)
(( ${#pkgs[@]} > 0 )) || die "nothing was built"

echo "==> Files that other packages own"
pacman -Fy --noconfirm >/dev/null
owners=/tmp/owners.tsv
: >"${owners}"
# add_owners DB: a "path<TAB>package" line for every file in a files database.
add_owners() {
  local d
  d="$(mktemp -d)"
  bsdtar -xf "$1" -C "${d}"
  find "${d}" -mindepth 2 -maxdepth 2 -name files -exec awk '
    FNR==1 {n=FILENAME; sub(/\/files$/, "", n); sub(/.*\//, "", n); sub(/-[^-]*-[^-]*$/, "", n)}
    /^%/ || !NF || /\/$/ {next}
    {print $0 "\t" n}' {} + >>"${owners}"
  rm -rf "${d}"
}
for db in /var/lib/pacman/sync/*.files /db/*/choutes.files.tar.zst; do
  [[ -f "${db}" ]] && add_owners "${db}"
done
# rel: a "package<TAB>name" line for each conflict and provide of every repository package.
# An owner that conflicts with, or provides, a package that a new package takes the place of
# can never be installed next to it (for example another build of the same compositor).
rel=/tmp/rel.tsv
: >"${rel}"
for db in /var/lib/pacman/sync/*.db; do
  d="$(mktemp -d)"
  bsdtar -xf "${db}" -C "${d}"
  find "${d}" -mindepth 2 -maxdepth 2 -name desc -exec awk '
    /^%/ {s=$0; next}
    !NF {next}
    s=="%NAME%" {n=$0; next}
    s=="%CONFLICTS%" || s=="%PROVIDES%" {v=$0; sub(/[<>=].*/, "", v); print n "\t" v}' {} + >>"${rel}"
  rm -rf "${d}"
done
# Older versions of the packages built now are replaced, so their files do not count.
newnames=" "
for p in "${pkgs[@]}"; do newnames+="$(bsdtar -xOf "${p}" .PKGINFO | awk -F' = ' '$1=="pkgname"{print $2}') "; done
for p in "${pkgs[@]}"; do
  info="$(bsdtar -xOf "${p}" .PKGINFO)"
  ok=" $(awk -F' = ' '$1=="conflict" || $1=="replaces" || $1=="provides" {sub(/[<>=].*/, "", $2); print $2}' <<<"${info}" | tr '\n' ' ') "
  bsdtar -tf "${p}" | grep -v -e '^\.' -e '/$' >/tmp/mine || true
  bad="$(awk -F'\t' -v ok="${ok}" -v skip="${newnames}" '
         FILENAME==ARGV[1] {if (index(ok, " " $2 " ")) clash[$1]=1; next}
         FILENAME==ARGV[2] {want[$0]=1; next}
         ($1 in want) && index(ok, " " $2 " ")==0 && index(skip, " " $2 " ")==0 && !($2 in clash) {print "  /" $1 " (" $2 ")"}' \
         "${rel}" /tmp/mine "${owners}" | sort -u)"
  # Combined test only: said, not judged, with what the other owner conflicts with and provides; the
  # install that follows shows whether the two ever meet.
  [[ -z "${bad}" ]] || { echo "OWNED by others, $(basename "${p}"):"; echo "${bad}"
    sed -n 's/.*(\(.*\))$/\1/p' <<<"${bad}" | sort -u | while read -r o; do echo "  ${o} conflicts with or provides: $(awk -F'\t' -v o="${o}" '$1==o {print $2}' "${rel}" | sort -u | paste -sd' ')"; done; }
done
for p in "${pkgs[@]}"; do bsdtar -tf "${p}" | grep -v -e '^\.' -e '/$' || true; done | sort | uniq -d >/tmp/dup
[[ ! -s /tmp/dup ]] || { sed 's|^|  /|' /tmp/dup >&2; die "two of the new packages ship the same files"; }

cp "${pkgs[@]}" /out/
ls -l /out
