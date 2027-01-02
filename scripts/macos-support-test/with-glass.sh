#!/usr/bin/env bash
# The rust-glass of ChoutesOS Dark waits for its merge on its own branch. Until then, the
# pictures of this test are taken with it: this puts that commit on the checkout.
# Usage: with-glass.sh PACKAGE
set -euo pipefail
commit=ecad34c
git config --global --add safe.directory "$PWD"
if grep -q '#cc000000' packages/choutes-system-settings/app/src/qml/ui/Theme.qml; then exit 0; fi
git fetch -q origin rust-glass-dark
git show --format= "${commit}" -- "packages/$1" | git apply -v
