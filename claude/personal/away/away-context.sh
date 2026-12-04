#!/usr/bin/env bash
# SessionStart: while `away on` is in effect, load the away rules into the new session.
[ -e "$HOME/.claude-personal/away/ACTIVE" ] || exit 0
cat "$(dirname "$(readlink -f "$0")")/rules.md"
