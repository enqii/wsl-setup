#!/usr/bin/env bash
# WSL setup: runs all modules in modules/, or only the ones named.
#   ./setup.sh            all modules
#   ./setup.sh node uv    only these modules
set -euo pipefail

WSL_SETUP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export WSL_SETUP_DIR
# shellcheck source=lib/common.sh
source "$WSL_SETUP_DIR/lib/common.sh"

[[ $EUID -eq 0 ]] && die "Please run as a normal user, not as root/sudo."

modules_dir="${WSL_SETUP_MODULES_DIR:-$WSL_SETUP_DIR/modules}"

module_name() { local b; b="$(basename "$1" .sh)"; printf '%s' "${b#[0-9][0-9]-}"; }

all=()
for f in "$modules_dir"/*.sh; do [[ -f $f ]] && all+=("$f"); done
[[ ${#all[@]} -gt 0 ]] || die "No modules found in $modules_dir."

selected=()
if [[ $# -eq 0 ]]; then
  selected=("${all[@]}")
else
  available=""
  for f in "${all[@]}"; do available+=" $(module_name "$f")"; done
  for want in "$@"; do
    match=""
    for f in "${all[@]}"; do [[ "$(module_name "$f")" == "$want" ]] && match="$f"; done
    [[ -n $match ]] || die "Unknown module '$want'. Available:$available"
    selected+=("$match")
  done
fi

for f in "${selected[@]}"; do
  name="$(module_name "$f")"
  info "Module: $name"
  if ! bash -c 'set -euo pipefail; source "$1"; source "$2"' _ "$WSL_SETUP_DIR/lib/common.sh" "$f"; then
    die "Module '$name' failed. After fixing the problem, run again: ./setup.sh $name"
  fi
done

ok "Done. Open a new shell or run 'source ~/.bashrc'."
