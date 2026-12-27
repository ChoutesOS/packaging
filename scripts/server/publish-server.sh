#!/usr/bin/env bash
# Builds, signs and publishes ChoutesOS packages on the build server, from Forgejo Actions
# (.forgejo/workflows/publish-beta.yml and promote-stable.yml). No secret lives in this
# repository: the signing key is in the runner's own GnuPG home, the R2 access in its rclone config.
#
#   publish-server.sh beta [folder ...]   build package folders (none named: every folder whose
#                                         version the Beta database does not list yet), sign them
#                                         and add them to Beta
#   publish-server.sh stable name ...     move the versions that Beta lists to Stable, as they were
#                                         signed for Beta (nothing is rebuilt or signed again)
#
# DRY_RUN=1 (the default) does everything except the upload to R2.
#
# R2 bucket choutes-repo: x86_64/ holds every package file and the Stable database; beta/x86_64/
# holds only the Beta database (packages.choutes.com serves Beta's package files from x86_64/).
# The live database is read from R2 at the start and again just before the upload: if it changed
# in between, nothing is uploaded. Package files on R2 are never overwritten or deleted here.
set -euo pipefail

REPO_NAME="choutes"
BUCKET="${BUCKET:-r2:choutes-repo}"
POOL="x86_64"
declare -A DB_DIR=([stable]="x86_64" [beta]="beta/x86_64")
FPR="924C7A29377D20A2348C5AA82D165AAB276EB052"      # Choutes Project <admin@choutes.com>, since 2026-12-27
OLD_FPR="45EE66CD70D6F24F3188C04B9E96425D7F3A3F8A"  # the earlier key: older files and databases carry it
IMAGE="${IMAGE:-docker.io/archlinux/archlinux:base-devel}"
DRY_RUN="${DRY_RUN:-1}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
die() { echo "error: $*" >&2; exit 1; }
# refuse: stops a real publish; a dry run only warns, so the remaining steps are still checked.
refuse() { if [[ "${DRY_RUN}" != 0 ]]; then echo "warning (dry run): $*" >&2; else die "$*"; fi; }
stem() { local b="${1%.pkg.tar.zst}"; echo "${b%-*}"; }   # name-version-release of a package file

