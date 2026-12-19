#!/usr/bin/env bash
# GitHub CLI (sign-in, git credentials), git configuration and SSH key.

if have gh; then
  ok "GitHub CLI already installed – skipped"
else
  info "Installing GitHub CLI (official apt repository)"
  keyring=/etc/apt/keyrings/githubcli-archive-keyring.gpg
  sudo mkdir -p -m 755 /etc/apt/keyrings
  curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg | sudo tee "$keyring" >/dev/null
  sudo chmod go+r "$keyring"
  echo "deb [arch=$(dpkg --print-architecture) signed-by=$keyring] https://cli.github.com/packages stable main" \
    | sudo tee /etc/apt/sources.list.d/github-cli.list >/dev/null
  sudo apt-get update
  sudo apt-get install -y gh
fi

# Sign in before asking for the e-mail, so the GitHub noreply address can be
# offered (a private address makes GitHub reject pushes).
if gh auth status >/dev/null 2>&1; then
  ok "GitHub CLI already signed in – skipped"
else
  info "Signing in to GitHub (choose the browser or a token)"
  gh auth login --hostname github.com --git-protocol https \
    || warn "GitHub sign-in failed or was cancelled – run 'gh auth login' later"
fi

signed_in=false
gh auth status >/dev/null 2>&1 && signed_in=true

# Let git use gh for HTTPS pushes to GitHub.
if [[ $signed_in == true ]]; then
  if git config --global --get-all credential.https://github.com.helper 2>/dev/null | grep -qF 'auth git-credential'; then
    ok "git already uses gh for GitHub credentials – skipped"
  else
    gh auth setup-git --hostname github.com
    ok "git uses gh for GitHub credentials"
  fi
fi

noreply=""
if [[ $signed_in == true ]]; then
  # shellcheck disable=SC2016  # jq string interpolation, not shell
  noreply="$(gh api user --jq '"\(.id)+\(.login)@users.noreply.github.com"' 2>/dev/null || true)"
fi

for key in user.name user.email; do
  current="$(git config --global "$key" || true)"
  if [[ -n $current ]]; then
    ok "git $key already set – skipped"
    if [[ $key == user.email && $current != *@users.noreply.github.com ]]; then
      warn "git user.email is not a GitHub noreply address; GitHub may reject pushes if your e-mail is private."
      [[ -n $noreply ]] && warn "To use it: git config --global user.email $noreply"
    fi
    continue
  fi
  default=""
  [[ $key == user.email ]] && default="$noreply"
  if [[ -n $default ]]; then
    read -rp "git $key [$default]: " value
    value="${value:-$default}"
  else
    read -rp "git $key: " value
  fi
  [[ -n $value ]] || die "git $key must not be empty"
  git config --global "$key" "$value"
done

if [[ "$(git config --global init.defaultBranch || true)" != main ]]; then
  git config --global init.defaultBranch main
  ok "git init.defaultBranch = main"
fi

if [[ -f $HOME/.ssh/id_ed25519 ]]; then
  ok "SSH key already exists – skipped"
else
  info "Generating SSH key (you will be asked for a passphrase; leaving it empty is fine)"
  mkdir -p "$HOME/.ssh" && chmod 700 "$HOME/.ssh"
  ssh-keygen -t ed25519 -C "$(git config --global user.email)" -f "$HOME/.ssh/id_ed25519"
  info "Public key (e.g. for GitHub):"
  cat "$HOME/.ssh/id_ed25519.pub" >&2
fi

if [[ $signed_in != true ]]; then
  info "Not signed in to GitHub yet: run 'gh auth login', then './setup.sh git' again"
fi
