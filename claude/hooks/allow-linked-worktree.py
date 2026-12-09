#!/usr/bin/env python3
"""PermissionRequest hook: approve EnterWorktree into a linked worktree of the session's repo.

Claude Code asks before entering any worktree outside .claude/worktrees/, and allow rules
can't skip that ask. This approves a path only when `git worktree list` for the session's
repo shows it as a linked worktree; the main checkout and everything else fall through to
the normal prompt.
"""

import json
import os
import subprocess
import sys


def main() -> None:
    try:
        event = json.load(sys.stdin)
    except Exception:
        return
    if event.get("tool_name") != "EnterWorktree":
        return
    raw = (event.get("tool_input") or {}).get("path")
    if not raw:
        return
    cwd = event.get("cwd") or os.getcwd()
    path = os.path.realpath(os.path.join(cwd, os.path.expanduser(raw)))
    try:
        out = subprocess.run(
            ["git", "-C", cwd, "worktree", "list", "--porcelain"],
            capture_output=True,
            text=True,
            timeout=10,
            check=True,
        ).stdout
    except Exception:
        return
    worktrees = [
        os.path.realpath(line[len("worktree ") :])
        for line in out.splitlines()
        if line.startswith("worktree ")
    ]
    if path not in worktrees[1:]:
        return
    print(
        json.dumps(
            {
                "hookSpecificOutput": {
                    "hookEventName": "PermissionRequest",
                    "decision": {"behavior": "allow"},
                }
            }
        )
    )


if __name__ == "__main__":
    main()
