#!/data/data/com.termux/files/usr/bin/bash
# Report the latest upstream Claude Code version and whether a release exists.
#   check-version.sh            print the upstream version
#   check-version.sh --release  print "needs_release=true|false" and the version
set -euo pipefail

REPO="${CC_LITE_REPO:-ryan-c-official/cc-lite-termux}"
UPSTREAM="https://downloads.claude.ai/claude-code-releases"

latest="$(curl --max-time 20 -fsSL "$UPSTREAM/latest" | tr -d '[:space:]')"
[ -n "$latest" ] || { echo "check-version: could not read $UPSTREAM/latest" >&2; exit 1; }

if [ "${1:-}" != "--release" ]; then
  echo "$latest"
  exit 0
fi

needs=true
if command -v gh >/dev/null 2>&1 && gh release view "v$latest" --repo "$REPO" >/dev/null 2>&1; then
  needs=false
fi
echo "version=$latest"
echo "needs_release=$needs"
