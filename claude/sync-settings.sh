#!/usr/bin/env bash
# Copy the personal profile's settings into this repo, minus autoMode.environment (a map of a
# private repo's secret paths and prod targets, kept only on the machine). Claude Code rewrites
# settings.json in place, so it is copied rather than symlinked.
# Restore on a new machine: cp personal/settings.json ~/.claude-personal/settings.json
set -euo pipefail
cd "$(dirname "$0")"
jq 'del(.autoMode.environment)' ~/.claude-personal/settings.json > personal/settings.json
git status --short -- personal/settings.json
