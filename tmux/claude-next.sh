#!/usr/bin/env bash
# Jump to the next window whose Claude session wants you, in any session: a permission prompt
# (blocked) first, then a finished turn (ready). Searches forward from the current window: the
# rest of this session, then the other sessions, then this session's earlier windows.
# Bound to prefix+a. States come from ~/.config/claude/hooks/tmux-claude-flag.sh.
IFS=$'\t' read -r cur_s cur < <(tmux display -p '#{session_name}	#{window_index}')
rows=$(tmux list-windows -a -F '#{session_name}	#{window_index}	#{@claude_state}')
ordered=$(awk -F'\t' -v s="$cur_s" -v c="$cur" '
  $1 == s && $2 > c { print; next }
  $1 == s { before = before $0 "\n"; next }
  { others = others $0 "\n" }
  END { printf "%s%s", others, before }' <<<"$rows")
for want in blocked ready; do
  target=$(awk -F'\t' -v w="$want" -v s="$cur_s" -v c="$cur" \
    '$3 == w && !($1 == s && $2 == c) { print $1 ":" $2; exit }' <<<"$ordered")
  if [ -n "$target" ]; then
    tmux switch-client -t "=$target"
    exit 0
  fi
done
tmux display-message "No window is waiting on you"
