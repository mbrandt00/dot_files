#!/bin/bash
#
# dedupe-source-packages.sh — share identical SwiftPM checkouts between
# DerivedData roots with APFS clones.
#
# Every worktree's DerivedData resolves its own SourcePackages/ (about 3 GB for
# Bravissimo, the same files in every root). `jdupes -B` replaces identical
# files with copy-on-write clones: paths, mtimes and build settings stay as they
# were, so builds don't change; each root relinks once (about 3 s) on its next
# build. Measured 2026-12-04: 12 roots, 27.4 GB freed in 6 min
# (Bravissimo docs/ios-build-loop.md, "Shared package checkouts").
#
# Sharing lasts until a resolve rewrites a checkout, and new roots arrive as
# full copies, so the weekly prune job runs this after pruning.
#
#   dedupe-source-packages.sh            # report duplicates only
#   dedupe-source-packages.sh --apply    # clone them
#
# Skips the run while any xcodebuild is running (a resolve may be writing).
#
set -uo pipefail

JDUPES="${JDUPES:-/opt/homebrew/bin/jdupes}"
DD="${DERIVED_DATA_DIR:-$HOME/Library/Developer/Xcode/DerivedData}"
CACHES="${CACHES_DIR:-$HOME/Library/Caches}"
APPLY=0
[[ ${1:-} == --apply ]] && APPLY=1

[[ -x $JDUPES ]] || { echo "dedupe: $JDUPES not installed (brew install jdupes); skipping"; exit 0; }
if pgrep -x xcodebuild >/dev/null; then
	echo "dedupe: xcodebuild is running; skipping this run"
	exit 0
fi

dirs=()
for d in "$DD"/*/SourcePackages "$CACHES"/*-DD/*/SourcePackages "$CACHES"/Bravissimo-BuildCache/packages/*; do
	[[ -d $d ]] && dirs+=("$d")
done
if ((${#dirs[@]} < 2)); then
	echo "dedupe: fewer than two SourcePackages dirs; nothing to do"
	exit 0
fi

free_mb() { df -m /System/Volumes/Data 2>/dev/null | awk 'NR==2 {print $4}'; }

echo "dedupe: ${#dirs[@]} SourcePackages dirs"
if ((APPLY)); then
	before=$(free_mb)
	# Read-only files (git objects) can't be cloned over; jdupes reports and skips them.
	"$JDUPES" -rBq "${dirs[@]}" 2>&1 | grep -v -E 'read-only file, not linking|^-//->' | tail -5
	echo "dedupe: freed $(( $(free_mb) - before )) MB"
else
	"$JDUPES" -rmq "${dirs[@]}"
fi
