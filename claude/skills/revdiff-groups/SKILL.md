---
name: revdiff-groups
description: Split the changes into groups of related files that the user reviews one at a time in revdiff (prefix+C-v in tmux), each with a short explanation on revdiff's `i` key; then answer the notes they send back. Use when they ask to review changes in groups, "walk me through the changes", "review groups", "next group", or send "Address my revdiff notes …".
---

# Grouped revdiff review

You save the groups; the user opens them when they want. prefix+C-v (nvim `<leader>rg`)
opens the next group in a floating pane over their pane, in this tmux window. When they
close it, their notes are sent to this Claude as "Address my revdiff notes (…):" followed
by the notes, or "… in <file>" when they are long. `revdiff-group` is on PATH (source
`~/.config/tmux/`).

## 1. Plan the groups

- List what changed: `git status --short`, plus `git diff --stat <base>` on a branch.
- Split it into 2–6 groups of related files, in the order they read best. Put every
  changed file in exactly one group. Leave out the user's unrelated work and say so.

## 2. Write each group's description

One plain-text file per group in the scratchpad. revdiff shows it on `i`, unrendered,
so write for a terminal about 90 columns wide:

- A title line, then one or two lines on what changed and why.
- Tables: write rows as `a|b|c` and align them with `column -t -s'|'`, with a `─` rule
  under the header row. No markdown pipes, `**bold**` or headings with `#`.
- End with what to check and what you tested (or did not). The key hints are added for you.

## 3. Save the groups

```bash
revdiff-group -C <worktree> --clear
revdiff-group -C <worktree> --add --label "tmux @here" --description-file <file> -- path/a path/b
```

`--add` once per group, in order; paths are from the worktree root. Then show the plan in
chat as a table (#, title, files) and tell the user prefix+C-v opens the next group. Don't
open groups yourself: the float takes over their window. Only when they ask in chat
("next", "open 2", "open again"): `revdiff-group -C <worktree> --open [N]`.
`--list` shows which groups they have reviewed.

## 4. Handle the notes

Each note is `## path:LINE (+/-)` or `## path (file-level)`, then the comment. Answer
questions in chat; make requested changes and say what changed. Don't commit until every
group is through, unless the user asks. When the review is over, run `--clear`.
