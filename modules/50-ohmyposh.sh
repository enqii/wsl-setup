#!/usr/bin/env bash
# Oh My Posh with the "hunk" theme from this repo (same as in PowerShell on Windows).

theme_dir="${XDG_CONFIG_HOME:-$HOME/.config}/oh-my-posh"
theme="$theme_dir/hunk.omp.json"

if have oh-my-posh; then
  ok "Oh My Posh already installed – skipped"
else
  info "Installing Oh My Posh"
  mkdir -p "$HOME/.local/bin"
  curl -fsSL https://ohmyposh.dev/install.sh | bash -s -- -d "$HOME/.local/bin"
fi

# The theme lives in this repo (hunk with a space after the OS icon, so wide
# Nerd Font icons are not clipped). Replace the installed copy if it differs.
repo_theme="$WSL_SETUP_DIR/themes/hunk.omp.json"
if cmp -s "$repo_theme" "$theme"; then
  ok "Theme hunk up to date – skipped"
else
  info "Installing theme hunk"
  mkdir -p "$theme_dir"
  cp "$repo_theme" "$theme"
fi

bashrc_file="${BASHRC:-$HOME/.bashrc}"
if ! bashrc_has_block ohmyposh && [[ -f $bashrc_file ]] && grep -qF 'oh-my-posh init' "$bashrc_file"; then
  warn "Oh My Posh is already set up in ~/.bashrc – skipped"
else
  # Ubuntu's ~/.profile sources ~/.bashrc *before* adding ~/.local/bin to PATH,
  # so make sure it is there; and stay quiet if oh-my-posh was removed.
  # shellcheck disable=SC2016
  bashrc_block ohmyposh 'case ":$PATH:" in
  *":$HOME/.local/bin:"*) ;;
  *) export PATH="$HOME/.local/bin:$PATH" ;;
esac
if command -v oh-my-posh >/dev/null 2>&1; then
  eval "$(oh-my-posh init bash --config "${XDG_CONFIG_HOME:-$HOME/.config}/oh-my-posh/hunk.omp.json")"
fi'
fi
