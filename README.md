# wsl-setup

Persönliches, wiederholbares Setup für Windows + Ubuntu unter WSL. Beide Teile
können beliebig oft laufen: Was schon da ist, wird übersprungen.

## Neuer Rechner (Windows)

In einer PowerShell, die **als Administrator** läuft:

```powershell
irm https://raw.githubusercontent.com/enqii/wsl-setup/main/windows/setup.ps1 | iex
```

Das Skript

1. installiert per winget: PowerShell 7, VS Code, Oh My Posh, Windows Terminal,
2. installiert die Meslo Nerd Font,
3. setzt im Windows Terminal Schrift, Farbschema, Cursor und Transparenz (Backup der `settings.json` daneben),
4. installiert WSL + Ubuntu (fragt nach Linux-Benutzer und Passwort; ggf. Neustart, dann erneut starten),
5. klont dieses Repo in Ubuntu nach `~/repos/wsl-setup` und startet das Linux-Setup.

## Nur Linux (bestehendes Ubuntu in WSL)

```bash
git clone https://github.com/enqii/wsl-setup ~/repos/wsl-setup && ~/repos/wsl-setup/setup.sh
```

Einzelne Module: `./setup.sh node uv`

| Modul | Inhalt |
|---|---|
| `base` | apt update/upgrade, curl, unzip, ca-certificates, git, build-essential |
| `git` | GitHub CLI, git-Name/-E-Mail (Abfrage), `init.defaultBranch=main`, SSH-Key |
| `node` | fnm + Node LTS |
| `uv` | uv (Python) |
| `ohmyposh` | Oh My Posh mit Theme `hunk` |
| `ai-cli` | Claude Code, Codex |

Danach: neue Shell öffnen und einmalig `gh auth login`.

## Neues Modul hinzufügen

Eine Datei `modules/NN-name.sh` anlegen; die Nummer bestimmt die Reihenfolge.
Im Modul stehen `info`, `ok`, `warn`, `die`, `have` und `bashrc_block` aus
`lib/common.sh` zur Verfügung. Jeder Schritt sollte prüfen, ob er schon
erledigt ist, damit das Modul mehrfach laufen kann.

Neue Windows-Programme kommen in die Liste `$Packages` oben in `windows/setup.ps1`.

## Tests

```bash
bash tests/run.sh
```
