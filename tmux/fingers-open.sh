#!/usr/bin/env bash
# tmux-fingers ctrl-action: web URLs open in the Brave profile that matches the pane, so
# logins (claude.ai artifacts, GitHub, ...) belong to the right account. Panes under ~/work
# use the Work profile ("Default" directory), every other pane the Personal one ("Profile 2").
# Anything else (file://, git@...) goes to macOS open, like the built-in :open:.
match=$(cat)
dir=$(tmux display -p '#{pane_current_path}')
if [[ $match == http*://* ]]; then
  if [[ $dir == "$HOME/work" || $dir == "$HOME/work/"* ]]; then
    exec "$HOME/.config/tmux/brave-work.sh" "$match"
  fi
  exec open -na "Brave Browser" --args --profile-directory="Profile 2" "$match"
fi
exec open "$match"
