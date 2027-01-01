#!/usr/bin/env bash
# Downloads the newest build of Darling (both archives, checksums checked) into OUT_DIR.
# Usage: fetch.sh OUT_DIR [YYYYMMDD]
set -euo pipefail
OUT="$1"; DAY="${2:-}"
BUCKET=https://objectstorage.eu-frankfurt-1.oraclecloud.com/n/frkl6trjljgg/b/darlinghq/o
mkdir -p "${OUT}"
[[ -n "${DAY}" ]] || DAY=$(curl -fsSL "${BUCKET}?fields=name&delimiter=/&prefix=nightly/" | jq -r '.prefixes[]' | cut -d/ -f2 | sort | tail -1)
list=$(curl -fsSL "${BUCKET}?fields=name,size&prefix=nightly/${DAY}/")
jq -r '.objects[] | "\(.size) \(.name)"' <<<"${list}"
cd "${OUT}"
for name in $(jq -r '.objects[].name | select(test("macho|host-x86_64|SHA256SUMS"))' <<<"${list}"); do
  curl -fsSL --retry 3 -o "${name##*/}" "${BUCKET}/${name//\//%2F}"
done
sha256sum -c --ignore-missing ./*SHA256SUMS
