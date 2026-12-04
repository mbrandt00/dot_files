#!/usr/bin/env bash
# away: hand the Mac's Claude sessions to the phone before leaving, and take them back.
# Usage: away on | off | status | rc [--dry-run]
#   on   keep the Mac awake with the lid closed, turn on phone pushes, /rc every idle session,
#        and make new sessions load the away rules (rules.md, through away-context.sh).
#   off  let the lid sleep the Mac again, turn phone pushes off, drop the away rules.
#   rc   only the /rc sweep: type /rc into each idle personal Claude session in tmux that lacks it.
# New sessions connect to Remote Control on their own (remoteControlAtStartup in settings.json).
set -euo pipefail

here=$(cd "$(dirname "$(readlink -f "$0")")" && pwd)
settings=$HOME/.claude-personal/settings.json
marker=$HOME/.claude-personal/away/ACTIVE
amph=com.if.Amphetamine
lid_key='Allow Closed-Display Sleep'

set_setting() { # key json-value
  python3 - "$settings" "$1" "$2" <<'PY'
import json, os, sys, tempfile
path, key, value = sys.argv[1], sys.argv[2], json.loads(sys.argv[3])
with open(path) as f: s = json.load(f)
if s.get(key) == value: sys.exit(0)
s[key] = value
fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path))
with os.fdopen(fd, "w") as f: json.dump(s, f, indent=2); f.write("\n")
os.chmod(tmp, os.stat(path).st_mode); os.replace(tmp, path)
PY
}

amph_running() { pgrep -xq Amphetamine; }
amph_active() { amph_running && [ "$(osascript -e 'tell application "Amphetamine" to session is active')" = true ]; }

# Amphetamine keeps this preference in memory and ignores an AppleScript quit, so stop it with
# SIGTERM, write the preference, and relaunch. Any session it was holding is restarted.
set_lid_sleep() { # 0 = stay awake with the lid closed, 1 = lid closed sleeps
  [ "$(defaults read $amph "$lid_key" 2>/dev/null)" = "$1" ] && return 0
  local was_active=false
  amph_active && was_active=true
  if amph_running; then
    pkill -TERM -x Amphetamine
    for _ in $(seq 20); do amph_running || break; sleep 0.5; done
  fi
  defaults write $amph "$lid_key" -bool "$([ "$1" = 0 ] && echo false || echo true)"
  open -ga Amphetamine
  for _ in $(seq 20); do amph_running && break; sleep 0.5; done
  sleep 1
  $was_active && start_session || true
}

start_session() {
  osascript -e 'tell application "Amphetamine" to start new session with options {duration:0, interval:0, displaySleepAllowed:true}'
}

# Claude records each live session in sessions/<pid>.json: its tmux pane, its status (idle, busy,
# waiting, shell) and, once Remote Control is connected, a bridgeSessionId. /rc goes only to an idle
# session with no bridge whose prompt is empty and in vim insert mode. When /rc also opens the
# Remote Control panel, Esc closes it. Fields are split on | because read merges empty tab fields.
rc_sweep() {
  local dry=${1:-} f pid status pane bridge name screen sent=0 skipped=()
  for f in "$HOME"/.claude-personal/sessions/*.json; do
    [ -e "$f" ] || continue
    IFS='|' read -r pid status pane bridge name < <(jq -r '[.pid, .status, (.tmux // "" | sub(".*\\."; "")), (.bridgeSessionId // ""), (.name // "")] | map(tostring) | join("|")' "$f")
    kill -0 "$pid" 2>/dev/null || continue
    [ -n "$bridge" ] && continue
    if [ -z "$pane" ]; then skipped+=("${name:-pid $pid} (not in tmux)"); continue; fi
    screen=$(tmux capture-pane -p -t "$pane" 2>/dev/null | sed $'s/\xc2\xa0/ /g') # the prompt pads with a no-break space
    if [ "$status" != idle ] || ! grep -qE '^❯ *$' <<<"$screen" || ! grep -q -- '-- INSERT --' <<<"$screen"; then
      skipped+=("${name:-$pane} ($status)")
      continue
    fi
    sent=$((sent + 1))
    if [ "$dry" = --dry-run ]; then echo "would /rc: ${name:-$pane}"; continue; fi
    tmux send-keys -t "$pane" -l '/rc' && sleep 0.4 && tmux send-keys -t "$pane" Enter
    sleep 2
    tmux capture-pane -p -t "$pane" | grep -q 'Esc to close' && tmux send-keys -t "$pane" Escape
    echo "/rc sent: ${name:-$pane}"
  done
  [ "$sent" = 0 ] && echo "no idle session needed /rc"
  for s in "${skipped[@]+"${skipped[@]}"}"; do echo "not idle, run /rc there yourself: $s"; done
}

status() {
  echo "away mode:        $([ -e "$marker" ] && echo on || echo off)"
  echo "lid closed sleeps: $([ "$(defaults read $amph "$lid_key" 2>/dev/null)" = 0 ] && echo no || echo yes)"
  echo "amphetamine:      $(amph_active && echo holding the Mac awake || echo no session)"
  python3 - "$settings" <<'PY'
import json, sys
s = json.load(open(sys.argv[1]))
for k in ("remoteControlAtStartup", "agentPushNotifEnabled", "inputNeededNotifEnabled"):
    print(f"{k + ':':<26}{s.get(k)}")
PY
  pmset -g batt | sed -n 2p | sed 's/^ *-InternalBattery-0 ([^)]*)[[:space:]]*/battery:          /'
}

case ${1:-status} in
  on)
    set_setting remoteControlAtStartup true
    set_setting agentPushNotifEnabled true
    set_setting inputNeededNotifEnabled true
    set_lid_sleep 0
    amph_active || start_session
    mkdir -p "$(dirname "$marker")" && date '+%F %T' >"$marker"
    rc_sweep
    echo; status
    echo; echo "Before closing the lid: plug in power if you can. A closed laptop in a bag on battery runs hot."
    ;;
  off)
    set_setting agentPushNotifEnabled false
    set_setting inputNeededNotifEnabled false
    set_lid_sleep 1
    rm -f "$marker"
    status
    ;;
  rc) rc_sweep "${2:-}" ;;
  status) status ;;
  *) sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//'; exit 2 ;;
esac
