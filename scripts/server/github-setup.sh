#!/usr/bin/env bash
# Prepares a GitHub-hosted runner for publish-server.sh: the tools it needs and the signing key.
# The key comes from the repository secret CHOUTES_SIGNING_KEY (armored, no passphrase);
# R2 access comes from the R2_* secrets, which the workflow hands to rclone as RCLONE_CONFIG_R2_*.
set -euo pipefail

[[ -n "${CHOUTES_SIGNING_KEY:-}" ]] || { echo "error: the secret CHOUTES_SIGNING_KEY is not set" >&2; exit 1; }

sudo apt-get update -qq
sudo apt-get install -y -qq rclone libarchive-tools podman gnupg util-linux diffutils >/dev/null
# Ubuntu stops unprivileged user namespaces by default; rootless podman needs them.
sudo sysctl -q -w kernel.apparmor_restrict_unprivileged_userns=0 || true

printf '%s\n' "${CHOUTES_SIGNING_KEY}" | gpg --batch --quiet --import
gpg --batch --list-secret-keys 924C7A29377D20A2348C5AA82D165AAB276EB052 >/dev/null
echo "signing key imported"
