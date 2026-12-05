#!/usr/bin/env bash
# statusLine wrapper: caches account usage for the handoff Stop hook, then shows the xq lane.
input=$(</dev/stdin)
dir="$HOME/.claude-personal/relaunch"
usage=$(jq -c '.rate_limits.five_hour // empty | {pct: .used_percentage, resets_at: .resets_at}' <<<"$input" 2>/dev/null)
if [[ -n $usage ]]; then
  printf '%s\n' "$usage" >"$dir/usage.json.$$" && mv -f "$dir/usage.json.$$" "$dir/usage.json"
fi
line=$(/Users/michaelbrandt/personal/Bravissimo/scripts/claude/xcode-queue-statusline.sh <<<"$input")
cwd=$(jq -r '.workspace.current_dir // .cwd // empty' <<<"$input" 2>/dev/null)
branch=$(git -C "${cwd:-.}" branch --show-current 2>/dev/null)
[[ -n $branch ]] && line="\033[0;32m${branch}\033[0m · ${line}"
# Every usage window Claude Code reports (5h, 7d; either can be absent): yellow from 80%, red from 90%.
while read -r label pct; do
  [[ -n $pct ]] || continue
  color=""; (( pct >= 80 )) && color="\033[0;33m"; (( pct >= 90 )) && color="\033[0;31m"
  line+=" · ${color}${label} ${pct}%${color:+\033[0m}"
done < <(jq -r '.rate_limits // {} | [["5h", .five_hour], ["7d", .seven_day]][] | select(.[1].used_percentage != null) | "\(.[0]) \(.[1].used_percentage | round)"' <<<"$input" 2>/dev/null)
printf "\033[0;35mpersonal\033[0m · %b\n" "$line"
