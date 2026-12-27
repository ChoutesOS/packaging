#!/usr/bin/env bash
# Runs inside the archlinux:base-devel container, started by scripts/server/publish-server.sh:
# adds the signed packages (each with its .sig beside it) to the database in /w/db, and writes the
# files that packages.choutes.com reads next to it (package index, file lists, release notes).
set -euo pipefail
(( $# > 0 )) || { echo "error: no package named" >&2; exit 1; }
pacman -Syu --noconfirm --needed python >/dev/null
repo-add /w/db/choutes.db.tar.zst "$@"
python3 -c 'import json, sys; json.load(open(sys.argv[1]))' /src/notes.json
cp /src/notes.json /w/db/choutes-notes.json
python3 /src/scripts/repo-index.py /w/db/choutes.files.tar.zst /w/db choutes