CHANNEL="${1:-}"
shift || true
[[ "${CHANNEL}" == beta || "${CHANNEL}" == stable ]] || die "usage: publish-server.sh beta|stable [names]"
[[ "${CHANNEL}" == beta || $# -gt 0 ]] || die "name the packages whose Beta version moves to Stable"
for n in "$@"; do [[ "${n}" =~ ^[a-z0-9][a-z0-9.+_-]*$ ]] || die "not a package name: ${n}"; done
for t in gpg rclone bsdtar podman flock sha256sum cmp; do
  command -v "${t}" >/dev/null || die "${t} is not installed on the server"
done

# One publish at a time on this server.
exec 9>"${HOME}/.choutes-publish.lock"
flock -n 9 || { echo "another publish is running: waiting for it"; flock 9; }

WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT
mkdir -p "${WORK}/out"

echo "==> Signing key"
gpg --batch --list-secret-keys "${FPR}" >/dev/null 2>&1 || die "the runner has no secret key ${FPR}"
sign() {
  gpg --batch --yes --pinentry-mode loopback --passphrase '' --detach-sign --no-armor \
    --local-user "${FPR}!" --output "$1.sig" "$1"
}
# Signatures are checked against both keys, so what was signed before the change of key still passes.
VHOME="${WORK}/verify"
mkdir -m 700 "${VHOME}"
gpg --batch --export "${FPR}" | gpg --homedir "${VHOME}" --batch --quiet --import
gpg --homedir "${VHOME}" --batch --quiet --import "${ROOT}/packages/choutes-keyring/choutes.gpg"
gpg --homedir "${VHOME}" --batch --list-keys "${OLD_FPR}" >/dev/null 2>&1 \
  || echo "warning: the earlier key ${OLD_FPR} is not in choutes-keyring; files signed with it will be refused"
verify() { gpg --homedir "${VHOME}" --batch --verify "$1.sig" "$1" >/dev/null 2>&1; }
echo ok >"${WORK}/probe"
sign "${WORK}/probe" && verify "${WORK}/probe" || die "signing with ${FPR} does not work (does the key have a passphrase?)"
echo "signing with ${FPR}"

# fetch_db CHANNEL DIR: the live signed databases of a channel, checked.
fetch_db() {
  local kind f
  mkdir -p "$2"
  rclone copy "${BUCKET}/${DB_DIR[$1]}/" "$2" --max-depth 1 \
    --include "${REPO_NAME}.db.tar.zst" --include "${REPO_NAME}.db.tar.zst.sig" \
    --include "${REPO_NAME}.files.tar.zst" --include "${REPO_NAME}.files.tar.zst.sig"
  for kind in db files; do
    f="$2/${REPO_NAME}.${kind}.tar.zst"
    if [[ ! -f "${f}" ]]; then
      [[ "${kind}" == files ]] && continue
      die "no database in ${DB_DIR[$1]}"
    fi
    verify "${f}" || die "the ${kind} database in ${DB_DIR[$1]} is not signed by a Choutes Project key; nothing was published"
  done
}
# file_of DB NAME: the package file that a database lists for NAME.
file_of() {
  { bsdtar -xOf "$1" --include "$2-*/desc" 2>/dev/null || true; } \
    | awk -v want="$2" '/^%FILENAME%/{getline; file=$0} /^%NAME%/{getline; if ($0==want && !done) {print file; done=1}}' || true
}

# seed_files DIR: when a channel has no files database yet, build one from the package files that
# its database lists (kept in ~/.cache/choutes-pool between runs, so they download once).
seed_files() {
  local db="$1/${REPO_NAME}.db.tar.zst" seed pool="${HOME}/.cache/choutes-pool" f
  local -a files
  [[ -f "$1/${REPO_NAME}.files.tar.zst" ]] && return 0
  echo "no files database in $1: building it from the listed packages"
  mapfile -t files < <(bsdtar -xOf "${db}" --include '*/desc' | awk '/^%FILENAME%/{getline; print}' | sort -u)
  (( ${#files[@]} > 0 )) || die "the database in $1 lists no package"
  mkdir -p "${pool}"
  printf '%s\n' "${files[@]}" >"${WORK}/seed.list"
  rclone copy --files-from "${WORK}/seed.list" "${BUCKET}/${POOL}" "${pool}"
  # Each package's signature comes from the database itself (%PGPSIG%), so no .sig file is needed on R2.
  bsdtar -xOf "${db}" --include '*/desc' | awk -v dir="${pool}" '
    /^%FILENAME%/ {getline; file=$0}
    /^%PGPSIG%/   {getline; print dir "/" file ".sig\t" $0}' \
    | while IFS=$'\t' read -r out sig; do base64 -d <<<"${sig}" >"${out}"; done
  for f in "${files[@]}"; do
    [[ -f "${pool}/${f}" ]] || die "${f} is listed in $1 but missing on R2"
    verify "${pool}/${f}" || die "${f} on R2 is not signed by a Choutes Project key"
  done
  seed="$(mktemp -d -p "${WORK}")"
  podman run --rm -v "${pool}:/pool:ro" -v "${seed}:/seed" "${IMAGE}" \
    bash -c 'cd /pool && repo-add -q /seed/choutes.db.tar.zst "$@"' _ "${files[@]}"
  cp "${seed}/${REPO_NAME}.files.tar.zst" "$1/"
}

echo "==> Live databases"
fetch_db stable "${WORK}/stable"
fetch_db beta "${WORK}/beta"
seed_files "${WORK}/stable"
seed_files "${WORK}/beta"
built=(); names=()
if [[ "${CHANNEL}" == beta ]]; then
  BASE="${WORK}/beta"

  folders=("$@")
  if (( ${#folders[@]} == 0 )); then
    entries="$(bsdtar -tf "${BASE}/${REPO_NAME}.db.tar.zst")"
    for pb in "${ROOT}"/packages/*/PKGBUILD; do
      d="$(dirname "${pb}")"
      while read -r s; do
        grep -qxF "${s}/" <<<"${entries}" || { folders+=("$(basename "${d}")"); break; }
      done < <(cd "${d}" && bash -c 'source PKGBUILD; v="${pkgver}-${pkgrel}"; [[ -z "${epoch:-}" ]] || v="${epoch}:${v}"
                                    for n in "${pkgname[@]}"; do echo "${n}-${v}"; done')
    done
    (( ${#folders[@]} > 0 )) || { echo "Beta already has the version of every package folder: nothing to do"; exit 0; }
  fi
  for n in "${folders[@]}"; do [[ -f "${ROOT}/packages/${n}/PKGBUILD" ]] || die "no package folder ${n}"; done

  echo "==> Building ${folders[*]}"
  podman run --rm --pull=newer \
    -v "${ROOT}:/src:ro" -v "${WORK}/out:/out" \
    -v "${WORK}/stable:/db/stable:ro" -v "${BASE}:/db/beta:ro" \
    "${IMAGE}" bash /src/scripts/server/build-in-container.sh "${folders[@]}"

  echo "==> Checking the packages"
  shopt -s nullglob
  for p in "${WORK}/out/"*.pkg.tar.zst; do
    f="$(basename "${p}")"
    [[ "${f}" =~ ^[a-z0-9][a-z0-9.+_-]*-(x86_64|any)\.pkg\.tar\.zst$ ]] || die "unexpected file name: ${f}"
    info="$(bsdtar -xOf "${p}" .PKGINFO)"
    n="$(awk -F' = ' '$1=="pkgname"{print $2}' <<<"${info}")"
    v="$(awk -F' = ' '$1=="pkgver"{print $2}' <<<"${info}")"
    a="$(awk -F' = ' '$1=="arch"{print $2}' <<<"${info}")"
    [[ "${f}" == "${n}-${v}-${a}.pkg.tar.zst" ]] || die "${f} does not match its own package details"
    if bsdtar -xOf "${p}" 2>/dev/null | grep -a -- '-----BEGIN [A-Z ]*PRIVATE KEY-----' >/dev/null; then
      die "${f} holds a private key; nothing was published"
    fi
    [[ -z "$(rclone lsf "${BUCKET}/${POOL}/${f}")" ]] || refuse "${f} is already on R2; a published file is never replaced"
    built+=("${p}"); names+=("${n}")
    echo "ok    ${f}"
  done
  (( ${#built[@]} > 0 )) || die "nothing was built"
  for p in "${built[@]}"; do sign "${p}"; done
else
  BASE="${WORK}/stable"
  for n in "$@"; do
    f="$(file_of "${WORK}/beta/${REPO_NAME}.db.tar.zst" "${n}")"
    [[ -n "${f}" ]] || die "${n} is not in the Beta database"
    rclone copyto "${BUCKET}/${POOL}/${f}" "${WORK}/out/${f}"
    # The signature that Beta lists for this file, so Stable carries exactly what Beta users tested.
    bsdtar -xOf "${WORK}/beta/${REPO_NAME}.db.tar.zst" --include "${n}-*/desc" \
      | awk -v want="${f}" '/^%FILENAME%/{getline; hit=($0==want)} /^%PGPSIG%/{getline; if (hit) print}' \
      | base64 -d >"${WORK}/out/${f}.sig"
    verify "${WORK}/out/${f}" || die "${f} is not signed by a Choutes Project key"
    built+=("${WORK}/out/${f}"); names+=("${n}")
    echo "promote ${f}"
  done
fi

entries="$(bsdtar -tf "${BASE}/${REPO_NAME}.db.tar.zst")"
for p in "${built[@]}"; do
  ! grep -qxF "$(stem "$(basename "${p}")")/" <<<"${entries}" \
    || refuse "$(basename "${p}") is already in the ${CHANNEL} database; a published file is never replaced"
done

echo "==> Adding to the ${CHANNEL} database"
cp -a "${BASE}" "${WORK}/new"     # BASE stays as it was read, for the check before the upload
podman run --rm \
  -v "${ROOT}:/src:ro" -v "${WORK}/new:/w/db" -v "${WORK}/out:/w/out:ro" \
  "${IMAGE}" bash /src/scripts/server/repo-in-container.sh "${built[@]/#"${WORK}/out"//w/out}"
NEW="${WORK}/new/${REPO_NAME}.db.tar.zst"
entries="$(bsdtar -tf "${NEW}")"
for p in "${built[@]}"; do
  grep -qxF "$(stem "$(basename "${p}")")/" <<<"${entries}" || die "$(basename "${p}") is not in the new database"
done
# Every dependency of the new packages that names an exact version must be met by the repository.
ddir="${WORK}/db"
mkdir -p "${ddir}"
bsdtar -xf "${NEW}" -C "${ddir}"
for p in "${built[@]}"; do
  while read -r dep; do
    [[ -n "${dep}" ]] || continue
    dn="${dep%%=*}"; dv="${dep#*=}"
    have="$(awk -v want="${dn}" 'FNR==1{sec=""} /^%[A-Z0-9]+%$/{sec=$0; next} sec=="%NAME%" && $0==want {print FILENAME}' "${ddir}"/*/desc | head -1)"
    if [[ -z "${have}" ]]; then
      prov="$(awk -v want="${dep}" 'FNR==1{sec=""} /^%[A-Z0-9]+%$/{sec=$0; next} sec=="%NAME%" && $0!="" {name=$0} sec=="%PROVIDES%" && $0==want {print name}' "${ddir}"/*/desc | head -1)"
      [[ -n "${prov}" ]] || die "$(basename "${p}") needs ${dep}, which no package of the repository has or provides"
      continue
    fi
    hv="$(awk '/^%VERSION%/{getline; print; exit}' "${have}")"
    [[ "${hv%-*}" == "${dv}" || "${hv}" == "${dv}" ]] || die "$(basename "${p}") needs ${dep}, the repository has ${dn} ${hv}"
  done < <(bsdtar -xOf "${p}" .PKGINFO | awk -F' = ' '$1=="depend" && $2 ~ /=/ && $2 !~ /[<>]/ {print $2}')
done

echo "==> Signing the database"
for kind in db files; do
  sign "${WORK}/new/${REPO_NAME}.${kind}.tar.zst"
  # repo-add leaves links; real copies go up, so every name serves the same signed bytes.
  cp --remove-destination "${WORK}/new/${REPO_NAME}.${kind}.tar.zst" "${WORK}/new/${REPO_NAME}.${kind}"
  cp --remove-destination "${WORK}/new/${REPO_NAME}.${kind}.tar.zst.sig" "${WORK}/new/${REPO_NAME}.${kind}.sig"
done

echo "==> Checking that the live ${CHANNEL} database did not change meanwhile"
rclone copyto "${BUCKET}/${DB_DIR[$CHANNEL]}/${REPO_NAME}.db.tar.zst" "${WORK}/live.db.tar.zst"
cmp -s "${WORK}/live.db.tar.zst" "${BASE}/${REPO_NAME}.db.tar.zst" \
  || die "the ${CHANNEL} database on R2 changed during this run; nothing was uploaded, run it again"

(cd "${WORK}/out" && sha256sum -- *.pkg.tar.zst)
(cd "${WORK}/new" && sha256sum "${REPO_NAME}.db.tar.zst" "${REPO_NAME}.files.tar.zst")
if [[ "${DRY_RUN}" != 0 ]]; then
  echo "DRY RUN OK (${CHANNEL}): nothing was uploaded"
  exit 0
fi

DEST="${BUCKET}/${DB_DIR[$CHANNEL]}"
echo "==> Uploading to ${DEST}"
# Packages first, then the database, its signatures last, so the database never lists a missing file.
if [[ "${CHANNEL}" == beta ]]; then
  for p in "${built[@]}"; do
    rclone copyto --immutable "${p}" "${BUCKET}/${POOL}/$(basename "${p}")"
    rclone copyto --immutable "${p}.sig" "${BUCKET}/${POOL}/$(basename "${p}").sig"
    echo "uploaded $(basename "${p}")"
  done
fi
for f in db db.tar.zst files files.tar.zst db.sig db.tar.zst.sig files.sig files.tar.zst.sig; do
  rclone copyto "${WORK}/new/${REPO_NAME}.${f}" "${DEST}/${REPO_NAME}.${f}"
done
for f in notes index files; do
  rclone copyto "${WORK}/new/${REPO_NAME}-${f}.json" "${DEST}/${REPO_NAME}-${f}.json"
done

echo "==> Checking what is on R2"
check="${WORK}/check"
mkdir -p "${check}"
rclone copyto "${DEST}/${REPO_NAME}.db" "${check}/${REPO_NAME}.db"
rclone copyto "${DEST}/${REPO_NAME}.db.sig" "${check}/${REPO_NAME}.db.sig"
verify "${check}/${REPO_NAME}.db" || die "the database on R2 is not signed correctly"
entries="$(bsdtar -tf "${check}/${REPO_NAME}.db")"
: >"${check}/list"
for p in "${built[@]}"; do
  b="$(basename "${p}")"
  grep -qxF "$(stem "${b}")/" <<<"${entries}" || die "the database on R2 has no ${b}"
  printf '%s\n' "${b}" >>"${check}/list"
  [[ "${CHANNEL}" != beta ]] || printf '%s.sig\n' "${b}" >>"${check}/list"
done
rclone check --one-way --files-from "${check}/list" "${WORK}/out" "${BUCKET}/${POOL}" \
  || die "package files on R2 differ from the ones built here"
echo "PUBLISHED OK (${CHANNEL}): ${names[*]}"
