#!/usr/bin/env bash
# shellcheck disable=SC2016  # stub/module code is evaluated later on purpose
# Tests for modules, using stubs instead of real installers.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FAILURES=0
fail() { echo "FAIL: $1 – $2" >&2; FAILURES=$((FAILURES + 1)); }

# Runs a module in a subshell with stubbed commands.
# $1 module, $2 extra stub code. Output: the module's stderr.
run_module() {
  bash -c '
    set -euo pipefail
    export WSL_SETUP_DIR="$1"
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
  [[ $(sha256sum < "$BASHRC") == "$before" ]] || fail "${FUNCNAME[0]}" ".bashrc changed: $(cat "$BASHRC")"
  [[ $out == *skipped* ]] || fail "${FUNCNAME[0]}" "no skip message: $out"
}

test_node_writes_block_when_no_fnm_config() {
  new_env
  : > "$BASHRC"
  run_module 30-node.sh 'have() { [[ $1 == fnm ]] || command -v "$1" >/dev/null; }; fnm() { [[ $1 == ls ]] && echo "* v22.0.0 default"; return 0; }' >/dev/null
  grep -qxF '# >>> wsl-setup:node >>>' "$BASHRC" || fail "${FUNCNAME[0]}" "block missing"
  grep -qF 'fnm env --use-on-cd --shell bash' "$BASHRC" || fail "${FUNCNAME[0]}" "fnm env missing"
}

test_node_keeps_existing_default() {
  new_env
  : > "$BASHRC"
  local log; log="$(dirname "$BASHRC")/fnm"; : > "$log"
  run_module 30-node.sh "have() { [[ \$1 == fnm ]] || command -v \"\$1\" >/dev/null; }; fnm() { echo \"\$*\" >> $log; [[ \$1 == ls ]] && echo '* v22.0.0 default'; return 0; }" >/dev/null
  if grep -qE '^(install|default)' "$log"; then fail "${FUNCNAME[0]}" "default touched: $(cat "$log")"; fi
}

test_node_installs_lts_when_no_default() {
  new_env
  : > "$BASHRC"
  local log; log="$(dirname "$BASHRC")/fnm"; : > "$log"
  run_module 30-node.sh "have() { [[ \$1 == fnm ]] || command -v \"\$1\" >/dev/null; }; fnm() { echo \"\$*\" >> $log; [[ \$1 == ls ]] && echo '* system'; return 0; }" >/dev/null
  grep -qx 'install --lts' "$log" || fail "${FUNCNAME[0]}" "no LTS install: $(cat "$log")"
  grep -qx 'default lts-latest' "$log" || fail "${FUNCNAME[0]}" "no default: $(cat "$log")"
}

test_ohmyposh_block_and_idempotent() {
  new_env
  : > "$BASHRC"
  local stubs='have() { [[ $1 == oh-my-posh ]] || command -v "$1" >/dev/null; }; HOME_THEME_DIR=$(mktemp -d); export XDG_CONFIG_HOME=$HOME_THEME_DIR; mkdir -p $XDG_CONFIG_HOME/oh-my-posh; touch $XDG_CONFIG_HOME/oh-my-posh/hunk.omp.json'
  run_module 50-ohmyposh.sh "$stubs" >/dev/null
  grep -qF 'oh-my-posh init bash --config' "$BASHRC" || fail "${FUNCNAME[0]}" "init line missing"
  local h; h=$(sha256sum < "$BASHRC")
  run_module 50-ohmyposh.sh "$stubs" >/dev/null
  [[ $(sha256sum < "$BASHRC") == "$h" ]] || fail "${FUNCNAME[0]}" "second run changes .bashrc"
  [[ ! -s $CALLS ]] || fail "${FUNCNAME[0]}" "unnecessary downloads: $(cat "$CALLS")"
}

git_stubs='have() { [[ $1 == gh ]] || command -v "$1" >/dev/null; }; gh() { return 0; }; ssh-keygen() { echo "ssh-keygen $*" >> "$CALLS"; mkdir -p "$HOME/.ssh"; touch "$HOME/.ssh/id_ed25519" "$HOME/.ssh/id_ed25519.pub"; }'

