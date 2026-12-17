#!/usr/bin/env bash
# Grouped review notes survive delivery failure, restarts and retries, and reach their task.
# Real tmux (a private server), real revdiff, a scratch HOME. The one stand-in is the Infinitary
# command: the real one acts as the person and would message a real task.
#
# Usage: tmux/revdiff.test.sh        (needs tmux 3.8+, revdiff, git)
set -u
here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d) && tmp=$(cd "$tmp" && pwd -P)
srv=revdiff-test-$$ outer=revdiff-test-outer-$$
trap 'tmux -L $srv kill-server 2>/dev/null; tmux -L $outer kill-server 2>/dev/null; rm -rf "$tmp"' EXIT
export HOME=$tmp/home
unset TMUX TMUX_PANE XDG_STATE_HOME XDG_CONFIG_HOME REVDIFF_NOTES_DIR REVDIFF_CONFIG REVDIFF_HISTORY_DIR
unset INFINITARY_AXI_KEY INFINITARY_DATA INFINITARY_INBOX
mkdir -p "$HOME/.config" "$tmp/bin"
path=$tmp/bin:$(dirname "$(command -v revdiff)"):$(dirname "$(command -v tmux)"):/usr/bin:/bin
export PATH=$path

# Answers as the app's launcher and task door do (their own words), and keeps what it was sent.
cat >"$tmp/bin/task-cli" <<STUB
#!/usr/bin/env bash
case \$(cat "$tmp/app") in
  down) printf 'error: Infinitary is not open, so infinitary-axi cannot reach it\ncode: NO_CHANNEL\n'; exit 1 ;;
  closed) [[ \$3 != TASK-1 ]] || { printf 'error: This task is closed, so its crewmate cannot be told anything.\ncode: REFUSED\n'; exit 1; } ;;
esac
n=\$((\$(find "$tmp/inbox" -name '*.msg' | wc -l) + 1))
printf '%s' "\$3" >"$tmp/inbox/\$n.to"
printf '%s' "\$4" >"$tmp/inbox/\$n.msg"
STUB
chmod +x "$tmp/bin/task-cli"
mkdir "$tmp/inbox"
app() { echo "$1" >"$tmp/app"; }

repo=$tmp/dotfiles
git init -q -b main "$repo"
cd "$repo" || exit 1
printf '#!/usr/bin/env bash\necho start\n' >server-start.sh
printf '# Notes\n\nStart the server with server-start.sh.\n' >README.md
git add . && git -c user.name=t -c user.email=t@example.invalid commit -qm start
printf '#!/usr/bin/env bash\nset -euo pipefail\necho start\n' >server-start.sh
printf '# Notes\n\nStart the server with ./server-start.sh.\n' >README.md

