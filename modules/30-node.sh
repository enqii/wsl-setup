#!/usr/bin/env bash
# Node.js via fnm.

fnm_dir="$HOME/.local/share/fnm"
bashrc_file="${BASHRC:-$HOME/.bashrc}"

if have fnm || [[ -x $fnm_dir/fnm ]]; then
  ok "fnm already installed – skipped"
else
  info "Installing fnm"
  curl -fsSL https://fnm.vercel.app/install | bash -s -- --skip-shell
fi
export PATH="$fnm_dir:$PATH"

# An entry created by the fnm installer (or by hand) takes precedence,
# so fnm is not initialised twice.
if ! bashrc_has_block node && [[ -f $bashrc_file ]] && grep -qF 'fnm env' "$bashrc_file"; then
  warn "fnm is already set up in ~/.bashrc – skipped"
else
  # shellcheck disable=SC2016
  bashrc_block node 'FNM_PATH="$HOME/.local/share/fnm"
if [ -d "$FNM_PATH" ]; then
  export PATH="$FNM_PATH:$PATH"
  eval "$(fnm env --use-on-cd --shell bash)"
fi'
fi

# An existing default version is a deliberate choice and is left untouched.
if fnm ls | grep -qE '(^|[ ,])default($|[ ,])'; then
  ok "Node default version already set – skipped"
else
  info "Installing Node LTS"
  fnm install --lts
  fnm default lts-latest   # 'fnm install --lts' creates the lts-latest alias
  ok "Node LTS installed and set as default"
fi
