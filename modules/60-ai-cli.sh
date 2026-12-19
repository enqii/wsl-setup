#!/usr/bin/env bash
# AI CLIs: Claude Code and Codex, each via its native installer.

if have claude; then
  ok "Claude Code already installed – skipped"
else
  info "Installing Claude Code"
  curl -fsSL https://claude.ai/install.sh | bash
  ok "Claude Code installed"
fi

if have codex; then
  ok "Codex already installed – skipped"
else
  info "Installing Codex"
  # CODEX_NON_INTERACTIVE skips the installer's prompts ("Start Codex now?").
  curl -fsSL https://chatgpt.com/codex/install.sh | CODEX_NON_INTERACTIVE=1 sh
  ok "Codex installed"
fi