test_git_configures_when_unset() {
  new_env
  local home; home="$(mktemp -d)"
  out=$(printf 'Max Muster\nmax@example.org\n' | HOME="$home" GIT_CONFIG_GLOBAL="$home/gitconfig" run_module 20-git.sh "$git_stubs")
  [[ "$(git config --file "$home/gitconfig" user.name)" == "Max Muster" ]] || fail "${FUNCNAME[0]}" "user.name missing: $out"
  [[ "$(git config --file "$home/gitconfig" user.email)" == "max@example.org" ]] || fail "${FUNCNAME[0]}" "user.email missing"
  [[ "$(git config --file "$home/gitconfig" init.defaultBranch)" == "main" ]] || fail "${FUNCNAME[0]}" "defaultBranch missing"
  grep -q 'ssh-keygen -t ed25519' "$CALLS" || fail "${FUNCNAME[0]}" "no SSH key generated"
}

test_git_skips_when_configured() {
  new_env
  local home; home="$(mktemp -d)"
  mkdir -p "$home/.ssh"; touch "$home/.ssh/id_ed25519"
  printf '[user]\n\tname = A\n\temail = a@b.c\n[init]\n\tdefaultBranch = main\n' > "$home/gitconfig"
  local before; before=$(sha256sum < "$home/gitconfig")
  HOME="$home" GIT_CONFIG_GLOBAL="$home/gitconfig" run_module 20-git.sh "$git_stubs" < /dev/null >/dev/null
  [[ $(sha256sum < "$home/gitconfig") == "$before" ]] || fail "${FUNCNAME[0]}" "gitconfig changed"
  if grep -q ssh-keygen "$CALLS"; then fail "${FUNCNAME[0]}" "SSH key generated although one exists"; fi
}

# gh stub with sign-in state: signed in once "$GH_STATE" exists; logs to $CALLS.
# GH_LOGIN_OK=0 makes "gh auth login" fail.
gh_state_stubs='have() { [[ $1 == gh ]] || command -v "$1" >/dev/null; }
ssh-keygen() { mkdir -p "$HOME/.ssh"; touch "$HOME/.ssh/id_ed25519" "$HOME/.ssh/id_ed25519.pub"; }
gh() {
  echo "gh $*" >> "$CALLS"
  case "$1 $2" in
    "auth status") [[ -f $GH_STATE ]] ;;
    "auth login") [[ ${GH_LOGIN_OK:-1} == 1 ]] && touch "$GH_STATE" ;;
    "auth setup-git") git config --global credential.https://github.com.helper "!gh auth git-credential" ;;
    "api user") echo "123+octo@users.noreply.github.com" ;;
    *) return 0 ;;
  esac
}'

# new_git_env: fresh $CALLS and an empty home in HOME_DIR (not signed in).
new_git_env() {
  new_env
  HOME_DIR="$(mktemp -d)"; GH_STATE="$HOME_DIR/gh-signed-in"; export HOME_DIR GH_STATE
}

# Runs 20-git.sh in HOME_DIR with gh_state_stubs; $1 = stdin. Output: stderr.
run_git_module() {
  printf '%s' "$1" | HOME="$HOME_DIR" GIT_CONFIG_GLOBAL="$HOME_DIR/gitconfig" run_module 20-git.sh "$gh_state_stubs"
}

test_git_signs_in_before_asking_email() {
  new_git_env
  local out; out=$(run_git_module $'Max\n\n')
  grep -q '^gh auth login' "$CALLS" || fail "${FUNCNAME[0]}" "no gh auth login: $(cat "$CALLS")"
  [[ "$(git config --file "$HOME_DIR/gitconfig" user.email)" == "123+octo@users.noreply.github.com" ]] \
    || fail "${FUNCNAME[0]}" "noreply default not used: $out"
}

test_git_typed_email_overrides_noreply_default() {
  new_git_env
  run_git_module $'Max\nmax@example.org\n' >/dev/null
  [[ "$(git config --file "$HOME_DIR/gitconfig" user.email)" == "max@example.org" ]] || fail "${FUNCNAME[0]}" "typed e-mail not used"
}

test_git_sets_up_gh_credentials() {
  new_git_env
  run_git_module $'Max\n\n' >/dev/null
  grep -q '^gh auth setup-git' "$CALLS" || fail "${FUNCNAME[0]}" "setup-git not called: $(cat "$CALLS")"
  : > "$CALLS"
  local out; out=$(run_git_module '')
  if grep -qE '^gh auth (login|setup-git)' "$CALLS"; then fail "${FUNCNAME[0]}" "second run signs in or sets up again: $(cat "$CALLS")"; fi
  [[ $out == *"credentials – skipped"* ]] || fail "${FUNCNAME[0]}" "no skip message: $out"
}

