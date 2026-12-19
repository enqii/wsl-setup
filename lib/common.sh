#!/usr/bin/env bash
# Shared helpers for setup.sh and the modules.

if [[ -t 2 ]]; then
  _c_blue=$'\e[1;34m' _c_green=$'\e[1;32m' _c_yellow=$'\e[1;33m' _c_red=$'\e[1;31m' _c_off=$'\e[0m'
else
  _c_blue='' _c_green='' _c_yellow='' _c_red='' _c_off=''
fi

info() { printf '%s==>%s %s\n' "$_c_blue" "$_c_off" "$*" >&2; }
ok()   { printf '%s✓%s %s\n' "$_c_green" "$_c_off" "$*" >&2; }
warn() { printf '%s!%s %s\n' "$_c_yellow" "$_c_off" "$*" >&2; }
die()  { printf '%s✗%s %s\n' "$_c_red" "$_c_off" "$*" >&2; exit 1; }

# have <cmd> – exit 0 if the command is on the Linux PATH. Windows programs
# under /mnt/* (WSL interop) do not count; otherwise e.g. a claude installed
# via npm on Windows would prevent the Linux install.
have() {
  local p
  p="$(command -v "$1" 2>/dev/null)" || return 1
  [[ $p != /mnt/* ]]
}

_bashrc() { printf '%s' "${BASHRC:-$HOME/.bashrc}"; }

# bashrc_has_block <name> – exit 0 if the marked block exists.
bashrc_has_block() {
  local file
  file="$(_bashrc)"
  [[ -f $file ]] && grep -qxF "# >>> wsl-setup:$1 >>>" "$file"
}

# bashrc_block <name> <content> – writes or replaces the marked block.
# The content is written literally. If an identical block already exists,
# the file is left untouched.
bashrc_block() {
  local name="$1" content="$2" file start end tmp
  file="$(_bashrc)"
  start="# >>> wsl-setup:$name >>>"
  end="# <<< wsl-setup:$name <<<"
  touch "$file"

  if grep -qxF "$start" "$file" && ! awk -v s="$start" -v e="$end" '$0==s{p=1} p&&$0==e{f=1} END{exit !f}' "$file"; then
    die "$file: marker '$start' without '$end' – please fix by hand, nothing changed."
  fi

  local wanted
  wanted="$(printf '%s\n%s\n%s' "$start" "$content" "$end")"
  if [[ "$(awk -v s="$start" -v e="$end" '$0==s{p=1} p{print} $0==e{p=0}' "$file")" == "$wanted" ]]; then
    return 0
  fi

  tmp="$(mktemp)"
  awk -v s="$start" -v e="$end" '$0==s{skip=1; next} skip&&$0==e{skip=0; next} !skip{print}' "$file" > "$tmp"
  # Strip trailing blank lines, then append the block after one blank line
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
