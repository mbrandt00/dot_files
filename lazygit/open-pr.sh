#!/usr/bin/env bash
# lazygit `o` on a branch: open its existing MR/PR in the browser, else the page to create one.
# GitLab remotes (work only) go through glab and open in Brave's Work profile, like tmux-fingers;
# everything else goes through gh and the default browser. Usage: open-pr.sh <branch>
set -euo pipefail
branch=$1
remote=$(git config "branch.$branch.remote" 2>/dev/null || echo origin)
url=$(git remote get-url "$remote")

if [[ $url == *gitlab* ]]; then
  export BROWSER="$HOME/.config/tmux/brave-work.sh"
  glab mr view "$branch" --web 2>/dev/null ||
    glab mr create --source-branch "$branch" --fill --push=false --web
else
  gh pr view "$branch" --web 2>/dev/null ||
    gh pr create --head "$branch" --web
fi
