#!/bin/sh
# Give each session a second row of tabs (status 3) from 6 windows, one row (status 2) otherwise.
tmux list-sessions -F '#{session_id} #{session_windows}' | while read -r s n; do
  if [ "$n" -ge 6 ]; then rows=3; else rows=2; fi
  [ "$(tmux show -qv -t "$s" status)" = "$rows" ] || tmux set -t "$s" status "$rows"
done
