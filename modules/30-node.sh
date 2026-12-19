#!/usr/bin/env bash
# Node.js über fnm.

fnm_dir="$HOME/.local/share/fnm"
bashrc_file="${BASHRC:-$HOME/.bashrc}"

if have fnm || [[ -x $fnm_dir/fnm ]]; then
  ok "fnm bereits installiert – übersprungen"
else
  info "Installiere fnm"
  curl -fsSL https://fnm.vercel.app/install | bash -s -- --skip-shell
fi
export PATH="$fnm_dir:$PATH"

# Ein vom fnm-Installer (oder von Hand) angelegter Eintrag hat Vorrang,
# damit fnm nicht doppelt initialisiert wird.
if ! bashrc_has_block node && [[ -f $bashrc_file ]] && grep -qF 'fnm env' "$bashrc_file"; then
  warn "fnm ist bereits in ~/.bashrc eingerichtet – übersprungen"
else
  # shellcheck disable=SC2016
  bashrc_block node 'FNM_PATH="$HOME/.local/share/fnm"
if [ -d "$FNM_PATH" ]; then
  export PATH="$FNM_PATH:$PATH"
  eval "$(fnm env --use-on-cd --shell bash)"
fi'
fi

# Ein bereits gesetzter Standard ist eine bewusste Wahl und bleibt unangetastet.
if fnm ls | grep -qE '(^|[ ,])default($|[ ,])'; then
  ok "Node-Standardversion bereits gesetzt – übersprungen"
else
  info "Installiere Node LTS"
  fnm install --lts
  fnm default lts-latest   # 'fnm install --lts' legt den Alias lts-latest an
  ok "Node LTS installiert und als Standard gesetzt"
fi
