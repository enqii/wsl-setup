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
2. installs the Meslo Nerd Font and sets up Oh My Posh in the PowerShell 7 profile with the theme from `themes/`,
3. sets font, color scheme, cursor and transparency in Windows Terminal and makes the Ubuntu profile start in `~` (a backup of `settings.json` is kept next to it; on a fresh install, open Windows Terminal once and run the script again for the start directory),
4. installs WSL + Ubuntu (asks for a Linux user name and password; if a reboot is needed, restart and run it again) and restarts WSL once after a fresh install,
5. clones this repo to `~/repos/wsl-setup` inside Ubuntu and starts the Linux setup.

## Linux only (existing Ubuntu on WSL)

```bash
git clone https://github.com/enqii/wsl-setup ~/repos/wsl-setup && ~/repos/wsl-setup/setup.sh
```

Single modules: `./setup.sh node uv`

| Module | Contents |
|---|---|
| `base` | apt update/upgrade, curl, unzip, ca-certificates, git, build-essential, jq, shellcheck (for `tests/run.sh`) |
| `git` | GitHub CLI with sign-in (`gh auth login`) and `gh auth setup-git` for HTTPS pushes, git name/email (prompted; the GitHub noreply address is offered as default), `init.defaultBranch=main`, SSH key |
| `node` | fnm + Node LTS |
| `uv` | uv (Python) |
| `ohmyposh` | Oh My Posh with the `hunk` theme from `themes/` |
| `ai-cli` | Claude Code, Codex |
| `claude` | Claude Code status line: copies `claude/statusline.sh` to `~/.claude/statusline.sh` and points `statusLine` in `~/.claude/settings.json` to it (only that key is changed; backup next to it) |

Afterwards: open a new shell. If you skipped the GitHub sign-in, run `gh auth login` and then `./setup.sh git` again.

## Adding a module

Create a file `modules/NN-name.sh`; the number sets the order. Modules can use
`info`, `ok`, `warn`, `die`, `have` and `bashrc_block` from `lib/common.sh`.
Each step should check whether it is already done, so the module can run
repeatedly.

The Oh My Posh theme (`themes/hunk.omp.json`, upstream `hunk` with a space after the OS icon) is shared by both parts; edit it there.

New Windows programs go into the `$Packages` list at the top of `windows/setup.ps1`.

## Tests

```bash
bash tests/run.sh
```
