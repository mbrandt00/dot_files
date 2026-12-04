#!/usr/bin/env python3
"""The build-queue picture for one worktree: its pueue jobs, their place in line, what is ahead
of them, and a running build's last log lines. Reads `pueue status --json` on stdin.
Usage: pueue status --json | claude-window-queue.py <worktree path>"""

import datetime as dt
import json
import subprocess
import sys

B, M, D, R = "\033[1m", "\033[35m", "\033[2m", "\033[0m"
LOG_HEADERS = (
    "Task",
    "Command",
    "Path",
    "Label",
    "Status",
    "Start",
    "End",
    "─",
    "output:",
)

worktree = sys.argv[1]
now = dt.datetime.now(dt.UTC)
tasks = list(json.load(sys.stdin)["tasks"].values())


def state(t):
    return next(iter(t["status"]))


def ago(ts):
    m = int((now - dt.datetime.fromisoformat(ts)).total_seconds() // 60)
    return f"{m // 60}h{m % 60:02d}m" if m >= 60 else f"{m}m"


def label(t, width=90):
    return (t.get("label") or t["command"])[:width]


def short(path):
    return path.rsplit("/", 1)[-1]


def queued_in(group):
    waiting = [o for o in tasks if o["group"] == group and state(o) == "Queued"]
    return sorted(waiting, key=lambda o: (-o["priority"], o["id"]))


def last_log_lines(task_id, n=5):
    out = subprocess.run(
        ["pueue", "log", str(task_id), "--lines", str(n)],
        capture_output=True,
        text=True,
    ).stdout
    lines = [l for l in out.splitlines() if l.strip() and not l.startswith(LOG_HEADERS)]
    return lines[-n:]


mine = sorted(
    (
        t
        for t in tasks
        if t["path"] == worktree and state(t) in ("Running", "Queued", "Stashed", "Paused")
    ),
    key=lambda t: t["id"],
)
print(f"{B}Queue{R} {D}{short(worktree)}{R}")
if not mine:
    print(f"  {D}no jobs in the queue{R}")

for t in mine:
    s, group, tid, prio = state(t), t["group"], t["id"], t["priority"]
    if s == "Running":
        since = ago(t["status"]["Running"]["start"])
        print(f"  {M}{B}#{tid} building{R} in {group} for {since} · prio {prio}")
        print(f"    {label(t)}")
        for line in last_log_lines(tid):
            print(f"    {D}{line[:110]}{R}")
        continue
    running = [o for o in tasks if o["group"] == group and state(o) == "Running"]
    queued = queued_in(group)
    if s == "Queued":
        pos = queued.index(t)
        ahead = running + queued[:pos]
        print(
            f"  {M}#{tid} queued #{pos + 1}{R} in {group} for {ago(t['created_at'])} · prio {prio}"
        )
    else:
        ahead = running + queued
        word = "held" if s == "Stashed" else "paused"
        print(
            f"  {M}#{tid} {word}{R} in {group} for {ago(t['created_at'])} · prio {prio} "
            f"{D}(starts only when released){R}"
        )
    print(f"    {label(t)}")
    if not ahead:
        print(f"    {D}nothing ahead of it in {group}{R}")
        continue
    print(f"    {D}ahead of it:{R}")
    for o in ahead[:5]:
        what = "building" if state(o) == "Running" else "queued"
        print(f"      #{o['id']} {what:<8} {D}{short(o['path'])}{R} · {label(o, 60)}")
