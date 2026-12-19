#!/usr/bin/env bash
# Claude Code status line: model, context bar, 5h/7d rate limits with reset times.
# Claude Code pipes the session as JSON to stdin and runs the command with
# /bin/sh, so this has to be its own script for bash features to work.
# Needs jq.

input=$(cat)
IFS=$'\t' read -r ctx five week model reset wreset < <(
  jq -r '[
    (.context_window.used_percentage // "-"),
    (.rate_limits.five_hour.used_percentage // "-"),
    (.rate_limits.seven_day.used_percentage // "-"),
    (.model.display_name // "?"),
    (.rate_limits.five_hour.resets_at // "-"),
    (.rate_limits.seven_day.resets_at // "-")
  ] | map(tostring) | @tsv' <<< "$input"
)
# read strips trailing tabs, so the last field may carry junk: keep digits only.
wreset=${wreset//[^0-9.-]/}
[[ -n $wreset ]] || wreset="-"

R=$'\e[0m'
GREY=$'\e[90m'
sep=" ${GREY}│${R} "

# Colour for a percentage: green < 50, yellow 50–80, red > 80.
col() {
  if (( $1 > 80 )); then printf '\e[31m'
  elif (( $1 >= 50 )); then printf '\e[33m'
  else printf '\e[32m'
  fi
}

# Ten-segment bar for a percentage.
bar() {
  local filled=$(( ($1 * 10 + 50) / 100 )) b='' i
  (( filled > 10 )) && filled=10
  for (( i = 0; i < 10; i++ )); do
    if (( i < filled )); then b+="▰"; else b+="▱"; fi
  done
  printf '%s' "$b"
}

# Minutes until a unix timestamp, rounded up; empty if it has passed.
minutes_until() {
  local ts rem
  ts=$(printf '%.0f' "$1")
  rem=$(( (ts - $(date +%s) + 59) / 60 ))
  (( rem > 0 )) && printf '%s' "$rem"
}

out=$'\e[1;36m'"$model$R"

if [[ $ctx != "-" ]]; then
  p=$(printf '%.0f' "$ctx")
  out+="$sep${GREY}ctx$R $(col "$p")$(bar "$p") ${p}%$R"
fi

if [[ $five != "-" ]]; then
  p=$(printf '%.0f' "$five")
  rt=''
  if [[ $reset != "-" ]]; then
    rem=$(minutes_until "$reset")
    if [[ -n $rem ]]; then
      if (( rem >= 60 )); then rt=" in $((rem / 60))h$((rem % 60))m"; else rt=" in ${rem}m"; fi
    fi
  fi
  out+="$sep${GREY}5h$R $(col "$p")${p}%$R$rt"
fi

if [[ $week != "-" ]]; then
  p=$(printf '%.0f' "$week")
  wt=''
  if [[ $wreset != "-" ]]; then
    wr=$(minutes_until "$wreset")
    if [[ -n $wr ]]; then
      if (( wr >= 1440 )); then wt=" in $((wr / 1440))d$(((wr % 1440) / 60))h"
      elif (( wr >= 60 )); then wt=" in $((wr / 60))h$((wr % 60))m"
      else wt=" in ${wr}m"
      fi
    fi
  fi
  out+="$sep${GREY}7d$R $(col "$p")${p}%$R$wt"
fi

echo "$out"
