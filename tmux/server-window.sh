#!/usr/bin/env bash
# Print the dev-server window's id, or nothing if there is none. The window is the one running
# server-start.sh, wherever it lives: killing the "server" session leaves it alive in blake_street.
tmux list-panes -a -F '#{window_id} #{pane_start_command}' | awk '/server-start\.sh/{print $1; exit}'
