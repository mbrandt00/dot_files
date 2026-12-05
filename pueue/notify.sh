#!/bin/sh
# pueue daemon callback: flash a tmux message when a task fails.
# Args: id, group, result. The label is looked up here instead of templated into the
# callback string, so quotes in labels/commands can't break shell quoting.
id=$1 group=$2 result=$3
label=$(/opt/homebrew/bin/pueue status --json 2>/dev/null \
  | /opt/homebrew/bin/jq -r --arg id "$id" '.tasks[$id] | .label // .command' 2>/dev/null)
# Only a failure flashes: a success already reports in the session that queued it, and
# status-right counts what is running.
case $result in
  Success|success) ;;
  *) /opt/homebrew/bin/tmux display-message -d 5000 "pueue #$id [$group] $result: $label" 2>/dev/null ;;
esac
# A phone or simulator lock was freed: repaint the tmux device icons once the xq
# client has written its history line (Bravissimo scripts/device-builds.sh).
case $group in
  sim-*|device-*)
    (sleep 5
     PATH=/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin LC_ALL=en_US.UTF-8 /bin/bash -c \
       'source "$HOME/personal/Bravissimo/scripts/device-builds.sh" && device_tmux_sync') \
      </dev/null >/dev/null 2>&1 &
    ;;
esac
exit 0
