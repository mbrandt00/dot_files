#!/usr/bin/env bash
# Brave's Work profile, as a single-command $BROWSER (mise sso, glab, the artifact-pages skill).
exec "$(dirname "$(realpath "$0")")/brave-open" --work "$@"
