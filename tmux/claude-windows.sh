#!/usr/bin/env bash
# Resource and queue view of every tmux window, heaviest first: CPU and memory of everything the
# window runs (Claude, its agents and tools, plus its build-queue job, which pueue runs outside the
# pane and is matched by worktree), its queue job (building / queued #n / held, and for how long),
# the branch and a preview. Dot = whose turn: red permission prompt, yellow your turn.
# The preview shows the window's queue picture, then its last lines (claude-windows-rows.py --preview).
# Each window's build-queue jobs sit under it (└ #id lane state), jobs with no window at the bottom,
# and a live line above the list sums up each lane. Enter on a job jumps to its window; the preview
# shows the job's log.
# j/k move, g/G first/last, Ctrl-d/Ctrl-u scroll the preview, / search, Enter jump, p shows or hides
# the job rows, s cycles the sort, r refresh, q/Esc close. prefix+Q opens pui for the whole queue.
# Live like top: a background loop reloads the rows every 2 s through fzf's listen port; the
# preview refreshes when you move. Rows keep their order between refreshes; only opening the
# picker, s and r re-sort. Rows come from claude-windows-rows.py (about 0.1 s).
# Colours come from the terminal palette. Bound to prefix+C-d.
set -uo pipefail
export LC_ALL=${LC_ALL:-en_US.UTF-8}
self=$0
here=$(dirname "$0")

rows() { "$here/claude-windows-rows.py" "$(sort_mode)"; }

# Sort mode, kept between refreshes: cpu, mem, window, mac (QUEUE column: building, queued, working,
# your turn, held, idle; the default), branch.
state_file=${XDG_CACHE_HOME:-$HOME/.cache}/claude-windows-sort
sort_mode() { cat "$state_file" 2>/dev/null || echo mac; }
header() {
  # Underline the column the list is sorted by; padding stays outside the underline.
  local u=$'\e[4m' n=$'\e[24m' cpu=CPU mem=MEM win=WINDOW queue=QUEUE branch=BRANCH label
  case $(sort_mode) in
    cpu)    cpu="${u}CPU${n}"; label="by CPU" ;;
    mem)    mem="${u}MEM${n}"; label="by memory" ;;
    window) win="${u}WINDOW${n}"; label="by window number" ;;
    branch) branch="${u}BRANCH${n}"; label="by branch" ;;
    *)      queue="${u}QUEUE${n}"; label="building › queued › working › your turn › held" ;;
  esac
  printf '  %s  %s  %s%-30s %s%-12s %s   \e[2msort: %s\e[0m' \
    "  $cpu" "   $mem" "$win" "" "$queue" "" "$branch" "$label"
}
cycle_sort() {
  local next
  # Left to right across the header: CPU, MEM, WINDOW, QUEUE (the default grouping), BRANCH.
  case $(sort_mode) in cpu) next=mem ;; mem) next=window ;; window) next=mac ;; mac) next=branch ;; *) next=cpu ;; esac
  mkdir -p "${state_file%/*}" && echo "$next" >"$state_file"
}

case ${1:-} in
  --rows) rows; exit 0 ;;
  --header) header; exit 0 ;;
  --cycle-sort) cycle_sort; exit 0 ;;
  --toggle-jobs)
    f=${XDG_CACHE_HOME:-$HOME/.cache}/claude-windows-jobs
    [ "$(cat "$f" 2>/dev/null)" = off ] && echo on >"$f" || echo off >"$f"
    exit 0 ;;
esac
# Live refresh from outside fzf: a reload running inside fzf (sleep, then rows) holds the cursor, so
# j/k stall. Instead a background loop posts a quick reload to fzf's local listen port every 2 s.
port=$((20000 + RANDOM % 20000))
keep_order="$here/claude-windows-rows.py \$(cat $state_file 2>/dev/null || echo mac) --keep-order"
( sleep 1; while sleep 2; do
    curl -s -m 1 -XPOST "127.0.0.1:$port" -d "reload($keep_order)" >/dev/null 2>&1 || exit 0
  done ) &
ticker=$!
trap 'kill $ticker 2>/dev/null' EXIT

pick=$(rows | fzf --ansi --delimiter=$'\t' --with-nth=2 --no-sort --reverse --pointer='▶' \
  --track --id-nth=1 \
  --color='16,bg+:-1,fg+:-1:bold:underline,gutter:-1,pointer:1:bold,header:-1:bold' \
  --no-input --header="$(header)" --header-lines=1 \
  --footer='j/k move · / search · Enter go · p jobs · s sort · r refresh · q close · CPU = % of one core' \
  --bind='j:down,k:up,g:first,G:last,q:abort,ctrl-d:preview-half-page-down,ctrl-u:preview-half-page-up' \
  --bind="r:reload($self --rows)" \
  --bind="p:execute-silent($self --toggle-jobs)+reload($keep_order)" \
  --listen="127.0.0.1:$port" \
  --bind="s:execute-silent($self --cycle-sort)+transform-header($self --header)+reload($self --rows)" \
  --bind='/:show-input+unbind(j,k,g,G,q,r,s,p)' \
  --preview="$here/claude-windows-rows.py --preview {1}" --preview-window=down,55%) || exit 0
# A job row (job:<id>:<window>) jumps to the window that owns the job; one with no window stays put.
target=${pick%%$'\t'*}
[[ $target == job:* ]] && target=${target#job:*:}
[[ $target == - ]] || tmux switch-client -t "$target"