test_git_continues_when_sign_in_fails() {
  new_git_env
  local out; out=$(GH_LOGIN_OK=0 run_git_module $'Max\nmax@example.org\n')
  [[ $out != *MODUL-EXIT* ]] || fail "${FUNCNAME[0]}" "module failed: $out"
  [[ $out == *"gh auth login"* ]] || fail "${FUNCNAME[0]}" "no hint to sign in later: $out"
  if grep -qE '^gh (auth setup-git|api)' "$CALLS"; then fail "${FUNCNAME[0]}" "gh used although not signed in: $(cat "$CALLS")"; fi
  [[ "$(git config --file "$HOME_DIR/gitconfig" user.email)" == "max@example.org" ]] || fail "${FUNCNAME[0]}" "e-mail not set"
}

test_git_warns_about_private_email_but_keeps_it() {
  new_git_env
  touch "$GH_STATE"
  printf '[user]\n\tname = A\n\temail = a@example.org\n' > "$HOME_DIR/gitconfig"
  local out; out=$(run_git_module '')
  [[ "$(git config --file "$HOME_DIR/gitconfig" user.email)" == "a@example.org" ]] || fail "${FUNCNAME[0]}" "existing e-mail changed"
  [[ $out == *"123+octo@users.noreply.github.com"* ]] || fail "${FUNCNAME[0]}" "no noreply hint: $out"
}

test_ohmyposh_skips_unmanaged_init() {
  new_env
  printf 'eval "$(oh-my-posh init bash --config ~/x.omp.json)"\n' > "$BASHRC"
  local before out; before=$(sha256sum < "$BASHRC")
  out=$(run_module 50-ohmyposh.sh 'have() { [[ $1 == oh-my-posh ]] || command -v "$1" >/dev/null; }; export XDG_CONFIG_HOME=$(mktemp -d); mkdir -p $XDG_CONFIG_HOME/oh-my-posh; touch $XDG_CONFIG_HOME/oh-my-posh/hunk.omp.json')
  [[ $(sha256sum < "$BASHRC") == "$before" ]] || fail "${FUNCNAME[0]}" ".bashrc changed: $(cat "$BASHRC")"
  [[ $out == *skipped* ]] || fail "${FUNCNAME[0]}" "no skip message: $out"
}

test_base_passes_debian_frontend_through_sudo() {
  new_env
  run_module 10-base.sh 'sudo() { echo "sudo $*" >> "$CALLS"; }' >/dev/null
  grep -q apt-get "$CALLS" || { fail "${FUNCNAME[0]}" "no apt-get calls"; return; }
  if grep apt-get "$CALLS" | grep -v 'DEBIAN_FRONTEND=noninteractive' | grep -q .; then
    fail "${FUNCNAME[0]}" "apt-get without DEBIAN_FRONTEND: $(cat "$CALLS")"
  fi
}

test_ai_cli_codex_non_interactive() {
  new_env
  run_module 60-ai-cli.sh 'have() { [[ $1 == claude ]]; }; sh() { echo "sh CODEX_NON_INTERACTIVE=${CODEX_NON_INTERACTIVE:-unset}" >> "$CALLS"; }' >/dev/null
  grep -q 'codex/install.sh' "$CALLS" || { fail "${FUNCNAME[0]}" "Codex installer not called: $(cat "$CALLS")"; return; }
  grep -qx 'sh CODEX_NON_INTERACTIVE=1' "$CALLS" || fail "${FUNCNAME[0]}" "CODEX_NON_INTERACTIVE not set: $(cat "$CALLS")"
}

test_ohmyposh_block_works_without_local_bin_in_path() {
  # Ubuntu's ~/.profile sources ~/.bashrc before adding ~/.local/bin to PATH.
  new_env
  : > "$BASHRC"
  run_module 50-ohmyposh.sh 'have() { [[ $1 == oh-my-posh ]] || command -v "$1" >/dev/null; }; export XDG_CONFIG_HOME=$(mktemp -d); mkdir -p $XDG_CONFIG_HOME/oh-my-posh; touch $XDG_CONFIG_HOME/oh-my-posh/hunk.omp.json' >/dev/null
  local home out
  home="$(mktemp -d)"
  mkdir -p "$home/.local/bin"
  printf '#!/bin/sh\necho "echo OMP_OK"\n' > "$home/.local/bin/oh-my-posh"
  chmod +x "$home/.local/bin/oh-my-posh"
  out=$(env -i HOME="$home" PATH=/usr/bin:/bin bash -c 'source "$1"' _ "$BASHRC" 2>&1)
  [[ $out == *OMP_OK* && $out != *"not found"* ]] || fail "${FUNCNAME[0]}" "oh-my-posh not found from .bashrc: $out"
}

