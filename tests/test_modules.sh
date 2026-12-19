#!/usr/bin/env bash
# shellcheck disable=SC2016  # Stub-/Modulcode wird bewusst erst später ausgewertet
# Tests für Module mit Stubs statt echter Installer.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FAILURES=0
fail() { echo "FAIL: $1 – $2" >&2; FAILURES=$((FAILURES + 1)); }

# Führt ein Modul in einer Subshell mit gestubbten Befehlen aus.
# $1 Modul, $2 zusätzlicher Stub-Code. Ausgabe: stderr des Moduls.
run_module() {
  bash -c '
    set -euo pipefail
    source "$1/lib/common.sh"
    curl() { echo "curl $*" >> "$CALLS"; }
    eval "$3"
    source "$1/modules/$2"
  ' _ "$ROOT" "$1" "$2" 2>&1 || echo "MODUL-EXIT $?"
}

new_env() {
  local d; d="$(mktemp -d)"
  BASHRC="$d/bashrc"; CALLS="$d/calls"; export BASHRC CALLS
  : > "$CALLS"
}

test_node_skips_unmanaged_fnm() {
  new_env
  # shellcheck disable=SC2016
  printf '# fnm\neval "$(fnm env --shell bash)"\n' > "$BASHRC"
  local before out
  before=$(sha256sum < "$BASHRC")
  out=$(run_module 30-node.sh 'have() { [[ $1 == fnm ]] || command -v "$1" >/dev/null; }; fnm() { [[ $1 == default ]] && return 0; [[ $1 == ls ]] && echo "* v22.0.0 default"; return 0; }')
  [[ $(sha256sum < "$BASHRC") == "$before" ]] || fail "${FUNCNAME[0]}" ".bashrc verändert: $(cat "$BASHRC")"
  [[ $out == *übersprungen* ]] || fail "${FUNCNAME[0]}" "keine Skip-Meldung: $out"
}

test_node_writes_block_when_no_fnm_config() {
  new_env
  : > "$BASHRC"
  run_module 30-node.sh 'have() { [[ $1 == fnm ]] || command -v "$1" >/dev/null; }; fnm() { [[ $1 == ls ]] && echo "* v22.0.0 default"; return 0; }' >/dev/null
  grep -qxF '# >>> wsl-setup:node >>>' "$BASHRC" || fail "${FUNCNAME[0]}" "Block fehlt"
  grep -qF 'fnm env --use-on-cd --shell bash' "$BASHRC" || fail "${FUNCNAME[0]}" "fnm env fehlt"
}

test_node_keeps_existing_default() {
  new_env
  : > "$BASHRC"
  local log; log="$(dirname "$BASHRC")/fnm"; : > "$log"
  run_module 30-node.sh "have() { [[ \$1 == fnm ]] || command -v \"\$1\" >/dev/null; }; fnm() { echo \"\$*\" >> $log; [[ \$1 == ls ]] && echo '* v22.0.0 default'; return 0; }" >/dev/null
  if grep -qE '^(install|default)' "$log"; then fail "${FUNCNAME[0]}" "Standard angefasst: $(cat "$log")"; fi
}

test_node_installs_lts_when_no_default() {
  new_env
  : > "$BASHRC"
  local log; log="$(dirname "$BASHRC")/fnm"; : > "$log"
  run_module 30-node.sh "have() { [[ \$1 == fnm ]] || command -v \"\$1\" >/dev/null; }; fnm() { echo \"\$*\" >> $log; [[ \$1 == ls ]] && echo '* system'; return 0; }" >/dev/null
  grep -qx 'install --lts' "$log" || fail "${FUNCNAME[0]}" "keine LTS-Installation: $(cat "$log")"
  grep -qx 'default lts-latest' "$log" || fail "${FUNCNAME[0]}" "kein Default: $(cat "$log")"
}

test_ohmyposh_block_and_idempotent() {
  new_env
  : > "$BASHRC"
  local stubs='have() { [[ $1 == oh-my-posh ]] || command -v "$1" >/dev/null; }; HOME_THEME_DIR=$(mktemp -d); export XDG_CONFIG_HOME=$HOME_THEME_DIR; mkdir -p $XDG_CONFIG_HOME/oh-my-posh; touch $XDG_CONFIG_HOME/oh-my-posh/hunk.omp.json'
  run_module 50-ohmyposh.sh "$stubs" >/dev/null
  grep -qF 'oh-my-posh init bash --config' "$BASHRC" || fail "${FUNCNAME[0]}" "Init-Zeile fehlt"
  local h; h=$(sha256sum < "$BASHRC")
  run_module 50-ohmyposh.sh "$stubs" >/dev/null
  [[ $(sha256sum < "$BASHRC") == "$h" ]] || fail "${FUNCNAME[0]}" "zweiter Lauf ändert .bashrc"
  [[ ! -s $CALLS ]] || fail "${FUNCNAME[0]}" "unnötige Downloads: $(cat "$CALLS")"
}

