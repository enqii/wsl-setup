#!/usr/bin/env bash
# shellcheck disable=SC2016  # stub/module code is evaluated later on purpose
# Tests for setup.sh (module dispatcher) using dummy modules.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FAILURES=0
fail() { echo "FAIL: $1 – $2" >&2; FAILURES=$((FAILURES + 1)); }

# Creates a modules dir; modules write their name to $LOG.
make_modules() {
  local dir
  dir="$(mktemp -d)"
  LOG="$dir/log"; export LOG
  # shellcheck disable=SC2016
  printf 'echo a >> "$LOG"\n' > "$dir/10-a.sh"
  # shellcheck disable=SC2016
  printf 'echo b >> "$LOG"\n' > "$dir/20-b.sh"
  if [[ ${1:-} == with-fail ]]; then
    printf 'false\n' > "$dir/15-fail.sh"
  fi
  export WSL_SETUP_MODULES_DIR="$dir"
}

test_runs_all_in_order() {
  make_modules
  "$ROOT/setup.sh" >/dev/null 2>&1 || { fail "${FUNCNAME[0]}" "exit ≠ 0"; return; }
  [[ "$(cat "$LOG")" == $'a\nb' ]] || fail "${FUNCNAME[0]}" "log: $(cat "$LOG")"
}

test_runs_selected() {
  make_modules
  "$ROOT/setup.sh" b >/dev/null 2>&1 || { fail "${FUNCNAME[0]}" "exit ≠ 0"; return; }
  [[ "$(cat "$LOG")" == "b" ]] || fail "${FUNCNAME[0]}" "log: $(cat "$LOG")"
}

test_unknown_module() {
  make_modules
  local err
  if err="$("$ROOT/setup.sh" xyz 2>&1)"; then fail "${FUNCNAME[0]}" "exit 0"; return; fi
  [[ $err == *xyz* && $err == *a* && $err == *b* ]] || fail "${FUNCNAME[0]}" "message: $err"
  [[ ! -f $LOG ]] || fail "${FUNCNAME[0]}" "modules ran anyway"
}

test_failing_module_reported() {
  make_modules with-fail
  local err
  if err="$("$ROOT/setup.sh" 2>&1)"; then fail "${FUNCNAME[0]}" "exit 0"; return; fi
  [[ $err == *fail* ]] || fail "${FUNCNAME[0]}" "module name missing in: $err"
  [[ "$(cat "$LOG")" == "a" ]] || fail "${FUNCNAME[0]}" "later modules ran: $(cat "$LOG")"
}

test_works_from_other_cwd() {
  make_modules
  (cd /tmp && "$ROOT/setup.sh" a >/dev/null 2>&1) || { fail "${FUNCNAME[0]}" "exit ≠ 0"; return; }
  [[ "$(cat "$LOG")" == "a" ]] || fail "${FUNCNAME[0]}" "log: $(cat "$LOG")"
}

test_module_sees_helpers() {
  make_modules
  printf 'have bash && echo helper >> "$LOG"\n' > "$WSL_SETUP_MODULES_DIR/30-h.sh"
  "$ROOT/setup.sh" h >/dev/null 2>&1 || { fail "${FUNCNAME[0]}" "exit ≠ 0"; return; }
  [[ "$(cat "$LOG")" == "helper" ]] || fail "${FUNCNAME[0]}" "helpers not available"
}

for t in $(declare -F | awk '{print $3}' | grep '^test_'); do "$t"; done
if [[ $FAILURES -gt 0 ]]; then echo "test_setup: $FAILURES failure(s)" >&2; exit 1; fi
echo "test_setup: OK"