test_ohmyposh_block_silent_when_binary_missing() {
  new_env
  : > "$BASHRC"
  run_module 50-ohmyposh.sh 'have() { [[ $1 == oh-my-posh ]] || command -v "$1" >/dev/null; }; export XDG_CONFIG_HOME=$(mktemp -d); mkdir -p $XDG_CONFIG_HOME/oh-my-posh; touch $XDG_CONFIG_HOME/oh-my-posh/hunk.omp.json' >/dev/null
  local out
  out=$(env -i HOME="$(mktemp -d)" PATH=/usr/bin:/bin bash -c 'source "$1"' _ "$BASHRC" 2>&1)
  [[ -z $out ]] || fail "${FUNCNAME[0]}" "output when oh-my-posh is missing: $out"
}

test_repo_theme_has_space_after_icon() {
  grep -qF '{{.Icon}} "' "$ROOT/themes/hunk.omp.json" || fail "${FUNCNAME[0]}" "no space after {{.Icon}}"
  python3 -I -c 'import json,sys; json.load(open(sys.argv[1]))' "$ROOT/themes/hunk.omp.json" || fail "${FUNCNAME[0]}" "theme is not valid JSON"
}

test_ohmyposh_installs_repo_theme_over_old_one() {
  new_env
  : > "$BASHRC"
  local cfg; cfg="$(mktemp -d)"
  mkdir -p "$cfg/oh-my-posh" && echo '{"old": true}' > "$cfg/oh-my-posh/hunk.omp.json"
  run_module 50-ohmyposh.sh "have() { [[ \$1 == oh-my-posh ]] || command -v \"\$1\" >/dev/null; }; export XDG_CONFIG_HOME=$cfg" >/dev/null
  cmp -s "$cfg/oh-my-posh/hunk.omp.json" "$ROOT/themes/hunk.omp.json" || fail "${FUNCNAME[0]}" "theme not replaced with repo version"
  [[ ! -s $CALLS ]] || fail "${FUNCNAME[0]}" "theme downloaded instead of copied: $(cat "$CALLS")"
}

claude_stubs='have() { [[ $1 == jq ]] || command -v "$1" >/dev/null; }'

test_claude_creates_settings_with_statusline() {
  new_env
  local home; home="$(mktemp -d)"
  HOME="$home" run_module 70-claude.sh "$claude_stubs" >/dev/null
  python3 -I -c 'import json,sys; s=json.load(open(sys.argv[1])); sys.exit(0 if s["statusLine"]=={"type": "command", "command": sys.argv[2]} else 1)' \
    "$home/.claude/settings.json" "$home/.claude/statusline.sh" || fail "${FUNCNAME[0]}" "statusLine missing or different: $(cat "$home/.claude/settings.json")"
  cmp -s "$home/.claude/statusline.sh" "$ROOT/claude/statusline.sh" || fail "${FUNCNAME[0]}" "script not copied"
  [[ -x $home/.claude/statusline.sh ]] || fail "${FUNCNAME[0]}" "script not executable"
}

# Claude Code runs the statusLine command with /bin/sh (dash on Ubuntu).
test_claude_statusline_runs_under_sh() {
  new_env
  local home cmd out; home="$(mktemp -d)"
  HOME="$home" run_module 70-claude.sh "$claude_stubs" >/dev/null
  cmd=$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["statusLine"]["command"])' "$home/.claude/settings.json")
  out=$(echo '{"model":{"display_name":"Opus"},"context_window":{"used_percentage":42},"rate_limits":{"five_hour":{"used_percentage":10},"seven_day":{"used_percentage":90}}}' \
    | sh -c "$cmd" 2>&1) || fail "${FUNCNAME[0]}" "command failed under sh: $out"
  [[ $out == *Opus* && $out == *"▰▰▰▰▱▱▱▱▱▱ 42%"* && $out == *"10%"* && $out == *"90%"* ]] \
    || fail "${FUNCNAME[0]}" "unexpected output: $out"
}

test_claude_statusline_handles_empty_input() {
  local out
  out=$(echo '{}' | sh -c "$ROOT/claude/statusline.sh" 2>&1) || fail "${FUNCNAME[0]}" "failed: $out"
  [[ $out == *'?'* && $out != *ctx* ]] || fail "${FUNCNAME[0]}" "unexpected output: $out"
}

