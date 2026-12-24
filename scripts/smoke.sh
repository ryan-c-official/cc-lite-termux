#!/data/data/com.termux/files/usr/bin/bash
# Smoke-test an installed cc-lite launcher.
#   smoke.sh [expected_version]
set -euo pipefail

PREFIX="${PREFIX:-/data/data/com.termux/files/usr}"
launcher="$PREFIX/bin/claude"
expected="${1:-}"

fail() { echo "smoke: $*" >&2; exit 1; }

[ -x "$launcher" ] || fail "launcher not found at $launcher"
version_out="$("$launcher" --version 2>&1)" || fail "claude --version failed: $version_out"
echo "claude --version: $version_out"
if [ -n "$expected" ]; then
  case "$version_out" in
    *"$expected"*) ;;
    *) fail "expected version $expected, got: $version_out" ;;
  esac
fi

"$launcher" --cc-version || fail "claude --cc-version failed"
help_out="$("$launcher" --help 2>&1 | head -n 5)"
[ -n "$help_out" ] || fail "claude --help produced no output"
echo "claude --help: ok"
echo "smoke: passed"
