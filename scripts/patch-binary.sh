#!/data/data/com.termux/files/usr/bin/bash
# Point a Claude Code binary at Termux's glibc loader.
# usage: patch-binary.sh <binary> [loader]
set -euo pipefail

PREFIX="${PREFIX:-/data/data/com.termux/files/usr}"
bin="${1:?usage: patch-binary.sh <binary> [loader]}"
loader="${2:-$PREFIX/glibc/lib/ld-linux-aarch64.so.1}"
patchelf="${PATCHELF:-$PREFIX/glibc/bin/patchelf}"

[ -f "$bin" ] || { echo "patch-binary: $bin not found" >&2; exit 1; }
[ -f "$patchelf" ] || { echo "patch-binary: patchelf not found at $patchelf" >&2; exit 1; }
[ -f "$loader" ] || { echo "patch-binary: glibc loader not found at $loader" >&2; exit 1; }

LD_PRELOAD='' "$patchelf" --set-interpreter "$loader" "$bin"
echo "patched $(basename "$bin"): interpreter -> $loader"
