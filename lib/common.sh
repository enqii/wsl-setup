#!/usr/bin/env bash
# Gemeinsame Hilfsfunktionen für setup.sh und die Module.

if [[ -t 2 ]]; then
  _c_blue=$'\e[1;34m' _c_green=$'\e[1;32m' _c_yellow=$'\e[1;33m' _c_red=$'\e[1;31m' _c_off=$'\e[0m'
else
  _c_blue='' _c_green='' _c_yellow='' _c_red='' _c_off=''
fi

info() { printf '%s==>%s %s\n' "$_c_blue" "$_c_off" "$*" >&2; }
ok()   { printf '%s✓%s %s\n' "$_c_green" "$_c_off" "$*" >&2; }
warn() { printf '%s!%s %s\n' "$_c_yellow" "$_c_off" "$*" >&2; }
die()  { printf '%s✗%s %s\n' "$_c_red" "$_c_off" "$*" >&2; exit 1; }

have() { command -v "$1" >/dev/null 2>&1; }

_bashrc() { printf '%s' "${BASHRC:-$HOME/.bashrc}"; }

# bashrc_has_block <name> – Exit 0, wenn der markierte Block existiert.
bashrc_has_block() {
  local file
  file="$(_bashrc)"
  [[ -f $file ]] && grep -qxF "# >>> wsl-setup:$1 >>>" "$file"
}

# bashrc_block <name> <inhalt> – schreibt oder ersetzt den markierten Block.
# Der Inhalt wird wörtlich übernommen. Ist der Block schon identisch vorhanden,
# bleibt die Datei unverändert.
bashrc_block() {
  local name="$1" content="$2" file start end tmp
  file="$(_bashrc)"
  start="# >>> wsl-setup:$name >>>"
  end="# <<< wsl-setup:$name <<<"
  touch "$file"

  local wanted
  wanted="$(printf '%s\n%s\n%s' "$start" "$content" "$end")"
  if [[ "$(awk -v s="$start" -v e="$end" '$0==s{p=1} p{print} $0==e{p=0}' "$file")" == "$wanted" ]]; then
    return 0
  fi

  tmp="$(mktemp)"
  awk -v s="$start" -v e="$end" '$0==s{skip=1; next} skip&&$0==e{skip=0; next} !skip{print}' "$file" > "$tmp"
  # Leerzeilen am Dateiende entfernen, dann Block mit einer Leerzeile Abstand anhängen
  sed -i -e ':a' -e '/^\n*$/{$d;N;ba' -e '}' "$tmp"
  {
    [[ -s $tmp ]] && printf '\n'
    printf '%s\n' "$wanted"
  } >> "$tmp"
  cat "$tmp" > "$file"
  rm -f "$tmp"
}

case ":$PATH:" in
  *":$HOME/.local/bin:"*) ;;
  *) export PATH="$HOME/.local/bin:$PATH" ;;
esac
