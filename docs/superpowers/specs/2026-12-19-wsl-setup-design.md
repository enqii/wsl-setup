# WSL-Setup – Design

Persönliches, wiederholbares Dev-Setup für Ubuntu unter WSL.

## Ziele

- Frische Ubuntu-WSL-Instanz mit einem Befehl in eine fertige Dev-Umgebung verwandeln.
- Beliebig oft ausführbar (idempotent): Vorhandenes wird übersprungen, nichts wird doppelt eingetragen.
- Leicht erweiterbar: neues Tool = neue Datei in `modules/`.

## Nicht-Ziele

- Windows-seitige Einrichtung (WSL-Installation, `.wslconfig`, Nerd Font im Windows Terminal).
- Docker, zsh, Dotfiles-Repo, `/etc/wsl.conf` – können später als Module ergänzt werden.

## Struktur

```
setup.sh            # Einstieg
lib/common.sh       # Logging, Checks, bashrc-Block-Verwaltung
modules/
  10-base.sh
  20-git.sh
  30-node.sh
  40-uv.sh
  50-ohmyposh.sh
  60-ai-cli.sh
```

## Verhalten von `setup.sh`

- Läuft als normaler User. Abbruch, wenn als root gestartet; `sudo` wird intern nur für apt genutzt.
- `./setup.sh` → alle Module in Dateinamen-Reihenfolge.
- `./setup.sh node uv` → nur Module, deren Name (ohne Nummernpräfix und `.sh`) passt. Unbekannter Name → Fehler mit Liste der verfügbaren Module.
- `set -euo pipefail`; bei Fehler Meldung, welches Modul fehlgeschlagen ist, und Abbruch.
- Jedes Modul wird in einer Subshell ausgeführt und definiert keine globalen Seiteneffekte außer seinen Installationen.

## `lib/common.sh`

- `info`, `ok`, `warn`, `die` – farbige Ausgabe.
- `have <cmd>` – prüft, ob ein Befehl verfügbar ist.
- `bashrc_block <name> <inhalt>` – schreibt/ersetzt in `~/.bashrc` einen Block zwischen
  `# >>> wsl-setup:<name> >>>` und `# <<< wsl-setup:<name> <<<`.
- Stellt sicher, dass `~/.local/bin` im `PATH` des laufenden Skripts ist.

## Module

| Modul | Inhalt | Übersprungen wenn |
|---|---|---|
| `10-base` | `apt update`, `apt upgrade -y`, `apt install -y curl unzip ca-certificates git build-essential` | – (apt ist selbst idempotent) |
| `20-git` | gh über offizielles GitHub-apt-Repo (Schlüssel per curl); `user.name`/`user.email` abfragen, falls nicht gesetzt; `init.defaultBranch=main`; ed25519-SSH-Key erzeugen, falls `~/.ssh/id_ed25519` fehlt; Hinweis auf `gh auth login` | gh vorhanden / Werte gesetzt / Key vorhanden |
| `30-node` | fnm via offiziellem Installer (`--skip-shell`), bashrc-Block mit `fnm env --use-on-cd`, `fnm install --lts`, `fnm default lts-latest` | fnm vorhanden; LTS bereits installiert |
| `40-uv` | uv via offiziellem Installer (`https://astral.sh/uv/install.sh`) | uv vorhanden |
| `50-ohmyposh` | Oh My Posh nach `~/.local/bin` (offizieller Installer); Theme `hunk` einmalig nach `~/.config/oh-my-posh/hunk.omp.json`; bashrc-Block mit `oh-my-posh init bash --config …` | Binary / Theme-Datei vorhanden |
| `60-ai-cli` | Claude Code via `https://claude.ai/install.sh`; Codex via `https://chatgpt.com/codex/install.sh` (natives Binary, unabhängig von Node) | `claude` / `codex` vorhanden |

## Fehlerbehandlung

- Netzwerk-/Installer-Fehler brechen das jeweilige Modul und damit den Lauf ab; ein erneuter Lauf setzt dank Idempotenz dort fort.
- Interaktive Schritte (git-Identität, SSH-Key-Passphrase) nur, wenn nötig; `gh auth login` wird nicht automatisch ausgeführt.

## Tests

- `shellcheck` über alle Skripte.
- Lauf auf dem bestehenden System: erwartet überwiegend „übersprungen“, keine doppelten bashrc-Einträge (zweiter Lauf ändert `~/.bashrc` nicht).
- Optional: frische Instanz (`wsl --install -d Ubuntu --name wsl-setup-test`), kompletter Lauf, danach `wsl --unregister wsl-setup-test`.
