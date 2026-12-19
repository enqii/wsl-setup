#!/usr/bin/env bash
# KI-CLIs: Claude Code und Codex, jeweils über den nativen Installer.

if have claude; then
  ok "Claude Code bereits installiert – übersprungen"
else
  info "Installiere Claude Code"
  curl -fsSL https://claude.ai/install.sh | bash
  ok "Claude Code installiert"
fi

if have codex; then
  ok "Codex bereits installiert – übersprungen"
else
  info "Installiere Codex"
  curl -fsSL https://chatgpt.com/codex/install.sh | sh
  ok "Codex installiert"
fi
