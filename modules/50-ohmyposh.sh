#!/usr/bin/env bash
# Oh My Posh mit dem Theme "hunk" (wie im Windows Terminal).

theme_dir="${XDG_CONFIG_HOME:-$HOME/.config}/oh-my-posh"
theme="$theme_dir/hunk.omp.json"

if have oh-my-posh; then
  ok "Oh My Posh bereits installiert – übersprungen"
else
  info "Installiere Oh My Posh"
  mkdir -p "$HOME/.local/bin"
  curl -fsSL https://ohmyposh.dev/install.sh | bash -s -- -d "$HOME/.local/bin"
fi

if [[ -f $theme ]]; then
  ok "Theme hunk bereits vorhanden – übersprungen"
else
  info "Lade Theme hunk"
  mkdir -p "$theme_dir"
  curl -fsSL -o "$theme" https://raw.githubusercontent.com/JanDeDobbeleer/oh-my-posh/main/themes/hunk.omp.json
fi

# shellcheck disable=SC2016
bashrc_block ohmyposh 'eval "$(oh-my-posh init bash --config "${XDG_CONFIG_HOME:-$HOME/.config}/oh-my-posh/hunk.omp.json")"'
