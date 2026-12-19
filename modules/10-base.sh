#!/usr/bin/env bash
# Base packages. apt is idempotent on its own.

# Pass DEBIAN_FRONTEND to sudo directly: sudo strips exported variables.
apt() { sudo DEBIAN_FRONTEND=noninteractive apt-get "$@"; }
info "apt update/upgrade (you may be asked for your sudo password)"
apt update
apt upgrade -y
apt install -y curl unzip ca-certificates git build-essential jq shellcheck
ok "Base packages installed"
