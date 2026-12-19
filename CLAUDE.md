# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

Personal, idempotent setup for Windows + Ubuntu on WSL. Two independent entry points share the assets in `themes/` and `claude/`:
`windows/setup.ps1` (Windows side, ends by cloning this repo inside Ubuntu and running `setup.sh`) and `setup.sh` (Linux side).

## Commands

```bash
NO_COLOR=1 WSLENV=NO_COLOR bash tests/run.sh   # everything: bash tests, Windows tests via pwsh.exe, shellcheck
bash tests/test_modules.sh                     # one test file (each file runs all its test_* functions)
shellcheck -x setup.sh lib/*.sh modules/*.sh claude/*.sh tests/*.sh
pwsh.exe -NoProfile -ExecutionPolicy Bypass -File "$(wslpath -w tests/windows/Test-Setup.ps1)"
./setup.sh node uv                             # run selected modules for real (name = file name without NN- and .sh)
```

`tests/run.sh` skips the Windows tests if `pwsh.exe` is missing and shellcheck if it is not installed (with a warning); both must pass before committing. `NO_COLOR` keeps pwsh output readable.

## Linux side

- `setup.sh` runs `modules/NN-name.sh` in file-name order, each in its own `bash -c` subshell with `set -euo pipefail` and `lib/common.sh` sourced. `WSL_SETUP_DIR` (repo root) is exported for modules that need repo files. The first failing module stops the run.
- Every module must be safe to run repeatedly: check first, print `ok "… – skipped"`, otherwise act. Tests assert on the word `skipped`.
- `~/.bashrc` is only changed through `bashrc_block <name> <content>`, which writes/replaces a block between `# >>> wsl-setup:<name> >>>` and `# <<< wsl-setup:<name> <<<`, leaves the file byte-identical if nothing changed, and aborts (without touching the file) if a start marker has no end marker.
- If the user already configured a tool outside a managed block (e.g. an unmarked `fnm env` or `oh-my-posh init` line), modules skip with `warn` instead of adding a second init. Existing user choices (e.g. an fnm default Node version) are not overridden.
- `have` deliberately ignores commands under `/mnt/*`, so Windows programs on the interop PATH do not count as installed in Linux.
- Ubuntu's `~/.profile` sources `~/.bashrc` *before* adding `~/.local/bin` to `PATH`; bashrc blocks that call tools from `~/.local/bin` must add it themselves.
- `sudo` strips exported variables: pass them inline (`sudo DEBIAN_FRONTEND=noninteractive apt-get …`). Installers that prompt need their non-interactive switch (e.g. `CODEX_NON_INTERACTIVE=1`).

Test hooks: `BASHRC` overrides the bashrc path, `WSL_SETUP_MODULES_DIR` the modules dir. `tests/test_modules.sh` runs a module via `run_module <file> '<stub code>'`, where shell functions stub `have`, `curl`, `sudo`, `fnm` etc.; `curl` calls are logged to `$CALLS`.

## Windows side (`windows/setup.ps1`)

- Runs as `irm …/main/windows/setup.ps1 | iex` from an elevated **Windows PowerShell 5.1**: keep it one self-contained file, pure ASCII (5.1 reads BOM-less UTF-8 as ANSI; a test enforces this), and never rely on `$PSScriptRoot`.
- Everything lives in functions; `Invoke-Main` runs unless `$env:WSL_SETUP_NO_MAIN -eq '1'`, which the tests set before dot-sourcing.
- Call native programs whose stderr may be non-empty through `Invoke-Quiet` (under 5.1 with `ErrorActionPreference=Stop`, stderr from a redirected native command throws).
- Windows Terminal `settings.json` is edited by the `$TerminalMerge` scriptblock, which always runs under PowerShell 7 (`pwsh -Command $TerminalMerge -args …` from 5.1) because 5.1's `ConvertFrom-Json` cannot handle comments or `-AsHashtable`.
- The PowerShell 7 profile is changed only via `Set-ProfileBlock` (same marker scheme as `bashrc_block`).
- Programs to install via winget are listed in `$Packages`; `Command` detects installs made outside winget (e.g. Microsoft Store).
- Tests (`tests/windows/Test-Setup.ps1`) stub `wsl.exe` with a PowerShell function and also exercise key paths under `powershell.exe` (5.1).

## Shared assets

- `themes/hunk.omp.json`: upstream Oh My Posh `hunk` with a space after `{{.Icon}}` (wide Nerd Font icons were clipped). Linux copies it from the repo; Windows **downloads it from GitHub `main`**, so Windows only sees changes after they are pushed.
- `claude/statusline.sh`: Claude Code status line (bash, needs `jq` at runtime). `modules/70-claude.sh` copies it to `~/.claude/statusline.sh` and sets only the `statusLine` key in `~/.claude/settings.json` to that path. Claude Code runs the command with `/bin/sh` (dash), so bash code must stay in the script, never inline in the setting.

## Repo conventions

- The repo is public: no secrets or e-mail addresses.
- Scripts, output, comments and README are English; the design docs in `docs/superpowers/` are German and historical.
- SSH push to GitHub is not set up on this machine; push over HTTPS with the gh login:
  `git -c credential.helper= -c credential.helper='!gh auth git-credential' push origin main`
