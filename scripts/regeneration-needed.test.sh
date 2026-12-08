#!/usr/bin/env bash
# Runs regeneration-needed.sh against a fake gh.
set -euo pipefail
script="$(cd "$(dirname "$0")" && pwd)/regeneration-needed.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

cat >"$tmp/gh" <<'FAKE'
#!/usr/bin/env bash
case "$1 $2" in
  "pr list") [ "$OPEN" != error ] || exit 1; echo "$OPEN" ;;
  "api repos/o/r/compare/main...chore/regenerate-spec") echo "$BEHIND" ;;
  *) echo "unexpected gh $*" >&2; exit 2 ;;
esac
FAKE
chmod +x "$tmp/gh"

failures=0
# check <name> <event> <open PRs> <commits behind> <expected output|fail>
check() {
  local got
  : >"$tmp/out"
  if PATH="$tmp:$PATH" EVENT_NAME="$2" OPEN="$3" BEHIND="$4" GH_REPO=o/r \
    GITHUB_OUTPUT="$tmp/out" "$script" >/dev/null 2>&1; then
    got=$(cat "$tmp/out")
  else
    got=fail
  fi
  if [ "$got" = "$5" ]; then
    echo "ok - $1"
  else
    echo "not ok - $1: got '$got', want '$5'"
    failures=$((failures + 1))
  fi
}

check "a spec dispatch always regenerates" repository_dispatch 0 0 needed=true
check "a manual run always regenerates" workflow_dispatch 0 0 needed=true
check "a push with the PR behind regenerates" push 1 2 needed=true
check "the schedule with the PR behind regenerates" schedule 1 1 needed=true
check "a push with the PR up to date does nothing" push 1 0 needed=false
check "a push with no open PR does nothing" push 0 3 needed=false
check "a failed lookup fails the run" push error 0 fail

[ "$failures" = 0 ]
