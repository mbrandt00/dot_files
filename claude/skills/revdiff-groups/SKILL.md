---
name: revdiff-groups
description: Walk the user through changes in revdiff, one group of related files at a time, each with a short explanation on revdiff's `i` key; then answer the notes they leave. Use when they ask to review changes in groups, "walk me through the changes", "review groups", "next group", or send "Address my revdiff annotations in …".
---

# Grouped revdiff review

Each group opens in a floating pane over this Claude pane (`revdiff-group`, on PATH,
source `~/.config/tmux/`). It stays in this tmux window. When the user closes it, their
notes are pasted into this input box as "Address my revdiff annotations in <file> …".

## 1. Plan the groups

- List what changed: `git status --short`, plus `git diff --stat <base>` on a branch.
- Split it into 2–6 groups of related files, in the order they read best. Put every
  changed file in exactly one group. Leave out the user's unrelated work and say so.
- Show the plan in chat as a table (#, title, files) and ask them to say **go**.

## 2. Write each group's description

One plain-text file per group in the scratchpad. revdiff shows it on `i`, unrendered,
so write for a terminal about 90 columns wide:

- A title line, then one or two lines on what changed and why.
- Tables: write rows as `a|b|c` and align them with `column -t -s'|'`, with a `─` rule
  under the header row. No markdown pipes, `**bold**` or headings with `#`.
- End with what to check and what you tested (or did not).

## 3. Open one group at a time

```bash
revdiff-group -C <worktree> --label "2/4 tmux @here" --description-file <file> -- path/a path/b
```

Open the next group only when the user says **next** or **go**. The pane takes over
their window, so never open two at once or open one unasked.

## 4. Handle the notes

The notes file has `## path:LINE (+/-)` or `## path (file-level)`, then the comment.
Answer questions in chat; make requested changes and say what changed. Then offer the
next group. Don't commit until every group is through, unless the user asks.
