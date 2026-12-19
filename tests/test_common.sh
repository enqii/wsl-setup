#!/usr/bin/env bash
# Tests für lib/common.sh
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/common.sh
source "$ROOT/lib/common.sh"

FAILURES=0
fail() { echo "FAIL: $1 – $2" >&2; FAILURES=$((FAILURES + 1)); }
new_bashrc() { BASHRC="$(mktemp -d)/bashrc"; export BASHRC; }

test_block_created_when_file_missing() {
  new_bashrc
  bashrc_block demo "echo hi"
  [[ -f $BASHRC ]] || { fail "${FUNCNAME[0]}" "Datei fehlt"; return; }
  local expected
  expected=$'# >>> wsl-setup:demo >>>\necho hi\n# <<< wsl-setup:demo <<<'
  [[ "$(cat "$BASHRC")" == *"$expected"* ]] || fail "${FUNCNAME[0]}" "Block falsch: $(cat "$BASHRC")"
}

test_block_replaced_not_duplicated() {
  new_bashrc
  bashrc_block x "a"
  bashrc_block x "a"
  bashrc_block x "b"
  local n
  n=$(grep -cF '# >>> wsl-setup:x >>>' "$BASHRC")
  [[ $n -eq 1 ]] || fail "${FUNCNAME[0]}" "$n Start-Marker"
  grep -qx 'b' "$BASHRC" || fail "${FUNCNAME[0]}" "neuer Inhalt fehlt"
  if grep -qx 'a' "$BASHRC"; then fail "${FUNCNAME[0]}" "alter Inhalt noch da"; fi
}

test_idempotent() {
  new_bashrc
  bashrc_block x "line"
  local h1 h2
  h1=$(sha256sum < "$BASHRC")
  bashrc_block x "line"
  h2=$(sha256sum < "$BASHRC")
  [[ $h1 == "$h2" ]] || fail "${FUNCNAME[0]}" "Datei verändert"
}

test_other_content_preserved() {
  new_bashrc
  printf 'line1\nline2\n' > "$BASHRC"
  bashrc_block x "v1"
  bashrc_block x "v2"
  [[ "$(head -2 "$BASHRC")" == $'line1\nline2' ]] || fail "${FUNCNAME[0]}" "Vorspann verändert: $(cat "$BASHRC")"
}

test_special_chars_literal() {
  new_bashrc
  # shellcheck disable=SC2016
  local content='eval "$(fnm env)" a/b & c\d'
  bashrc_block x "$content"
  grep -qxF "$content" "$BASHRC" || fail "${FUNCNAME[0]}" "Inhalt nicht wörtlich: $(cat "$BASHRC")"
}

test_two_blocks_independent() {
  new_bashrc
  bashrc_block a "A1"
  bashrc_block b "B1"
  bashrc_block a "A2"
  grep -qx 'B1' "$BASHRC" || fail "${FUNCNAME[0]}" "Block b verloren"
  grep -qx 'A2' "$BASHRC" || fail "${FUNCNAME[0]}" "Block a nicht ersetzt"
}

test_has_block() {
  new_bashrc
  if bashrc_has_block x; then fail "${FUNCNAME[0]}" "meldet Block in fehlender Datei"; fi
  bashrc_block x "v"
  bashrc_has_block x || fail "${FUNCNAME[0]}" "Block nicht erkannt"
}

test_have() {
  have bash || fail "${FUNCNAME[0]}" "bash nicht gefunden"
  if have definitely-not-a-command-xyz; then fail "${FUNCNAME[0]}" "falscher Treffer"; fi
}

test_local_bin_in_path() {
  [[ ":$PATH:" == *":$HOME/.local/bin:"* ]] || fail "${FUNCNAME[0]}" "\$HOME/.local/bin fehlt im PATH"
}

test_missing_end_marker_dies() {
  new_bashrc
  printf 'a\n# >>> wsl-setup:x >>>\nold\nimportant user line\nalias ll=ls\n' > "$BASHRC"
  local before; before=$(sha256sum < "$BASHRC")
  if (bashrc_block x "new") 2>/dev/null; then fail "${FUNCNAME[0]}" "kein Fehler bei fehlender End-Markierung"; fi
  [[ $(sha256sum < "$BASHRC") == "$before" ]] || fail "${FUNCNAME[0]}" "Datei verändert: $(cat "$BASHRC")"
}

test_have_ignores_windows_paths() {
  command -v powershell.exe >/dev/null 2>&1 || return 0   # nur unter WSL prüfbar
  local wintemp dir
  # shellcheck disable=SC2016  # PowerShell-Ausdruck
  wintemp="$(wslpath "$(powershell.exe -NoProfile -Command '$env:TEMP' | tr -d '\r')")"
  dir="$wintemp/wsl-setup-have-$$"
  mkdir -p "$dir" && printf '#!/bin/sh\n' > "$dir/fakecmd-wslsetup" && chmod +x "$dir/fakecmd-wslsetup"
  if PATH="$PATH:$dir" have fakecmd-wslsetup; then fail "${FUNCNAME[0]}" "Windows-Pfad als vorhanden erkannt"; fi
  rm -f "$dir/fakecmd-wslsetup" && rmdir "$dir"
}

for t in $(declare -F | awk '{print $3}' | grep '^test_'); do "$t"; done
if [[ $FAILURES -gt 0 ]]; then echo "test_common: $FAILURES Fehler" >&2; exit 1; fi
echo "test_common: OK"
