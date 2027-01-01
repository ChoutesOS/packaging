#!/usr/bin/env bash
# Prepares a GitHub-hosted runner for publish-server.sh: the tools it needs and the signing key.
# The key comes from the repository secret CHOUTES_SIGNING_KEY (armored). If the key has a
# passphrase, CHOUTES_SIGNING_PASSPHRASE holds it and is given to gpg-agent for this run only.
# R2 access comes from the R2_* secrets, which the workflow hands to rclone as RCLONE_CONFIG_R2_*.
set -euo pipefail
FPR="924C7A29377D20A2348C5AA82D165AAB276EB052"

[[ -n "${CHOUTES_SIGNING_KEY:-}" ]] || { echo "error: the secret CHOUTES_SIGNING_KEY is not set" >&2; exit 1; }

sudo apt-get update -qq
sudo apt-get install -y -qq rclone libarchive-tools podman gnupg util-linux diffutils >/dev/null
# Ubuntu stops unprivileged user namespaces by default; rootless podman needs them.
sudo sysctl -q -w kernel.apparmor_restrict_unprivileged_userns=0 || true

mkdir -m 700 -p ~/.gnupg
printf 'allow-preset-passphrase\nallow-loopback-pinentry\n' >~/.gnupg/gpg-agent.conf
gpgconf --kill gpg-agent || true
printf '%s\n' "${CHOUTES_SIGNING_KEY}" | gpg --batch --quiet --import
gpg --batch --list-secret-keys "${FPR}" >/dev/null || { echo "error: CHOUTES_SIGNING_KEY does not hold the secret key ${FPR}" >&2; exit 1; }

mapfile -t grips < <(gpg --batch --with-colons --with-keygrip --list-secret-keys "${FPR}" | awk -F: '$1=="grp"{print $10}')
if [[ -n "${CHOUTES_SIGNING_PASSPHRASE:-}" ]]; then
  for g in "${grips[@]}"; do
    /usr/lib/gnupg/gpg-preset-passphrase --preset -P "${CHOUTES_SIGNING_PASSPHRASE}" "${g}"
  done
fi
echo ok >"${RUNNER_TEMP:-/tmp}/probe"
if ! gpg --batch --yes --pinentry-mode loopback --passphrase '' --detach-sign --local-user "${FPR}!" \
     --output "${RUNNER_TEMP:-/tmp}/probe.sig" "${RUNNER_TEMP:-/tmp}/probe" 2>/dev/null; then
  echo "error: the key in CHOUTES_SIGNING_KEY has a passphrase. Add it as the secret CHOUTES_SIGNING_PASSPHRASE," >&2
  echo "       or export the key again from a keyring where it has none." >&2
  exit 1
fi
echo "signing key imported"
