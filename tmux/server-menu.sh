#!/usr/bin/env bash
# The dev server's tmux menus.
#   prefix+S:     server-menu.sh DIR CLIENT          go to the server's tab in blake_street; from a blake-street
#                 checkout the server isn't running in, a menu offers go there / move it here.
#   status click: server-menu.sh --info DIR CLIENT   full branch, path and actions.
# Either starts the server if absent.
# Go to the server window: its tab in blake_street, or whichever session holds it when blake_street is absent.
if [[ $1 == --goto ]]; then
  id=$(~/.config/tmux/server-link.sh)
  [[ -n $id ]] || exit 0
  s=blake_street
  tmux has-session -t "=$s" 2>/dev/null || s=$(tmux display -p -t "$id" '#{session_name}')
  tmux switch-client -c "$2" -t "=$s" \; select-window -t "=$s:$id"
  exit 0
fi
info=
[[ $1 == --info ]] && { info=1; shift; }
dir=$1 client=$2
main=$HOME/work/blake-street
switch=$HOME/.local/bin/server-switch

here=$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null)
# Only blake-street checkouts share the main checkout's git dir; other windows just jump.
ours=1
if [[ -z $here || $(git -C "$here" rev-parse --path-format=absolute --git-common-dir) != "$main/.git" ]]; then
  here=$main ours=
fi

name() { local b; b=$(git -C "$1" branch --show-current 2>/dev/null); echo "${b:-${1##*/}}"; }
menu() { tmux display-menu -c "$client" -x "${x:-C}" -y "${y:-C}" "$@"; }
[[ -n $info ]] && x=R y=S

id=$(~/.config/tmux/server-window.sh)
if [[ -z $id ]]; then
  if [[ -n $info ]]; then
    menu -T " Server not running " "Start server in $(name "$here")" s "run-shell -b \"'$switch' '$here'\""
  else
    "$switch" "$here" && "$0" --goto "$client"
  fi
  exit 0
fi

server=$(tmux show -gv @server_path 2>/dev/null)
moveable=
[[ -n $ours && $server != "$here" ]] && moveable=1

if [[ -z $info ]]; then
  if [[ -z $moveable ]]; then
    "$0" --goto "$client"
  else
    menu -T " Server is on $(name "$server") " \
      "Go to server" g "run-shell -b \"'$0' --goto '$client'\"" \
      "Move server here ($(name "$here"))" m "run-shell -b \"'$switch' '$here'\""
  fi
  exit 0
fi

state=$(tmux show -gv @server_state 2>/dev/null)
[[ $(tmux list-panes -t "$id" -F '#{pane_dead}') == *1* ]] && state=stopped
branch=$(name "$server")
items=(
  "-Branch  $branch" "" ""
  "-Path    ${server/#"$HOME"/\~}" "" ""
  ""
  "Go to server" g "run-shell -b \"'$0' --goto '$client'\""
)
[[ -n $moveable ]] && items+=("Move server here ($(name "$here"))" m "run-shell -b \"'$switch' '$here'\"")
items+=("Restart" r "run-shell -b \"'$switch' -f '$server'\"")
[[ $state == running ]] && items+=("Stop" s "send-keys -t '$id' C-c")
items+=("" "Copy branch name" c "run-shell \"printf %s '$branch' | pbcopy\" ; display-message 'copied $branch'")
menu -T " Dev server · ${state:-running} " -- "${items[@]}"
