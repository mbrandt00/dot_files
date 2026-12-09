# Claude Code config

Generic hooks, agents, skills, mods and the profile router, symlinked into `~/.claude`
(work) and `~/.claude-personal` (personal).

Private config (personal settings, org-specific hooks) lives in a separate private repo,
cloned into `private/`, which this repo ignores:

```sh
git clone git@github.com:mbrandt00/dot_files.git ~/.config
git clone git@github.com:mbrandt00/claude-private.git ~/.config/claude/private
```

Nothing org- or employer-specific goes in this repo: it is public.
