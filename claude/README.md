# Claude Code config

Generic hooks, agents, skills, mods and the profile router, symlinked into `~/.claude`
(work) and `~/.claude-personal` (personal).

`personal/settings.json` is a copy of `~/.claude-personal/settings.json` without
`autoMode.environment`, which stays on the machine. Refresh it with `./sync-settings.sh`;
restore with `cp personal/settings.json ~/.claude-personal/settings.json`.

This repo is public: nothing org- or employer-specific, and no secrets. Work-profile
settings stay untracked.
