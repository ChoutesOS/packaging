#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# data/libexec/update check-now never leaves "checking" in the state file: a check that
# fails, runs too long or is stopped ends as an error that Settings shows with Try again.
# choutes-apps is a fake here whose check the test picks.
set -u
SOURCE_DIR=${SOURCE_DIR:-$(cd "$(dirname "$0")/.." && pwd)}
helper=$SOURCE_DIR/data/libexec/update
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
failures=0
check() { if eval "$1"; then :; else failures=$((failures + 1)); echo "FAIL: $2"; fi; }
state=$tmp/state/choutes/settings-update.json
phase() { python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d["phase"], (d.get("error") or {}).get("code",""))' "$state"; }

fake() {   # $1: what check_updates does
	cat > "$tmp/apps" <<PY
import time
SYSTEM_REPOS = ("choutes", "arch")
APP_ONLY_PACKAGES = ()
KERNEL_PACKAGE = __import__("re").compile("^linux")
def check_updates(full):
    $1
def read_state(): return {}
def write_state(s): pass
def update_waiting(): return False
PY
}
run() { env XDG_STATE_HOME="$tmp/state" CHOUTES_APPS_PROGRAM="$tmp/apps" "$@" python3 "$helper" check-now; }

fake 'return [], ""'
run; check '[ $? -eq 0 ]' "a good check failed"
check '[ "$(phase)" = "idle " ]' "a good check did not end idle: $(phase)"

fake 'raise RuntimeError("broken")'
run 2>/dev/null; check '[ $? -eq 1 ]' "a crash was not a failure"
check '[ "$(phase)" = "error check" ]' "a crash left: $(phase)"

fake 'time.sleep(30)'
run CHOUTES_CHECK_LIMIT=1; check '[ $? -eq 1 ]' "a hung check was not stopped"
check '[ "$(phase)" = "error check-stopped" ]' "a hung check left: $(phase)"

fake 'time.sleep(30)'
env XDG_STATE_HOME="$tmp/state" CHOUTES_APPS_PROGRAM="$tmp/apps" python3 "$helper" check-now &
pid=$!
sleep 1
check '[ "$(phase)" = "checking " ]' "a running check did not say checking: $(phase)"
check 'grep -q "\"checkPid\": $pid" "$state"' "the check did not write its pid"
kill -TERM $pid; wait $pid
check '[ "$(phase)" = "error check-stopped" ]' "a stopped check left: $(phase)"

[ $failures -eq 0 ] && echo "update check: all passed"
exit $failures
