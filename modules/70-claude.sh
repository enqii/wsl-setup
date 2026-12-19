#!/usr/bin/env bash
# Claude Code: personal status line from this repo (claude/statusline.sh).
# The script is copied to ~/.claude/statusline.sh and only the "statusLine"
# key of settings.json is managed; all other settings are left alone.

settings_dir="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
settings="$settings_dir/settings.json"
script="$settings_dir/statusline.sh"
repo_script="$WSL_SETUP_DIR/claude/statusline.sh"

have jq || warn "jq is not installed – the status line needs it (run: ./setup.sh base)"

mkdir -p "$settings_dir"

# Claude Code runs the command with /bin/sh (dash on Ubuntu), so the bash
# code lives in its own script and the setting only points to it.
if cmp -s "$repo_script" "$script" && [[ -x $script ]]; then
  ok "Claude status line script up to date – skipped"
else
  info "Installing Claude status line script to $script"
  cp "$repo_script" "$script"
  chmod +x "$script"
fi

# python3 ships with Ubuntu, so merging does not depend on jq.
result="$(python3 -I - "$settings" "$script" <<'PY'
import json, os, shlex, shutil, sys
path, script = sys.argv[1], sys.argv[2]
wanted = {"type": "command", "command": shlex.quote(script)}
settings = {}
if os.path.exists(path):
    try:
        settings = json.load(open(path, encoding="utf-8"))
    except ValueError as e:
        print(f"invalid: {e}")
        sys.exit(0)
if settings.get("statusLine") == wanted:
    print("unchanged")
    sys.exit(0)
if os.path.exists(path):
    shutil.copy2(path, path + ".bak-wsl-setup")
settings["statusLine"] = wanted
tmp = path + ".tmp-wsl-setup"
with open(tmp, "w", encoding="utf-8") as f:
    json.dump(settings, f, indent=2, ensure_ascii=False)
    f.write("\n")
os.replace(tmp, path)
print("updated")
PY
)"

case $result in
  unchanged) ok "Claude status line setting up to date – skipped" ;;
  updated)   ok "Claude status line set in $settings (previous version: settings.json.bak-wsl-setup)" ;;
  *)         die "$settings is not valid JSON, nothing changed (${result#invalid: })" ;;
esac
