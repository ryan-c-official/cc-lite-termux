#!/data/data/com.termux/files/usr/bin/bash
# Run INSIDE termux/termux-docker:aarch64 by CI (or by a developer with proot).
# Packages are already installed by the caller; this builds the shims, installs
# from the local release tarball, and exercises the launcher.
#
#   termux/smoke-install.sh <tarball> <expected-version> [lane]
set -euo pipefail

root="$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)"
tarball="${1:?usage: smoke-install.sh <tarball> <expected-version> [lane]}"
expected="${2:?expected version}"
lane="${3:-native}"

export PREFIX="${PREFIX:-/data/data/com.termux/files/usr}"
export HOME="${HOME:-/data/data/com.termux/files/home}"
export TMPDIR="$PREFIX/tmp"
mkdir -p "$TMPDIR"

echo "== building shims (lane=$lane)"
bash "$root/scripts/build-shims.sh" "$root/shims"

echo "== running installer from local tarball"
CC_LITE_TARBALL="$tarball" CC_LITE_LANE="$lane" bash "$root/install.sh"

echo "== verifying"
bash "$root/scripts/smoke.sh" "$expected"

if [ "$lane" = native ]; then
  echo "== launcher flags"
  "$PREFIX/bin/claude" --cc-version
  "$PREFIX/bin/claude" --cc-lane
  "$PREFIX/bin/claude" --update-now
  ls -l "$PREFIX/opt/cc-lite/versions"
fi
