#!/usr/bin/env bash
# Claude Code: personal status line from this repo (claude/statusline.json).
# Only the "statusLine" key is managed; all other settings are left alone.

settings_dir="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
settings="$settings_dir/settings.json"
statusline="$WSL_SETUP_DIR/claude/statusline.json"

have jq || warn "jq is not installed – the status line needs it (run: ./setup.sh base)"

mkdir -p "$settings_dir"
# python3 ships with Ubuntu, so merging does not depend on jq.
result="$(python3 -I - "$settings" "$statusline" <<'PY'
import json, os, shutil, sys
path, source = sys.argv[1], sys.argv[2]
wanted = json.load(open(source, encoding="utf-8"))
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
  unchanged) ok "Claude status line up to date – skipped" ;;
  updated)   ok "Claude status line set in $settings (previous version: settings.json.bak-wsl-setup)" ;;
  *)         die "$settings is not valid JSON, nothing changed (${result#invalid: })" ;;
esac
