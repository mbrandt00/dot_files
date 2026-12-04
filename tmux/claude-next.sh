#!/usr/bin/env bash
# Jump to the next window whose Claude session wants you: a permission prompt (blocked) first,
# then a finished turn (ready), searching forward from the current window and wrapping.
# Bound to prefix+a. States come from ~/.config/claude/hooks/tmux-claude-flag.sh.
cur=$(tmux display -p '#{window_index}')
windows=$(tmux list-windows -F '#{window_index} #{@claude_state}' | sort -n)
ordered=$( { awk -v c="$cur" '$1 > c' <<<"$windows"; awk -v c="$cur" '$1 <= c' <<<"$windows"; } )
for want in blocked ready; do
  target=$(awk -v w="$want" -v c="$cur" '$2 == w && $1 != c { print $1; exit }' <<<"$ordered")
  if [ -n "$target" ]; then
    tmux select-window -t ":$target"
    exit 0
  fi
done
tmux display-message "No window is waiting on you"
