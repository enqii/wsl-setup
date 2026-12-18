# WSL-Setup – Design

Persönliches, wiederholbares Setup für Windows + Ubuntu unter WSL.

## Ziele

- Neuen Windows-Rechner mit einem Befehl in eine fertige Umgebung verwandeln: Windows-Tools, Terminal-Look, WSL/Ubuntu und darin die Dev-Umgebung.
- Linux-Teil auch einzeln in einer bestehenden Ubuntu-WSL-Instanz nutzbar.
- Beliebig oft ausführbar (idempotent): Vorhandenes wird übersprungen, nichts wird doppelt eingetragen.
- Leicht erweiterbar: neues Tool = neue Datei in `modules/`.

## Nicht-Ziele

- `.wslconfig` (RAM/CPU/Networking).
- Docker, zsh, Dotfiles-Repo, `/etc/wsl.conf` – können später als Module ergänzt werden.

## Struktur

```
README.md           # Einzeiler für Windows und Linux
windows/setup.ps1   # Windows-Einstieg (siehe unten)
setup.sh            # Linux-Einstieg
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

## Windows-Teil: `windows/setup.ps1`

Start auf einem neuen Rechner in einer **Admin**-PowerShell (Windows PowerShell 5.1 genügt):

```powershell
irm https://raw.githubusercontent.com/enqii/wsl-setup/main/windows/setup.ps1 | iex
```

- Muss unter Windows PowerShell 5.1 laufen (PowerShell 7 wird erst durch das Skript installiert).
- Ohne Admin-Rechte: Abbruch mit Hinweis.
- Idempotent wie der Linux-Teil; Schritte in dieser Reihenfolge:

1. **winget-Pakete** aus einer Liste am Skriptanfang, jeweils übersprungen wenn installiert:
   `Microsoft.PowerShell`, `Microsoft.VisualStudioCode`, `JanDeDobbeleer.OhMyPosh`, `Microsoft.WindowsTerminal`.
   Danach `PATH` der laufenden Sitzung neu laden.
2. **Nerd Font:** `oh-my-posh font install meslo`; übersprungen, wenn MesloLGL Nerd Font bereits installiert ist.
3. **Windows Terminal:** `settings.json` sichern (`settings.json.bak-<datum>`), dann in `profiles.defaults` setzen:
   `font.face = "MesloLGL Nerd Font"`, `font.weight = "semi-bold"`, `colorScheme = "Dimidium"`,
   `cursorShape = "vintage"`, `opacity = 22`, `useAcrylic = true`. Übrige Einstellungen bleiben unverändert,
   Standardprofil wird nicht angefasst. Existiert die Datei noch nicht, wird sie mit nur diesem Block angelegt.
   Bearbeitung per `pwsh` (verträgt Kommentare in der JSON-Datei).
4. **WSL + Ubuntu:** falls keine Distro `Ubuntu` existiert: `wsl --install -d Ubuntu` (fragt interaktiv nach Linux-Benutzer/Passwort).
   Meldet WSL, dass ein Neustart nötig ist: Hinweis „Neu starten und Skript erneut ausführen“, Abbruch.
5. **Linux-Setup anstoßen:** in Ubuntu `~/repos/wsl-setup` klonen (bzw. `git pull --ff-only`, falls vorhanden)
   von `https://github.com/enqii/wsl-setup` und `setup.sh` ausführen (interaktiv, wegen sudo-Passwort).

## Verteilung

- Öffentliches GitHub-Repo `enqii/wsl-setup`. Enthält keine Geheimnisse und keine E-Mail-Adresse; die git-Identität wird erst zur Laufzeit abgefragt.
- Linux-Teil einzeln: `git clone https://github.com/enqii/wsl-setup ~/repos/wsl-setup && ~/repos/wsl-setup/setup.sh`

## Fehlerbehandlung

- Netzwerk-/Installer-Fehler brechen das jeweilige Modul und damit den Lauf ab; ein erneuter Lauf setzt dank Idempotenz dort fort.
- Interaktive Schritte (git-Identität, SSH-Key-Passphrase) nur, wenn nötig; `gh auth login` wird nicht automatisch ausgeführt.

## Tests

- `shellcheck` über alle Skripte.
- Lauf auf dem bestehenden System: erwartet überwiegend „übersprungen“, keine doppelten bashrc-Einträge (zweiter Lauf ändert `~/.bashrc` nicht).
- Windows-Teil: Lauf auf dem bestehenden Rechner (erwartet: Pakete/Font übersprungen, `settings.json` unverändert bis auf identische Werte, Backup angelegt, Ubuntu vorhanden → nur Linux-Setup läuft).
- Optional: frische Instanz (`wsl --install -d Ubuntu --name wsl-setup-test`), kompletter Lauf, danach `wsl --unregister wsl-setup-test`.
