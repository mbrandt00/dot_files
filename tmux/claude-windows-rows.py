#!/usr/bin/env python3
"""Rows for prefix+C-d (claude-windows.sh): one line per tmux window with whose-turn dot, CPU and
memory of everything it runs (its panes' process trees plus its pueue job, matched by worktree),
queue state, window name and branch. Four subprocesses in total, so it can refresh every 2 s.
Usage: claude-windows-rows.py <sort mode: cpu|mem|window|mac|branch> [--keep-order]
       claude-windows-rows.py --preview <session:window | job:<id>:<session:window>>
Sorting writes the resulting window order to ORDER_FILE; --keep-order (the live refresh) reuses it,
so numbers update in place and rows only move on an explicit sort. New windows go to the end."""

import datetime as dt
import json
import os
import subprocess
import sys

SEP = "\x1f"
JOBS_FILE = os.path.join(os.environ.get("XDG_CACHE_HOME", os.path.expanduser("~/.cache")), "claude-windows-jobs")
ORDER_FILE = os.path.join(os.environ.get("XDG_CACHE_HOME", os.path.expanduser("~/.cache")), "claude-windows-order")
B, Y, RED, M, D, R = "\033[1m", "\033[1;33m", "\033[1;31m", "\033[35m", "\033[2m", "\033[0m"


def jobs_shown():
    """Job rows under windows are on unless JOBS_FILE says off (the picker's p key toggles it)."""
    try:
        with open(JOBS_FILE) as f:
            return f.read().strip() != "off"
    except OSError:
        return True


def start(*cmd):
    return subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)


def run(*cmd):
    return start(*cmd).communicate()[0]


def branch_of(path):
    """Current branch from .git/HEAD without forking git (worktrees keep a gitdir pointer)."""
    git = os.path.join(path, ".git")
    try:
        if os.path.isfile(git):
            with open(git) as f:
                git = f.read().split("gitdir:", 1)[1].strip()
        with open(os.path.join(git, "HEAD")) as f:
            head = f.read().strip()
    except (OSError, IndexError):
        return ""
    return head.removeprefix("ref: refs/heads/") if head.startswith("ref:") else head[:10]


