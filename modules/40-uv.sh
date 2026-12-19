#!/usr/bin/env bash
# uv – Python-Paket- und Projektmanager.

if have uv; then
  ok "uv bereits installiert – übersprungen ($(uv --version))"
else
  info "Installiere uv"
  # PATH: ~/.local/bin kommt über ~/.profile, daher keine Shell-Dateien anfassen.
  curl -LsSf https://astral.sh/uv/install.sh | env UV_NO_MODIFY_PATH=1 sh
  ok "uv installiert ($(uv --version))"
fi
