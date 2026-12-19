# wsl-setup

Personal, repeatable setup for Windows + Ubuntu on WSL. Both parts can be run
any number of times: anything already in place is skipped.

## New machine (Windows)

In a PowerShell opened with **Run as administrator**:

```powershell
irm https://raw.githubusercontent.com/enqii/wsl-setup/main/windows/setup.ps1 | iex
```

The script

1. installs via winget: PowerShell 7, VS Code, Oh My Posh, Windows Terminal,
2. installs the Meslo Nerd Font,
3. sets font, color scheme, cursor and transparency in Windows Terminal (a backup of `settings.json` is kept next to it),
4. installs WSL + Ubuntu (asks for a Linux user name and password; if a reboot is needed, restart and run it again) and restarts WSL once after a fresh install,
5. clones this repo to `~/repos/wsl-setup` inside Ubuntu and starts the Linux setup.

## Linux only (existing Ubuntu on WSL)

```bash
git clone https://github.com/enqii/wsl-setup ~/repos/wsl-setup && ~/repos/wsl-setup/setup.sh
```

Single modules: `./setup.sh node uv`

| Module | Contents |
|---|---|
| `base` | apt update/upgrade, curl, unzip, ca-certificates, git, build-essential |
| `git` | GitHub CLI, git name/email (prompted), `init.defaultBranch=main`, SSH key |
| `node` | fnm + Node LTS |
| `uv` | uv (Python) |
| `ohmyposh` | Oh My Posh with the `hunk` theme |
| `ai-cli` | Claude Code, Codex |

Afterwards: open a new shell and run `gh auth login` once.

## Adding a module

Create a file `modules/NN-name.sh`; the number sets the order. Modules can use
`info`, `ok`, `warn`, `die`, `have` and `bashrc_block` from `lib/common.sh`.
Each step should check whether it is already done, so the module can run
repeatedly.

New Windows programs go into the `$Packages` list at the top of `windows/setup.ps1`.

## Tests

```bash
bash tests/run.sh
```
