#!/usr/bin/env bash
# Führt alle Tests aus: tests/test_*.sh und shellcheck.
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
  echo "WARNUNG: pwsh.exe nicht gefunden – Windows-Tests übersprungen" >&2
fi

if command -v shellcheck >/dev/null 2>&1; then
  files=(setup.sh lib/*.sh modules/*.sh tests/*.sh)
  existing=()
  for f in "${files[@]}"; do [[ -f $f ]] && existing+=("$f"); done
  if shellcheck -x "${existing[@]}"; then echo "shellcheck: OK"; else status=1; fi
else
  echo "WARNUNG: shellcheck nicht installiert – übersprungen (sudo apt install shellcheck)" >&2
fi

if [[ $status -eq 0 ]]; then echo "ALLE TESTS OK"; else echo "TESTS FEHLGESCHLAGEN" >&2; fi
exit $status