git_stubs='have() { [[ $1 == gh ]] || command -v "$1" >/dev/null; }; gh() { return 0; }; ssh-keygen() { echo "ssh-keygen $*" >> "$CALLS"; mkdir -p "$HOME/.ssh"; touch "$HOME/.ssh/id_ed25519" "$HOME/.ssh/id_ed25519.pub"; }'

test_git_configures_when_unset() {
  new_env
  local home; home="$(mktemp -d)"
  out=$(printf 'Max Muster\nmax@example.org\n' | HOME="$home" GIT_CONFIG_GLOBAL="$home/gitconfig" run_module 20-git.sh "$git_stubs")
  [[ "$(git config --file "$home/gitconfig" user.name)" == "Max Muster" ]] || fail "${FUNCNAME[0]}" "user.name fehlt: $out"
  [[ "$(git config --file "$home/gitconfig" user.email)" == "max@example.org" ]] || fail "${FUNCNAME[0]}" "user.email fehlt"
  [[ "$(git config --file "$home/gitconfig" init.defaultBranch)" == "main" ]] || fail "${FUNCNAME[0]}" "defaultBranch fehlt"
  grep -q 'ssh-keygen -t ed25519' "$CALLS" || fail "${FUNCNAME[0]}" "kein SSH-Key erzeugt"
}

test_git_skips_when_configured() {
  new_env
  local home; home="$(mktemp -d)"
  mkdir -p "$home/.ssh"; touch "$home/.ssh/id_ed25519"
  printf '[user]\n\tname = A\n\temail = a@b.c\n[init]\n\tdefaultBranch = main\n' > "$home/gitconfig"
  local before; before=$(sha256sum < "$home/gitconfig")
  HOME="$home" GIT_CONFIG_GLOBAL="$home/gitconfig" run_module 20-git.sh "$git_stubs" < /dev/null >/dev/null
  [[ $(sha256sum < "$home/gitconfig") == "$before" ]] || fail "${FUNCNAME[0]}" "gitconfig verändert"
  if grep -q ssh-keygen "$CALLS"; then fail "${FUNCNAME[0]}" "SSH-Key trotz vorhandenem Key erzeugt"; fi
}

test_ohmyposh_skips_unmanaged_init() {
  new_env
  printf 'eval "$(oh-my-posh init bash --config ~/x.omp.json)"\n' > "$BASHRC"
  local before out; before=$(sha256sum < "$BASHRC")
  out=$(run_module 50-ohmyposh.sh 'have() { [[ $1 == oh-my-posh ]] || command -v "$1" >/dev/null; }; export XDG_CONFIG_HOME=$(mktemp -d); mkdir -p $XDG_CONFIG_HOME/oh-my-posh; touch $XDG_CONFIG_HOME/oh-my-posh/hunk.omp.json')
  [[ $(sha256sum < "$BASHRC") == "$before" ]] || fail "${FUNCNAME[0]}" ".bashrc verändert: $(cat "$BASHRC")"
  [[ $out == *übersprungen* ]] || fail "${FUNCNAME[0]}" "keine Skip-Meldung: $out"
}

test_base_passes_debian_frontend_through_sudo() {
  new_env
  run_module 10-base.sh 'sudo() { echo "sudo $*" >> "$CALLS"; }' >/dev/null
  grep -q apt-get "$CALLS" || { fail "${FUNCNAME[0]}" "keine apt-get-Aufrufe"; return; }
  if grep apt-get "$CALLS" | grep -v 'DEBIAN_FRONTEND=noninteractive' | grep -q .; then
    fail "${FUNCNAME[0]}" "apt-get ohne DEBIAN_FRONTEND: $(cat "$CALLS")"
  fi
}

for t in $(declare -F | awk '{print $3}' | grep '^test_'); do "$t"; done
if [[ $FAILURES -gt 0 ]]; then echo "test_modules: $FAILURES Fehler" >&2; exit 1; fi
echo "test_modules: OK"
