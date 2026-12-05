#!/usr/bin/env bash
# Claude Code status line for both profiles. Reads Claude Code's JSON on stdin.
#   statusline.sh work      work │ <worktree> │ ⎇ <branch> │ Ctx: N% ▓▓▓░░░░░░░
#   statusline.sh personal  personal · <branch> · <xcode lane> · 5h N% · 7d N%
# The personal profile also caches its 5-hour usage for the handoff Stop hook
# (personal/relaunch/usage-stop-hook.sh reads ~/.claude-personal/relaunch/usage.json).
set -u
profile=${1:?usage: statusline.sh work|personal}
input=$(</dev/stdin)
GRAY=$'\033[0;90m' GREEN=$'\033[0;32m' YELLOW=$'\033[0;33m' RED=$'\033[0;31m'
CYAN=$'\033[0;36m' MAGENTA=$'\033[0;35m' RESET=$'\033[0m'

# Fields joined by \x1f: a tab would collapse empty fields in `read`.
IFS=$'\x1f' read -r cwd ctx five seven < <(jq -r '[
    (.workspace.current_dir // .cwd // ""),
    (.context_window.used_percentage // "" | if . == "" then "" else floor end),
    (.rate_limits.five_hour.used_percentage // "" | if . == "" then "" else round end),
    (.rate_limits.seven_day.used_percentage // "" | if . == "" then "" else round end)
  ] | map(tostring) | join("\u001f")' <<<"$input" 2>/dev/null)
branch=$(git -C "${cwd:-.}" branch --show-current 2>/dev/null)

# Context %: a 10-level gradient, dark green (low) to deep red (high), and a 10-block bar.
context() {
  [[ -n $ctx ]] || { printf '%s' "${GRAY}Ctx: --${RESET}"; return; }
  local levels=(22 28 34 100 142 178 172 166 160 124) i filled bar=" "
  i=$(( ctx <= 10 ? 0 : (ctx - 1) / 10 )); (( i > 9 )) && i=9
  filled=$(( ctx <= 0 ? 0 : ctx >= 100 ? 10 : (ctx * 10 + 50) / 100 ))
  for ((n = 0; n < 10; n++)); do (( n < filled )) && bar+="▓" || bar+="░"; done
  printf '%s' $'\033[38;5;'"${levels[i]}mCtx: ${ctx}%${bar}${RESET}"
}

# Usage windows Claude Code reports (either can be absent): yellow from 80%, red from 90%.
usage() {
  local label pct color
  for label in 5h 7d; do
    [[ $label == 5h ]] && pct=$five || pct=$seven
    [[ -n $pct ]] || continue
    color=""; (( pct >= 80 )) && color=$YELLOW; (( pct >= 90 )) && color=$RED
    printf ' · %s%s %s%%%s' "$color" "$label" "$pct" "${color:+$RESET}"
  done
}

case $profile in
  work)
    root=$(git -C "${cwd:-.}" rev-parse --show-toplevel 2>/dev/null)
    worktree=${root:-$cwd}
    line="${YELLOW}work${RESET}"
    [[ -n $worktree ]] && line+="${GRAY} │ ${RESET}${CYAN}${worktree##*/}${RESET}"
    [[ -n $branch ]] && line+="${GRAY} │ ${RESET}${GREEN}⎇ ${branch}${RESET}"
    printf '%s\n' "${line}${GRAY} │ ${RESET}$(context)"
    ;;
  personal)
    dir=$HOME/.claude-personal/relaunch
    cache=$(jq -c '.rate_limits.five_hour // empty | {pct: .used_percentage, resets_at: .resets_at}' <<<"$input" 2>/dev/null)
    [[ -n $cache ]] && printf '%s\n' "$cache" >"$dir/usage.json.$$" && mv -f "$dir/usage.json.$$" "$dir/usage.json"
    lane=$HOME/personal/Bravissimo/scripts/claude/xcode-queue-statusline.sh
    line=$([[ -x $lane ]] && "$lane" <<<"$input")
    [[ -n $branch ]] && line="${GREEN}${branch}${RESET} · ${line}"
    printf '%b\n' "${MAGENTA}personal${RESET} · ${line}$(usage)"
    ;;
esac
