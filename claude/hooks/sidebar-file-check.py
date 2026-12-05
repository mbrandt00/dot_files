#!/usr/bin/env python3 -I
"""Stop hook: make each Claude desktop session file itself in the sidebar.

Before the turn ends, the session must move itself to the section that
describes who has the ball now. This hook checks that the current turn called
mcp__ccd_sidebar__move_sessions on "self". If not, it blocks the stop once and
tells Claude which section ids to use.

Exits 0 (allow stop) when:
- the stop is already a re-run after a block (stop_hook_active), or
- the session is not in the Claude desktop app, or
- the session was not started under ~/personal, or
- the transcript cannot be read, or
- the current turn already filed the session.
"""

import importlib.util
import json
import os
import sys

SECTIONS = {
    "Needs you": "cg-997af100-3eb0-46b4-bd2e-ad000697cb42",
    "Working": "cg-e2dec28d-0866-4678-9563-ff2cad8038d3",
    "Later": "cg-7d2eaa3e-e689-4d87-82de-e03c9cd651fa",
    "Done": "cg-8df7d622-9518-42f2-bb25-7064b0e11a74",
    "Stale": "cg-26b577ba-ba6e-4c5a-98dc-6bdb6755eaa6",
}

# One transcript reader for both desktop Stop hooks: session-title-sync.py's (it skips
# system reminders, compaction summaries and event notices when finding the user's turns).
_spec = importlib.util.spec_from_file_location(
    "session_title_sync", os.path.join(os.path.dirname(os.path.realpath(__file__)), "session-title-sync.py")
)
title_sync = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(title_sync)
MOVE_TOOL = title_sync.MOVE_TOOL


def main():
    try:
        data = json.load(sys.stdin)
    except ValueError:
        return 0
    if data.get("stop_hook_active"):
        return 0
    if os.environ.get("CLAUDE_CODE_ENTRYPOINT") != "claude-desktop":
        return 0
    if not title_sync.started_in_personal(os.environ.get("CLAUDE_PROJECT_DIR") or data.get("cwd")):
        return 0
    path = data.get("transcript_path")
    if not path or not os.path.exists(path):
        return 0
    try:
        if title_sync.read_transcript(path)["turn_filed"]:
            return 0
    except OSError:
        return 0

    ids = "; ".join(f'{name} = "{sid}"' for name, sid in SECTIONS.items())
    reason = (
        "Sidebar filing: before you stop, file this session. Load "
        f"{MOVE_TOOL} with ToolSearch if needed, then call it with "
        'session_ids ["self"] and the section_id that fits:\n'
        "- Needs you: you end the turn with a question, a choice or an approval for the user, "
        "or the work is blocked on the user.\n"
        "- Working: you, CI, a deploy, a reviewer or another session has the work; "
        "the user has nothing to do yet.\n"
        "- Done: the task is finished and nothing is pending.\n"
        "- Later: only when the user said to park this work. If get_session self shows "
        "Later or Stale and the user has not asked to resume it, leave it there and skip the call.\n"
        "- Stale: never file here yourself; the cleanup skill moves Later sessions idle over 7 days.\n"
        f"Section ids: {ids}.\n"
        "Make only the calls the Stop hooks ask for. Do not repeat or change your answer to the user."
    )
    print(json.dumps({"decision": "block", "reason": reason}))
    return 0


if __name__ == "__main__":
    sys.exit(main())
