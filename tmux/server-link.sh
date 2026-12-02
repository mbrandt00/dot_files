#!/usr/bin/env bash
# Link the dev-server window into the blake_street session (idempotent) and print its window id.
# Prints nothing if there is no server window; links nothing if blake_street is absent.
id=$(~/.config/tmux/server-window.sh)
[[ -n $id ]] || exit 0
bs='=blake_street'
if tmux has-session -t "$bs" 2>/dev/null; then
  tmux list-windows -t "$bs" -F '#{window_id}' | grep -qx "$id" || tmux link-window -d -s "$id" -t "$bs:"
fi
echo "$id"
