#!/usr/bin/env bash
# Basis-Pakete. apt ist selbst idempotent.

export DEBIAN_FRONTEND=noninteractive
info "apt update/upgrade (sudo-Passwort wird ggf. abgefragt)"
sudo apt-get update
sudo apt-get upgrade -y
sudo apt-get install -y curl unzip ca-certificates git build-essential
ok "Basis-Pakete installiert"
