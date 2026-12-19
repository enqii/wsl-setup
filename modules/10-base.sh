#!/usr/bin/env bash
# Basis-Pakete. apt ist selbst idempotent.

# DEBIAN_FRONTEND direkt an sudo übergeben: sudo entfernt exportierte Variablen.
apt() { sudo DEBIAN_FRONTEND=noninteractive apt-get "$@"; }
info "apt update/upgrade (sudo-Passwort wird ggf. abgefragt)"
apt update
apt upgrade -y
apt install -y curl unzip ca-certificates git build-essential
ok "Basis-Pakete installiert"
