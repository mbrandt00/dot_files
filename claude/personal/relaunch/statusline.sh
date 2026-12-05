#!/usr/bin/env bash
# ~/.claude-personal/settings.json's statusLine points here; the status line itself is
# ../../statusline.sh (it also writes relaunch/usage.json for the handoff Stop hook).
exec "$HOME/.config/claude/statusline.sh" personal
