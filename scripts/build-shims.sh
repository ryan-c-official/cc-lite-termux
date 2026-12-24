#!/data/data/com.termux/files/usr/bin/bash
# Build the four LD_PRELOAD shims for Termux/aarch64.
#
# Run inside Termux (or termux/termux-docker:aarch64) where `clang` and
# `ld.lld` exist. Compiling to an explicit .o and linking with ld.lld also
# works under proot/qemu, where clang's own temp-file path can fail.
set -euo pipefail

root="$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)"
PREFIX="${PREFIX:-/data/data/com.termux/files/usr}"
ROOT="${CC_LITE_ROOT:-$PREFIX/opt/cc-lite}"
CC="${CC:-clang}"
LINKER="${LINKER:-$PREFIX/bin/ld.lld}"
SKIP_LAUNCHER="${SKIP_LAUNCHER:-0}"
out="${1:-$root/shims}"

BINARY_DIR="$ROOT/versions/"
SHIM_PRELOAD="$ROOT/shims/uname.so:$ROOT/shims/resolv.so:$ROOT/shims/execpath.so"
TMPDIR_PATH="$PREFIX/tmp"
SSL_CERT_PATH="$PREFIX/etc/tls/cert.pem"
RESOLV_SRC="/etc/resolv.conf"
RESOLV_DST="$PREFIX/etc/resolv.conf"

case "$LINKER" in
  */*) [ -x "$LINKER" ] || { echo "build-shims: linker not found: $LINKER" >&2; exit 1; } ;;
  *) LINKER="$(command -v "$LINKER" || true)"; [ -n "$LINKER" ] || { echo "build-shims: linker not found" >&2; exit 1; } ;;
esac

build="$out/.build"
mkdir -p "$out" "$build"

compile_shim() {
  name="$1"
  shift
  # shellcheck disable=SC2086
  "$CC" -c -O2 -Wall -Wextra -Werror -fPIC -fno-stack-protector ${EXTRA_CFLAGS:-} "$@" \
    -o "$build/$name.o" "$root/shims/$name.c"
  "$LINKER" -shared -o "$out/$name.so" "$build/$name.o"
}

compile_shim uname -nostdlib -ffreestanding

compile_shim resolv -nostdlib -ffreestanding -fno-builtin \
  -DRESOLV_SRC="\"$RESOLV_SRC\"" -DRESOLV_DST="\"$RESOLV_DST\""

compile_shim execpath -nostdlib -ffreestanding -fno-builtin \
  -DBINARY_DIR="\"$BINARY_DIR\"" \
  -DSHIM_PRELOAD="\"$SHIM_PRELOAD\"" \
  -DTMPDIR_PATH="\"$TMPDIR_PATH\"" \
  -DSSL_CERT_PATH="\"$SSL_CERT_PATH\""

if [ "$SKIP_LAUNCHER" != 1 ]; then
  compile_shim launcher \
    -DBINARY_DIR="\"$BINARY_DIR\"" \
    -DSHIM_PRELOAD="\"$SHIM_PRELOAD\"" \
    -DTMPDIR_PATH="\"$TMPDIR_PATH\"" \
    -DSSL_CERT_PATH="\"$SSL_CERT_PATH\""
fi

rm -rf "$build"
echo "built shims in $out"
ls -l "$out"/*.so
