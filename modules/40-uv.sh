#!/usr/bin/env bash
# uv – Python package and project manager.

if have uv; then
  ok "uv already installed – skipped ($(uv --version))"
else
  info "Installing uv"
  # PATH: ~/.local/bin comes from ~/.profile, so leave shell files alone.
  curl -LsSf https://astral.sh/uv/install.sh | env UV_NO_MODIFY_PATH=1 sh
  ok "uv installed ($(uv --version))"
fi
