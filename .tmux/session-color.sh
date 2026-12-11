#!/usr/bin/env bash
# Give a tmux session a random status bar color, preferring colors no other session uses.
# Usage: session-color.sh <session>   (or no args to color every uncolored or hex-colored session)
set -euo pipefail

# tmux theme colours, so chips swap with light/dark (set in ~/.tmux.conf)
palette=(themered themeyellow themegreen themeblue themecyan thememagenta)

color_session() {
  local session="$1"
  local used candidates=()
  used=$(tmux list-sessions -F '#{@session_color}')
  for c in "${palette[@]}"; do
    grep -qx "$c" <<<"$used" || candidates+=("$c")
  done
  [ ${#candidates[@]} -eq 0 ] && candidates=("${palette[@]}")
  local color=${candidates[RANDOM % ${#candidates[@]}]}
  tmux set-option -t "$session" @session_color "$color"
  tmux set-option -t "$session" status-style "bg=$color,fg=themewhite"
}

if [ $# -gt 0 ]; then
  color_session "$1"
else
  tmux list-sessions -F '#{session_id} #{@session_color}' | while read -r id color; do
    if [ -z "$color" ] || [[ "$color" == "#"* ]]; then color_session "$id"; fi
  done
fi
