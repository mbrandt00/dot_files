#!/bin/bash
#
# remove-worktree-caches.sh <worktree_name> <primary_worktree_path>
#
# Worktrunk post-remove hook (~/.config/worktrunk/config.toml). Deletes the
# removed worktree's custom -derivedDataPath caches
# (~/Library/Caches/*-DD/<worktree_name>-*), which prune-derived-data.sh never
# deletes as orphans because they carry no WorkspacePath, then runs the orphan
# sweep for Xcode's own DerivedData.
#
# A cache named <name>-<suffix> is kept when a live worktree's name is a longer
# match (removing Bravissimo-foo must not touch Bravissimo-foo-bar-sim).
set -uo pipefail

name="${1:-}"
primary="${2:-}"
[ -n "$name" ] && [ -d "$primary" ] || exit 0
# A manual `wt hook post-remove` in the primary worktree passes its own name.
[ "$name" = "$(basename "$primary")" ] && exit 0

live=$(git -C "$primary" worktree list --porcelain | sed -n 's/^worktree //p' | xargs -n1 basename)

for d in "$HOME"/Library/Caches/*-DD/"$name"-*; do
	[ -d "$d" ] || continue
	base=$(basename "$d")
	keep=0
	for w in $live; do
		[ "${#w}" -gt "${#name}" ] || continue
		case "$base" in "$w"-*) keep=1 ;; esac
	done
	[ "$keep" = 1 ] && continue
	echo "removing $d"
	rm -rf "$d"
done

"$(dirname "$0")/prune-derived-data.sh" --apply --quiet
