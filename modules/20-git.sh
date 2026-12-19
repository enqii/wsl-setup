#!/usr/bin/env bash
# git-Konfiguration, GitHub CLI und SSH-Key.

if have gh; then
  ok "GitHub CLI bereits installiert – übersprungen"
else
  info "Installiere GitHub CLI (offizielles apt-Repo)"
  keyring=/etc/apt/keyrings/githubcli-archive-keyring.gpg
  sudo mkdir -p -m 755 /etc/apt/keyrings
  curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg | sudo tee "$keyring" >/dev/null
  sudo chmod go+r "$keyring"
  echo "deb [arch=$(dpkg --print-architecture) signed-by=$keyring] https://cli.github.com/packages stable main" \
    | sudo tee /etc/apt/sources.list.d/github-cli.list >/dev/null
  sudo apt-get update
  sudo apt-get install -y gh
fi

for key in user.name user.email; do
  if [[ -n "$(git config --global "$key" || true)" ]]; then
    ok "git $key bereits gesetzt – übersprungen"
  else
    read -rp "git $key: " value
    [[ -n $value ]] || die "git $key darf nicht leer sein"
    git config --global "$key" "$value"
  fi
done

if [[ "$(git config --global init.defaultBranch || true)" != main ]]; then
  git config --global init.defaultBranch main
  ok "git init.defaultBranch = main"
fi

if [[ -f $HOME/.ssh/id_ed25519 ]]; then
  ok "SSH-Key bereits vorhanden – übersprungen"
else
  info "Erzeuge SSH-Key (Passphrase wird abgefragt, leer lassen möglich)"
  mkdir -p "$HOME/.ssh" && chmod 700 "$HOME/.ssh"
  ssh-keygen -t ed25519 -C "$(git config --global user.email)" -f "$HOME/.ssh/id_ed25519"
  info "Öffentlicher Schlüssel (z. B. für GitHub):"
  cat "$HOME/.ssh/id_ed25519.pub" >&2
fi

if ! gh auth status >/dev/null 2>&1; then
  info "Danach bei GitHub anmelden: gh auth login"
fi
