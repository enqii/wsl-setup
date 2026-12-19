#!/usr/bin/env bash
# Runs all tests: tests/test_*.sh, Windows tests and shellcheck.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT" || exit 1
status=0

for t in tests/test_*.sh; do
  bash "$t" || status=1
done

if command -v pwsh.exe >/dev/null 2>&1; then
  pwsh.exe -NoProfile -ExecutionPolicy Bypass -File "$(wslpath -w tests/windows/Test-Setup.ps1)" || status=1
else
  echo "WARNING: pwsh.exe not found – Windows tests skipped" >&2
fi

if command -v shellcheck >/dev/null 2>&1; then
  files=(setup.sh lib/*.sh modules/*.sh claude/*.sh tests/*.sh)
  existing=()
  for f in "${files[@]}"; do [[ -f $f ]] && existing+=("$f"); done
  if shellcheck -x "${existing[@]}"; then echo "shellcheck: OK"; else status=1; fi
else
  echo "WARNING: shellcheck not installed – skipped (sudo apt install shellcheck)" >&2
fi

if [[ $status -eq 0 ]]; then echo "ALL TESTS PASSED"; else echo "TESTS FAILED" >&2; fi
exit $status
