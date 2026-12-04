#!/usr/bin/env bash
# Preview for prefix+C-d: the window's build-queue picture (its jobs, their place in line, what is
# ahead of them, a running build's last log lines), then the window's last lines.
# Usage: claude-window-preview.sh <session:window | job:<id>:<session:window>>
set -uo pipefail
export LC_ALL=${LC_ALL:-en_US.UTF-8}
target=${1:?session:window}

# A job row: show the job's label and the tail of its log.
if [[ $target == job:* ]]; then
  id=${target#job:}; id=${id%%:*}
  pueue status --json 2>/dev/null | jq -r --arg id "$id" '.tasks[$id] | "\u001b[1m#\(.id) \(.group) · \(.status | keys[0])\u001b[0m\n\(.label // .command)\n\(.path)\n"'
  pueue log "$id" --lines 40 2>/dev/null | tail -40
  exit 0
fi
dir=$(tmux display -p -t "$target" '#{?@claude_worktree,#{@claude_worktree},#{pane_current_path}}')

pueue status --json 2>/dev/null | "$(dirname "$0")/claude-window-queue.py" "$dir" || echo "Queue: pueue unavailable"

printf '\n\033[1mWindow\033[0m\n'
tmux capture-pane -ep -t "$target" | grep -v '^\s*$' | tail -30
