#!/usr/bin/env bash
# tmux-fingers ctrl-action: web URLs open in the Brave profile that matches the pane, so
# logins (claude.ai artifacts, GitHub, ...) belong to the right account (brave-open: panes
# under ~/work use the Work profile, every other pane the Personal one).
# Anything else (file://, git@...) goes to macOS open, like the built-in :open:.
match=$(cat)
dir=$(tmux display -p '#{pane_current_path}')
if [[ $match == http*://* ]]; then
  exec "$HOME/.config/tmux/brave-open" --for "$dir" "$match"
fi
exec open "$match"
