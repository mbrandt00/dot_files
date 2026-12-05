#!/bin/bash
# PreToolUse:Bash hook for both profiles: rewrite commands to their rtk equivalents.
# Delegates to rtk's own hook, which rewrites without a permission decision, so the
# rewritten command still goes through normal approval and auto mode. Kept as a wrapper
# so the settings.json files keep pointing at one path.
RTK=/opt/homebrew/bin/rtk
[[ -x $RTK ]] || exit 0
exec "$RTK" hook claude
