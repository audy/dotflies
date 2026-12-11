#!/usr/bin/env bash
# Track coding agents (Claude Code) running in tmux panes.
#
# A pane's @claude_attention is one of:
#   working  the agent is busy
#   unread   the agent is waiting on me and I haven't looked at it
#   seen     the agent is waiting on me and I've looked at it
#
# Usage:
#   tmux-agent.sh setup                       define icons, hooks and window naming (from ~/.tmux.conf)
#   tmux-agent.sh mark working|waiting|clear  mark $TMUX_PANE (from Claude Code hooks)
#   tmux-agent.sh next                        jump to the next session with an agent waiting on me
set -euo pipefail

usage() {
  sed -n '9,12p' "$0" >&2
  exit 1
}

# Format that is non-empty when any pane in scope $1 is in state $2. The scope
# wraps PANE so it covers one pane (PANE), a window (#{P:PANE}) or a session
# (#{W:#{P:PANE}}).
any() {
  local test="#{?#{==:#{@claude_attention},$2},1,}"
  echo "${1//PANE/$test}"
}

# Icon for the most urgent state in scope $1
icon() {
  echo "#{?$(any "$1" unread),● ,#{?$(any "$1" seen),○ ,#{?$(any "$1" working),#[blink]◐#[noblink] ,}}}"
}

setup() {
  # use as #{E:@agent_pane_icon} etc. in formats
  tmux set -g @agent_pane_icon "$(icon 'PANE')"
  tmux set -g @agent_window_icon "$(icon '#{P:PANE}')"
  tmux set -g @agent_session_icon "$(icon '#{W:#{P:PANE}}')"

  # looking at an unread pane marks it seen
  local mark_seen="if -F '#{==:#{@claude_attention},unread}' 'set -p @claude_attention seen'"
  local hook
  for hook in after-select-pane after-select-window session-window-changed client-session-changed client-attached; do
    tmux set-hook -g "$hook" "$mark_seen"
  done

  # Claude Code's process name is its version (e.g. 2.1.280); name those windows "claude"
  tmux set -g automatic-rename-format \
    '#{?pane_in_mode,[tmux],#{?#{m/r:^[0-9]+\.[0-9]+\.[0-9]+$,#{pane_current_command}},claude,#{pane_current_command}}}#{?pane_dead,[dead],}'
}

mark() {
  [ -n "${TMUX_PANE:-}" ] || exit 0
  case "${1:-}" in
    working) tmux set -p -t "$TMUX_PANE" @claude_attention working ;;
    waiting)
      local visible
      visible=$(tmux display -p -t "$TMUX_PANE" '#{&&:#{pane_active},#{&&:#{window_active},#{session_attached}}}')
      if [ "$visible" = 1 ]; then
        tmux set -p -t "$TMUX_PANE" @claude_attention seen
      else
        tmux set -p -t "$TMUX_PANE" @claude_attention unread
      fi
      ;;
    clear) tmux set -p -u -t "$TMUX_PANE" @claude_attention ;;
    *) usage ;;
  esac
}

# First waiting pane in the next session after the current one, by name, wrapping around.
next() {
  local current waiting target
  current=$(tmux display -p '#{client_session}')
  waiting=$(tmux list-panes -a -F '#{session_name}	#{pane_id}	#{@claude_attention}' \
    | awk -F'\t' '$3 == "unread" || $3 == "seen"' | LC_ALL=C sort -t$'\t' -k1,1 -s)

  if [ -z "$waiting" ]; then
    tmux display-message "No agent is waiting"
    return
  fi

  target=$(LC_ALL=C awk -F'\t' -v cur="$current" '$1 > cur { print $2; exit }' <<<"$waiting")
  [ -n "$target" ] || target=$(head -1 <<<"$waiting" | cut -f2)

  tmux switch-client -t "$target"
  tmux select-window -t "$target"
  tmux select-pane -t "$target"
}

case "${1:-}" in
  setup) setup ;;
  mark) mark "${2:-}" ;;
  next) next ;;
  *) usage ;;
esac
