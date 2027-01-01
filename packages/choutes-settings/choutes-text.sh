# SPDX-License-Identifier: GPL-3.0-or-later
# ChoutesOS: the text of choutes, choutes-update, system-update, and the guards in the language of
# the system (the translations are in po/, installed as choutes.mo). Sourced, never run.
export TEXTDOMAIN=choutes TEXTDOMAINDIR=/usr/share/locale
# No language in the environment (root tasks, hooks): the language of the system.
if [[ -z "${LC_ALL:-}${LC_MESSAGES:-}${LANG:-}" ]]; then
  LANG="$(sed -n 's/^LANG=//p' /etc/locale.conf 2>/dev/null | tr -d \")"
  export LANG="${LANG:-C.UTF-8}"
fi

t() {   # t FORMAT [VALUE...]: one line of text, translated
  # shellcheck disable=SC2059
  printf "$(gettext -- "$1")\n" "${@:2}"
}

# Lines of the root helper that a person sees in a terminal. The helper itself writes them in
# English, because Software reads them; its terminal output goes through system_text.
SYSTEM_TEXT=(
  'Installing %s…'
  'Updating the system together with %s…'
  '%s could not be installed. Send a screenshot on the ChoutesOS Discord server to get help.'
  '%s needs newer system packages. Try again after the next system update.'
  'Done. %s is installed.'
  '%s is not installed.'
  '%s is a part of ChoutesOS and cannot be removed here.'
  '%s is the kernel that runs now. Start another kernel first (boot menu), then remove it.'
  'Removing %s…'
  '%s could not be removed: other installed software needs it.'
  'These could not be removed together: other installed software needs one of them. Remove them one by one to see which.'
  'Done. %s is removed.'
  'Done. %s applications are removed.'
  'Connecting to the package repositories…'
  'Could not reach the package repositories. Connect to the internet and try again.'
  'Another installation is running; waiting until it ends…'
  'Another installation is running. Wait until it ends, then try again.'
  'Another installation has run for more than 5 minutes. Restart the computer, then try again.'
  'Removing a lock left by an installation that was stopped.'
  'ChoutesOS is up to date.'
  'Downloading the ChoutesOS system update…'
  'Downloading the ChoutesOS updates…'
  'The update could not be downloaded. Check the internet connection and try again.'
  'Done. Downloaded; it is installed at the restart.'
  'Done. The update is ready. It is installed when the computer restarts.'
  'Done. The computer restarts now to install the update.'
  'Checking the signing keys…'
  'The signing keys could not be repaired.'
  'The signing keys cannot be read before login, so the update cannot be installed at a restart. Run choutes repair, then try again.'
  'Checking the files of every installed package…'
  'Installing again: %s'
  'Files of %s are missing; the next update brings them back.'
  'Checking the Flatpak apps…'
  'Done. ChoutesOS is repaired.'
  'Not everything could be repaired. Send the lines above on the ChoutesOS Discord server.'
)

system_text() {   # system_text LINE: the line in the language of the system, or as it is
  local f re
  for f in "${SYSTEM_TEXT[@]}"; do
    re="$(sed 's/[][\.*^$+?(){}|]/\\&/g; s/%s/(.+)/g' <<<"${f}")"
    if [[ "$1" =~ ^${re}$ ]]; then
      t "${f}" "${BASH_REMATCH[@]:1}"
      return
    fi
  done
  printf '%s\n' "$1"
}