failures=0
check() { # check DESCRIPTION COMMAND…
  local what=$1
  shift
  if "$@"; then echo "ok   $what"; else
    echo "FAIL $what"
    failures=$((failures + 1))
    tmux -L $outer capture-pane -p -t 0 | sed 's/^/     | /'
  fi
}
await() { # await COMMAND…: up to 10 s
  local i
  for ((i = 0; i < 100; i++)); do "$@" && return 0; sleep 0.1; done
  return 1
}
screen() { tmux -L $outer capture-pane -p -t 0 | grep -qF -- "$1"; }
rounds() { find "$HOME/.local/state/revdiff-notes" -name notes.md 2>/dev/null | wc -l | tr -d ' '; }
sent() { ls "$tmp/inbox"/*.msg 2>/dev/null | wc -l | tr -d ' '; }
arrived() { [[ $(sent) == "$1" ]]; }
marked() { [[ $(status_of "$1") == "$2" ]]; }
rounds_are() { [[ $(rounds) == "$1" ]]; }
has() { [[ $(cat "$2" 2>/dev/null) == *"$1"* ]]; }
is() { [[ $1 == "$2" ]]; }
status_of() { awk -F'\t' -v n="$1" 'NR == n {print $1}' "$(git rev-parse --git-path revdiff-groups)/groups"; }

# A real client on a private server, so floats and messages are what a person would see.
start_tmux() { # start_tmux CLI: what INFINITARY_CLI names, empty to look it up
  tmux -L $srv kill-server 2>/dev/null
  tmux -L $outer kill-server 2>/dev/null
  env -i HOME="$HOME" PATH="$path" TERM=xterm-256color SHELL=/bin/bash LANG=en_US.UTF-8 INFINITARY_CLI="$1" \
    tmux -L $srv -f /dev/null new-session -d -s main -x 140 -y 40 -c "$repo" "exec sleep 600"
  env -u TMUX LANG=en_US.UTF-8 tmux -u -L $outer -f /dev/null new-session -d -x 140 -y 41 "env -u TMUX TERM=xterm-256color tmux -u -L $srv attach"
  await tmux -L $srv list-clients -F x >/dev/null
  await has /dev/ <(tmux -L $srv list-clients -F '#{client_name}')
  client=$(tmux -L $srv list-clients -F '#{client_name}' | head -1)
  pane=$(tmux -L $srv list-panes -F '#{pane_id}' | head -1)
}
# What prefix+C-v runs (tmux.conf), optionally for group N.
press() { tmux -L $srv run-shell -b "'$here/revdiff-popup' --group '$pane' '$repo' '$client' ${1:-}"; }
keys() { tmux -L $outer send-keys -t 0 "$@"; }
review() { # review NOTE [GROUP]: open, leave a file-level note (none if empty), close
  press "${2:-}"
  await screen "? help" || return 1
  if [[ -n $1 ]]; then
    keys A && await screen "[enter] save" && keys -l "$1" && keys Enter && await screen "1 annotation" || return 1
  fi
  keys q
  await gone && await finished
}
finished() { ! pgrep -f "revdiff-popup.*$repo" >/dev/null; } # the script, after its float closed
gone() { [[ $(tmux -L $srv list-panes -F x | wc -l | tr -d ' ') == 1 ]]; }
plan() {
  "$here/revdiff-group" --clear
  "$here/revdiff-group" --add --label "Server start" -- server-start.sh >/dev/null
  "$here/revdiff-group" --add --label "Docs" -- README.md >/dev/null
}

app up
plan
"$here/revdiff-group" --task TASK-1 >/dev/null
start_tmux "$tmp/bin/task-cli"

# Intent: two consecutive identified groups each reach the task, and neither replaces the other.
check "group 1 opens and closes" review "Why not set -u only?"
check "group 1 reaches its task" await arrived 1
check "group 2 opens and closes" review "Say which directory to run it from."
await arrived 2
check "group 1 message names its group and file" has "1/2 Server start" "$tmp/inbox/1.msg"
check "group 1 message holds its note" has "Why not set -u only?" "$tmp/inbox/1.msg"
check "group 2 message names its group" has "2/2 Docs" "$tmp/inbox/2.msg"
check "both went to TASK-1" is "$(cat "$tmp/inbox"/*.to)" TASK-1TASK-1
check "both groups are marked reviewed" is "$(status_of 1)$(status_of 2)" donedone
check "each round is kept" is "$(rounds)" 2

# Intent: a same-group retry never overwrites the earlier notes.
first=$(grep -rlF "Why not set -u only?" "$HOME/.local/state/revdiff-notes" | grep notes.md)
before=$(cat "$first")
check "group 1 reopens" review "Also add a shellcheck directive." 1
await arrived 3
check "the earlier round still holds its note" has "Why not set -u only?" "$first"
check "and was not rewritten" is "$(cat "$first" 2>/dev/null)" "$before"
check "the retry is a new round" is "$(rounds)" 3

# Intent: a closed group with no notes is reviewed and leaves nothing to send.
plan
check "closing without a note" review ""
await marked 1 done
check "marks the group reviewed" is "$(status_of 1)" "done"
check "and keeps no empty round" is "$(rounds)" 3

# Intent: a failed delivery keeps the notes, and they can be sent after a restart.
plan
app down
check "review while the app is closed" review "Keep this through a restart."
check "says it was not sent and why" await screen "NOT sent to TASK-1, notes saved. Retry: revdiff-group --send. Infinitary is not open"
check "the note is on disk" grep -rqF "Keep this through a restart." "$HOME/.local/state/revdiff-notes"
check "nothing arrived" is "$(sent)" 3
tmux -L $srv kill-server
app up
out=$(INFINITARY_CLI=$tmp/bin/task-cli "$here/revdiff-group" --send)
check "--send delivers after the restart" has "Keep this through a restart." "$tmp/inbox/4.msg"
check "and says where" is "$out" "revdiff: notes sent to Infinitary task TASK-1"
out=$(INFINITARY_CLI=$tmp/bin/task-cli "$here/revdiff-group" --send)
check "a second --send sends nothing again" is "$(sent)" 4

# Intent: a closed destination loses nothing and the notes can be redirected to a live task.
plan
start_tmux "$tmp/bin/task-cli"
app closed
check "review toward a closed task" review "This one needs a new home."
check "says the task is closed" await screen "This task is closed"
INFINITARY_CLI=$tmp/bin/task-cli "$here/revdiff-group" --send >/dev/null
check "--send to the same closed task fails" is $? 1
INFINITARY_CLI=$tmp/bin/task-cli "$here/revdiff-group" --send TASK-2 >/dev/null
check "--send KEY redirects it" is "$(cat "$tmp/inbox/5.to")" TASK-2
check "with the note" has "This one needs a new home." "$tmp/inbox/5.msg"
app up

# Intent: only a finished review is marked reviewed.
plan
kept=$(rounds)
press
await screen "? help"
tmux -L $srv kill-pane -t "$(tmux -L $srv list-panes -F '#{pane_id}' | grep -v "^$pane\$")"
await gone && await finished
check "a killed review leaves the group to do" marked 1 todo
check "and keeps no empty round" rounds_are "$kept"

# Intent: notes too long for one task message arrive as a file that holds them.
long=$(printf 'The start script needs a longer explanation. %.0s' $(seq 100))
check "review with a long note" review "$long"
await arrived 6
check "the message points at a file" has "Read that file." "$tmp/inbox/6.msg"
file=$(sed -n 's/.* are in \(.*message.md\)\. Read that file\./\1/p' "$tmp/inbox/6.msg")
check "that file holds the note" grep -qF "$long" "$file"

# Intent: the person's command is found although tmux's PATH lacks it. The real one, pointed at a
# scratch HOME with no app behind it, can only answer that the app is not open.
bundled=/Applications/Infinitary.app/Contents/Resources/axi-bin/infinitary-axi
if [[ -x $bundled ]]; then
  plan
  start_tmux ""
  check "review with no command on PATH" review "Found outside PATH?"
  check "the app's own command answered" await screen "Infinitary is not open"
else
  echo "skip the bundled command: Infinitary is not installed here"
fi

# Intent: one command opens the review from a terminal that is not tmux.
plan
"$here/revdiff-group" --task TASK-3 >/dev/null
tmux -L $srv kill-server
tmux -L $outer kill-server 2>/dev/null
env -u TMUX LANG=en_US.UTF-8 tmux -u -L $outer -f /dev/null new-session -d -x 140 -y 41 -c "$repo" \
  "env -u TMUX -u TMUX_PANE INFINITARY_CLI='$tmp/bin/task-cli' '$here/revdiff-group' --open; exec sleep 600"
check "--open shows revdiff in that terminal" await screen "? help"
keys A && await screen "[enter] save" && keys -l "From a plain terminal." && keys Enter && await screen "1 annotation" && keys q
check "its note reaches the task" await screen "notes sent to Infinitary task TASK-3"
check "with the text" has "From a plain terminal." "$tmp/inbox/$(sent).msg"

echo
if ((failures)); then echo "$failures failed"; exit 1; fi
echo "all passed"