def ago(ts, now):
    m = int((now - dt.datetime.fromisoformat(ts)).total_seconds() // 60)
    return f"{m // 60}h{m % 60:02d}m" if m >= 60 else f"{m}m"


ACTIVE = ("Running", "Queued", "Stashed", "Paused")
LOG_HEADERS = ("Task", "Command", "Path", "Label", "Status", "Start", "End", "─", "output:")


def task_state(t):
    return next(iter(t["status"]))


def task_label(t, width=None):
    text = t.get("label") or t["command"]
    return text[:width] if width else text


def queue_picture(worktree, tasks, now):
    """The preview's queue part: the worktree's jobs, their place in line, what is ahead of them,
    and a running build's last log lines."""

    def short(path):
        return path.rsplit("/", 1)[-1]

    def queued_in(group):
        waiting = [o for o in tasks if o["group"] == group and task_state(o) == "Queued"]
        return sorted(waiting, key=lambda o: (-o["priority"], o["id"]))

    def last_log_lines(task_id, n=5):
        out = run("pueue", "log", str(task_id), "--lines", str(n))
        lines = [l for l in out.splitlines() if l.strip() and not l.startswith(LOG_HEADERS)]
        return lines[-n:]

    mine = sorted((t for t in tasks if t["path"] == worktree and task_state(t) in ACTIVE), key=lambda t: t["id"])
    print(f"{B}Queue{R} {D}{short(worktree)}{R}")
    if not mine:
        print(f"  {D}no jobs in the queue{R}")
    for t in mine:
        s, group, tid, prio = task_state(t), t["group"], t["id"], t["priority"]
        if s == "Running":
            print(f"  {M}{B}#{tid} building{R} in {group} for {ago(t['status']['Running']['start'], now)} · prio {prio}")
            print(f"    {task_label(t, 90)}")
            for line in last_log_lines(tid):
                print(f"    {D}{line[:110]}{R}")
            continue
        running = [o for o in tasks if o["group"] == group and task_state(o) == "Running"]
        queued = queued_in(group)
        if s == "Queued":
            pos = queued.index(t)
            ahead = running + queued[:pos]
            print(f"  {M}#{tid} queued #{pos + 1}{R} in {group} for {ago(t['created_at'], now)} · prio {prio}")
        else:
            ahead = running + queued
            word = "held" if s == "Stashed" else "paused"
            print(
                f"  {M}#{tid} {word}{R} in {group} for {ago(t['created_at'], now)} · prio {prio} "
                f"{D}(starts only when released){R}"
            )
        print(f"    {task_label(t, 90)}")
        if not ahead:
            print(f"    {D}nothing ahead of it in {group}{R}")
            continue
        print(f"    {D}ahead of it:{R}")
        for o in ahead[:5]:
            what = "building" if task_state(o) == "Running" else "queued"
            print(f"      #{o['id']} {what:<8} {D}{short(o['path'])}{R} · {task_label(o, 60)}")


def preview(target):
    """Preview pane: a job row shows the job and its log; a window shows its queue picture, then
    its last lines."""
    try:
        tasks = json.loads(run("pueue", "status", "--json"))["tasks"]
    except (ValueError, KeyError):
        tasks = None
    if target.startswith("job:"):
        tid = target.split(":")[1]
        t = (tasks or {}).get(tid)
        if t:
            print(f"{B}#{t['id']} {t['group']} · {task_state(t)}{R}\n{task_label(t)}\n{t['path']}\n")
        print("\n".join(run("pueue", "log", tid, "--lines", "40").splitlines()[-40:]))
        return
    worktree = run("tmux", "display", "-p", "-t", target, "#{E:@here}").strip()
    if tasks is None:
        print("Queue: pueue unavailable")
    else:
        queue_picture(worktree, list(tasks.values()), dt.datetime.now(dt.UTC))
    print(f"\n{B}Window{R}")
    lines = [l for l in run("tmux", "capture-pane", "-ep", "-t", target).splitlines() if l.strip()]
    print("\n".join(lines[-30:]))


def main():
    if sys.argv[1:2] == ["--preview"]:
        return preview(sys.argv[2])
    mode = sys.argv[1] if len(sys.argv) > 1 else "mac"
    keep = "--keep-order" in sys.argv[2:]
    now = dt.datetime.now(dt.UTC)
    fmt = SEP.join(
        [
            "#{session_name}:#{window_index}",
            "#{@claude_state}",
            "#{window_name}",
            "#{E:@here}",
        ]
    )
    # Start every query at once; the slowest (ps) sets the wall time.
    jobs = {
        "windows": start("tmux", "list-windows", "-a", "-F", fmt),
        "panes": start("tmux", "list-panes", "-a", "-F", "#{pane_pid} #{session_name}:#{window_index}"),
        "ps": start("ps", "-axo", "pid=,ppid=,pcpu=,rss=,comm="),
        "pueue": start("pueue", "status", "--json"),
    }
    out = {k: p.communicate()[0] for k, p in jobs.items()}
    windows = [l.split(SEP) for l in out["windows"].splitlines()]
    by_dir = {w[3]: w[0] for w in reversed(windows)}

    # Process table: pid -> (ppid, cpu, rss KB, executable).
    procs = {}
    for line in out["ps"].splitlines():
        parts = line.split(None, 4)
        if len(parts) >= 4:
            procs[parts[0]] = (
                parts[1],
                float(parts[2]),
                int(parts[3]),
                parts[4] if len(parts) > 4 else "",
            )

    try:
        tasks = list(json.loads(out["pueue"])["tasks"].values())
    except (ValueError, KeyError):
        tasks = []

    # Roots: each pane's shell, plus each running pueue job's process (child of pueued, same command).
    roots = {}
    for line in out["panes"].splitlines():
        pid, target = line.split(" ", 1)
        roots[pid] = target
    daemon = next((p for p, v in procs.items() if v[3].split(" ", 1)[0].endswith("pueued")), None)
    running = [t for t in tasks if "Running" in t["status"] and t["path"] in by_dir]
    children = [p for p, v in procs.items() if v[0] == daemon]
    if running and children:
        # Only pueued's few children need their full command line, to match them to a job.
        for line in run("ps", "-o", "pid=,args=", "-p", ",".join(children)).splitlines():
            pid, _, args = line.strip().partition(" ")
            for t in running:
                if t["command"] in args:
                    roots[pid] = by_dir[t["path"]]

    cpu, mem = {}, {}
    for pid, (ppid, c, rss, _) in procs.items():
        q, seen = pid, 0
        while q not in roots and q in procs and seen < 64:
            q, seen = procs[q][0], seen + 1
        if q in roots:
            w = roots[q]
            cpu[w] = cpu.get(w, 0) + c
            mem[w] = mem.get(w, 0) + rss

    # Worktree -> (group, place, text): building beats queued beats held.
    queued = {}
    for t in tasks:
        if "Queued" in t["status"]:
            queued.setdefault(t["group"], []).append(t)
    for g in queued.values():
        g.sort(key=lambda t: (-t["priority"], t["id"]))
    queue, jobs_by_path = {}, {}
    for t in tasks:
        s = next(iter(t["status"]))
        if s in ("Running", "Queued", "Stashed", "Paused"):
            jobs_by_path.setdefault(t["path"], []).append(t)
        if s == "Running":
            row = (
                0,
                0,
                f"{B}{M}⧗ building {ago(t['status']['Running']['start'], now)}",
            )
        elif s == "Queued":
            pos = queued[t["group"]].index(t) + 1
            row = (1, pos, f"{M}⧗ queued #{pos} {ago(t['created_at'], now)}")
        elif s == "Stashed":
            row = (4, 0, f"{M}⧗ held {ago(t['created_at'], now)}")
        else:
            continue
        if t["path"] not in queue or row < queue[t["path"]]:
            queue[t["path"]] = row

    rows = []
    for target, state, name, path in windows:
        session, index = target.rsplit(":", 1)
        dot = {"blocked": f"{RED}●{R}", "ready": f"{Y}●{R}", "working": "○"}.get(state, " ")
        c, kb = round(cpu.get(target, 0)), mem.get(target, 0)
        mb = kb // 1024
        mem_txt = f"{mb / 1024:.1f}G" if mb >= 1024 else f"{mb}M"
        branch = branch_of(path) or path.rsplit("/", 1)[-1]
        q = queue.get(path)
        if q:
            group, place, qtxt = q[0], q[1], q[2]
            visible = qtxt.split("⧗", 1)[1]
            qcol = f"{qtxt}{' ' * max(0, 15 - len(visible))}{R}"
        else:
            group = {"working": 2, "ready": 3, "blocked": 3}.get(state, 5)
            place, qcol = 0, " " * 17
        line = f"{target}\t{dot} {c:>5}% {mem_txt:>6}  {name[:36]:<36} {qcol} {branch}"
        key = {
            "cpu": (-c,),
            "mem": (-kb,),
            "window": (session, int(index)),
            "branch": (branch, session, int(index)),
        }.get(mode, (group, place, -c))
        rows.append((key, line))
    if keep:
        try:
            with open(ORDER_FILE) as f:
                order = {t: i for i, t in enumerate(f.read().split())}
        except OSError:
            order = {}
        rows.sort(key=lambda r: order.get(r[1].split("\t", 1)[0], len(order)))
    else:
        rows.sort(key=lambda r: r[0])
        os.makedirs(os.path.dirname(ORDER_FILE), exist_ok=True)
        with open(ORDER_FILE, "w") as f:
            f.write("\n".join(r[1].split("\t", 1)[0] for r in rows))

    def job_line(t, owner):
        s = next(iter(t["status"]))
        if s == "Running":
            what = f"{B}{M}building {ago(t['status']['Running']['start'], now)}{R}"
        elif s == "Queued":
            pos = queued[t["group"]].index(t) + 1
            ahead = sum(1 for o in tasks if o["group"] == t["group"] and "Running" in o["status"])
            what = f"{M}queued #{pos}{R}{D} · {pos - 1 + ahead} ahead · {ago(t['created_at'], now)}{R}"
        else:
            what = f"{M}{'held' if s == 'Stashed' else 'paused'}{R}{D} · {ago(t['created_at'], now)}{R}"
        text = (t.get("label") or t["command"]).split(" · ", 1)[-1][:70]
        return f"job:{t['id']}:{owner}\t  {D}└{R} #{t['id']:<3} {t['group']:<10} {what}  {D}{text}{R}"

    # Lane summary first (shown as a live header line), then each window with its jobs under it.
    lanes = []
    for g in sorted({t["group"] for t in tasks}):
        run_ = [t for t in tasks if t["group"] == g and "Running" in t["status"]]
        nq = sum(1 for t in tasks if t["group"] == g and "Queued" in t["status"])
        nh = sum(1 for t in tasks if t["group"] == g and "Stashed" in t["status"])
        if not (run_ or nq or nh):
            continue
        parts = [f"{B}{g}{R}"]
        if run_:
            parts.append(f"{M}building #{run_[0]['id']}{R} {D}{run_[0]['path'].rsplit('/', 1)[-1]}{R}")
        if nq:
            parts.append(f"{nq} queued")
        if nh:
            parts.append(f"{nh} held")
        lanes.append(" ".join(parts))
    print("lanes\t" + ("   ".join(lanes) if lanes else f"{D}queue empty{R}"))

    show_jobs = jobs_shown()
    shown = set()
    for _, line in rows:
        print(line)
        if not show_jobs:
            continue
        target = line.split("\t", 1)[0]
        path = next(w[3] for w in windows if w[0] == target)
        if by_dir.get(path) == target:
            for t in sorted(jobs_by_path.get(path, []), key=lambda t: t["id"]):
                print(job_line(t, target))
                shown.add(t["id"])
    for t in sorted(tasks, key=lambda t: t["id"]) if show_jobs else []:
        if t["id"] not in shown and next(iter(t["status"])) in ("Running", "Queued", "Stashed", "Paused"):
            print(job_line(t, "-").replace("└", "·", 1) + f"  {D}({t['path'].rsplit('/', 1)[-1]}, no window){R}")


if __name__ == "__main__":
    main()
