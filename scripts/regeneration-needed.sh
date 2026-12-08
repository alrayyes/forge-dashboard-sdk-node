#!/usr/bin/env bash
# Decides whether regenerate.yml has work to do and writes needed=true|false
# to $GITHUB_OUTPUT.
#
# A spec dispatch or a manual run always regenerates. A push to main or the
# schedule only does when the open regeneration pull request is behind main:
# auto-merge waits forever on a branch that is behind, and regenerating from
# current main both updates it and avoids conflicts.
set -euo pipefail

: "${EVENT_NAME:?}" "${GH_REPO:?}" "${GITHUB_OUTPUT:?}"
branch=chore/regenerate-spec

needed=true
case "$EVENT_NAME" in
  push | schedule)
    # A fork's branch of the same name is not ours.
    open=$(gh pr list --head "$branch" --base main --state open \
      --json isCrossRepository --jq '[.[] | select(.isCrossRepository | not)] | length')
    if [ "$open" = 0 ]; then
      needed=false
    else
      behind=$(gh api "repos/$GH_REPO/compare/main...$branch" --jq .behind_by)
      [ "$behind" != 0 ] || needed=false
    fi
    ;;
esac

echo "needed=$needed" >>"$GITHUB_OUTPUT"
