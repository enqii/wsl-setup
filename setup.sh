#!/usr/bin/env bash
# WSL-Setup: führt alle Module aus modules/ aus, oder nur die genannten.
#   ./setup.sh            alle Module
#   ./setup.sh node uv    nur diese Module
set -euo pipefail

WSL_SETUP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export WSL_SETUP_DIR
# shellcheck source=lib/common.sh
source "$WSL_SETUP_DIR/lib/common.sh"

[[ $EUID -eq 0 ]] && die "Bitte als normaler User starten, nicht als root/sudo."

modules_dir="${WSL_SETUP_MODULES_DIR:-$WSL_SETUP_DIR/modules}"

module_name() { local b; b="$(basename "$1" .sh)"; printf '%s' "${b#[0-9][0-9]-}"; }

all=()
for f in "$modules_dir"/*.sh; do [[ -f $f ]] && all+=("$f"); done
[[ ${#all[@]} -gt 0 ]] || die "Keine Module in $modules_dir gefunden."

selected=()
if [[ $# -eq 0 ]]; then
  selected=("${all[@]}")
else
  available=""
  for f in "${all[@]}"; do available+=" $(module_name "$f")"; done
  for want in "$@"; do
    match=""
    for f in "${all[@]}"; do [[ "$(module_name "$f")" == "$want" ]] && match="$f"; done
    [[ -n $match ]] || die "Unbekanntes Modul '$want'. Verfügbar:$available"
    selected+=("$match")
  done
fi

for f in "${selected[@]}"; do
  name="$(module_name "$f")"
  info "Modul: $name"
  if ! bash -c 'set -euo pipefail; source "$1"; source "$2"' _ "$WSL_SETUP_DIR/lib/common.sh" "$f"; then
    die "Modul '$name' ist fehlgeschlagen. Nach Behebung erneut starten: ./setup.sh $name"
  fi
done

ok "Fertig. Neue Shell öffnen oder 'source ~/.bashrc' ausführen."