test_claude_replaces_old_script() {
  new_env
  local home; home="$(mktemp -d)"
  mkdir -p "$home/.claude" && echo 'echo old' > "$home/.claude/statusline.sh"
  HOME="$home" run_module 70-claude.sh "$claude_stubs" >/dev/null
  cmp -s "$home/.claude/statusline.sh" "$ROOT/claude/statusline.sh" || fail "${FUNCNAME[0]}" "old script not replaced"
}

test_claude_replaces_old_inline_command() {
  new_env
  local home; home="$(mktemp -d)"
  mkdir -p "$home/.claude"
  echo '{"statusLine": {"type": "command", "command": "input=$(cat); echo inline"}, "theme": "auto"}' > "$home/.claude/settings.json"
  HOME="$home" run_module 70-claude.sh "$claude_stubs" >/dev/null
  python3 -I -c 'import json,sys; s=json.load(open(sys.argv[1])); sys.exit(0 if s["statusLine"]["command"]==sys.argv[2] and s["theme"]=="auto" else 1)' \
    "$home/.claude/settings.json" "$home/.claude/statusline.sh" || fail "${FUNCNAME[0]}" "inline command not replaced: $(cat "$home/.claude/settings.json")"
}

test_claude_keeps_other_settings_and_backs_up() {
  new_env
  local home; home="$(mktemp -d)"
  mkdir -p "$home/.claude"
  echo '{"model": "opus", "enabledPlugins": {"superpowers@claude-plugins-official": true}}' > "$home/.claude/settings.json"
  HOME="$home" run_module 70-claude.sh "$claude_stubs" >/dev/null
  python3 -I -c 'import json,sys; s=json.load(open(sys.argv[1])); sys.exit(0 if s["model"]=="opus" and s["enabledPlugins"] and "statusLine" in s else 1)' \
    "$home/.claude/settings.json" || fail "${FUNCNAME[0]}" "other settings lost: $(cat "$home/.claude/settings.json")"
  grep -q '"opus"' "$home/.claude/settings.json.bak-wsl-setup" 2>/dev/null || fail "${FUNCNAME[0]}" "no backup of the previous settings"
}

test_claude_idempotent() {
  new_env
  local home h; home="$(mktemp -d)"
  HOME="$home" run_module 70-claude.sh "$claude_stubs" >/dev/null
  h=$(sha256sum < "$home/.claude/settings.json")
  local out; out=$(HOME="$home" run_module 70-claude.sh "$claude_stubs")
  [[ $(sha256sum < "$home/.claude/settings.json") == "$h" ]] || fail "${FUNCNAME[0]}" "second run changed settings.json"
  [[ $out == *skipped* ]] || fail "${FUNCNAME[0]}" "no skip message: $out"
}

test_claude_warns_without_jq() {
  new_env
  local home out; home="$(mktemp -d)"
  out=$(HOME="$home" run_module 70-claude.sh 'have() { [[ $1 != jq ]] && command -v "$1" >/dev/null; }')
  [[ $out == *jq* ]] || fail "${FUNCNAME[0]}" "no jq warning: $out"
  [[ -f $home/.claude/settings.json ]] || fail "${FUNCNAME[0]}" "settings not written"
}

test_claude_invalid_json_untouched() {
  new_env
  local home before; home="$(mktemp -d)"
  mkdir -p "$home/.claude" && echo '{ broken' > "$home/.claude/settings.json"
  before=$(sha256sum < "$home/.claude/settings.json")
  HOME="$home" run_module 70-claude.sh "$claude_stubs" >/dev/null
  [[ $(sha256sum < "$home/.claude/settings.json") == "$before" ]] || fail "${FUNCNAME[0]}" "broken settings.json was overwritten"
}

test_base_installs_jq() {
  new_env
  run_module 10-base.sh 'sudo() { echo "sudo $*" >> "$CALLS"; }' >/dev/null
  grep 'apt-get install' "$CALLS" | grep -qw jq || fail "${FUNCNAME[0]}" "jq not installed: $(cat "$CALLS")"
}

test_base_installs_shellcheck() {
  new_env
  run_module 10-base.sh 'sudo() { echo "sudo $*" >> "$CALLS"; }' >/dev/null
  grep 'apt-get install' "$CALLS" | grep -qw shellcheck || fail "${FUNCNAME[0]}" "shellcheck not installed: $(cat "$CALLS")"
}

for t in $(declare -F | awk '{print $3}' | grep '^test_'); do "$t"; done
if [[ $FAILURES -gt 0 ]]; then echo "test_modules: $FAILURES failure(s)" >&2; exit 1; fi
echo "test_modules: OK"
