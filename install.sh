#!/data/data/com.termux/files/usr/bin/bash
# cc-lite-termux installer.
#
#   curl -fsSL https://raw.githubusercontent.com/ryan-c-official/cc-lite-termux/main/install.sh | bash
#
# Env:
#   CC_LITE_LANE=native|js   default native (full Claude Code) or js (2.1.112, ~22 MB)
#   CC_LITE_VERSION=X.Y.Z    pin the upstream Claude Code version
#   CC_LITE_REPO=owner/repo  override the release repo
#   CC_LITE_TARBALL=path     use a local release tarball (testing / offline)
#   CC_LITE_SKIP_SMOKE=1     skip the final launch smoke test
set -euo pipefail

PREFIX="${PREFIX:-/data/data/com.termux/files/usr}"
HOME="${HOME:-/data/data/com.termux/files/home}"
ROOT="${CC_LITE_ROOT:-$PREFIX/opt/cc-lite}"
STATE="${CC_LITE_STATE:-$PREFIX/var/lib/cc-lite}"
REPO="${CC_LITE_REPO:-${CC_LITE_UPDATE_REPO:-ryan-c-official/cc-lite-termux}}"
LANE="${CC_LITE_LANE:-native}"
JS_VERSION="2.1.112"

say() { printf 'cc-lite: %s\n' "$*"; }
die() { printf 'cc-lite: %s\n' "$*" >&2; exit 1; }

# --- 0. Environment checks ---------------------------------------------------
[ "$(uname -m)" = aarch64 ] || die "cc-lite only supports aarch64; this is $(uname -m)"
[ -d "$PREFIX" ] || die "no TERMUX PREFIX found at $PREFIX - run this inside Termux"
command -v pkg >/dev/null 2>&1 || die "pkg not found - run this inside Termux (F-Droid or GitHub build)"
[ -n "${TERMUX_VERSION:-}" ] || say "TERMUX_VERSION is unset; continuing anyway"

case "$LANE" in
  native|js) ;;
  *) die "CC_LITE_LANE must be native or js (got: $LANE)" ;;
esac

TMP="$PREFIX/tmp"
mkdir -p "$TMP" "$STATE/tmp" "$ROOT/bin" "$ROOT/shims" "$ROOT/scripts" "$ROOT/versions"
export TMPDIR="$TMP"

# --- 1. Packages -------------------------------------------------------------
PKG_SKIP="${CC_LITE_SKIP_PKG:-0}"
if [ "$PKG_SKIP" != 1 ]; then
  stamp="$STATE/.apt-updated"
  if [ ! -f "$stamp" ] || [ $(( $(date +%s) - $(date -r "$stamp" +%s 2>/dev/null || printf 0) )) -gt 86400 ]; then
    say "updating package lists"
    yes | pkg update >/dev/null 2>&1 || true
    date +%s >"$stamp" 2>/dev/null || true
  fi

  say "installing Termux packages"
  if ! pkg install -y glibc-repo >/dev/null 2>&1; then
    die "could not install glibc-repo. If you are using the Play Store build of Termux, switch to the F-Droid or GitHub release: it has no glibc packages."
  fi
  pkg install -y glibc-runner patchelf-glibc jq curl tar coreutils >/dev/null 2>&1 \
    || die "could not install glibc-runner/patchelf-glibc/jq/curl/tar/coreutils"
  if [ "$LANE" = js ]; then
    pkg install -y nodejs-lts >/dev/null 2>&1 || die "could not install nodejs-lts"
  fi
fi

# --- 2. Put the launcher, shims and scripts in place -------------------------
tmpdl="$(mktemp -d "$STATE/tmp/install.XXXXXX")"
cleanup() { rm -rf "$tmpdl"; }
trap cleanup EXIT

if [ -n "${CC_LITE_TARBALL:-}" ] && [ -f "${CC_LITE_TARBALL}" ]; then
  tarball="$CC_LITE_TARBALL"
  say "using local release tarball: $tarball"
else
  say "fetching the latest cc-lite release"
  meta="$tmpdl/release.json"
  curl --max-time 30 -fsSL "https://api.github.com/repos/$REPO/releases/latest" -o "$meta" \
    || die "could not read $REPO releases"
  asset_url="$(jq -r '.assets[]? | select(.name | test("^cc-lite-.*\\.tar\\.gz$")) | .browser_download_url' "$meta" | head -n 1)"
  digest="$(jq -r '.assets[]? | select(.name | test("^cc-lite-.*\\.tar\\.gz$")) | (.digest // empty)' "$meta" | head -n 1)"
  [ -n "$asset_url" ] || die "no cc-lite release tarball found in $REPO"
  tarball="$tmpdl/cc-lite.tar.gz"
  curl --proto '=https' --tlsv1.2 -fsSL --retry 3 -o "$tarball" "$asset_url" || die "could not download $asset_url"
  if [ -n "$digest" ]; then
    got="$(sha256sum "$tarball" | awk '{print $1}')"
    [ "$digest" = "sha256:$got" ] || die "release tarball digest mismatch (expected $digest, got sha256:$got)"
  fi
fi

tar -xzf "$tarball" -C "$ROOT"
[ -f "$ROOT/bin/cc-lite" ] || die "release tarball did not contain bin/cc-lite"
chmod 0755 "$ROOT/bin/cc-lite" "$ROOT/scripts/"* 2>/dev/null || true
chmod 0644 "$ROOT/shims/"*.so 2>/dev/null || true
for s in uname.so resolv.so execpath.so; do
  [ -f "$ROOT/shims/$s" ] || die "release tarball is missing shims/$s"
done

install -m 0755 "$ROOT/bin/cc-lite" "$PREFIX/bin/claude"
ln -sfn claude "$PREFIX/bin/cc-lite"
if [ -f "$ROOT/bin/cc-switch" ]; then
  install -m 0755 "$ROOT/bin/cc-switch" "$PREFIX/bin/cc-switch"
fi

# --- 3. Native settings -------------------------------------------------------
merge_settings() {
  settings="${CLAUDE_CODE_SETTINGS:-$HOME/.claude/settings.json}"
  shim="$ROOT/shims/launcher.so"
  termux_exec=""
  for p in "$PREFIX/lib/libtermux-exec-ld-preload.so" "$PREFIX/lib/libtermux-exec.so"; do
    if [ -f "$p" ]; then termux_exec="$p"; break; fi
  done
  preload="$shim"
  [ -n "$termux_exec" ] && preload="$shim:$termux_exec"
  mkdir -p "$(dirname "$settings")"
  if [ ! -e "$settings" ]; then
    printf '{}\n' >"$settings"
  fi
  if ! ( : >>"$settings" ) 2>/dev/null; then
    say "warning: $settings is not writable; add these yourself:"
    printf '  "autoUpdates": false\n  "env.LD_PRELOAD": "%s"\n' "$preload"
    return 0
  fi
  tmpjson="$tmpdl/settings.json"
  if jq --arg preload "$preload" \
    '.autoUpdates = false | .env = ((.env // {}) + {LD_PRELOAD: $preload})' \
    "$settings" >"$tmpjson" 2>/dev/null; then
    cat "$tmpjson" >"$settings"
  else
    say "warning: could not parse $settings; set autoUpdates=false and env.LD_PRELOAD=$preload by hand"
  fi
}

# --- 4. Install the selected lane --------------------------------------------
install_js_lane() {
  say "installing the js lane (claude $JS_VERSION, ~22 MB)"
  meta="$tmpdl/npm.json"
  curl --max-time 30 -fsSL "https://registry.npmjs.org/@anthropic-ai/claude-code/$JS_VERSION" -o "$meta" \
    || die "could not read the npm registry metadata for $JS_VERSION"
  url="$(jq -r '.dist.tarball' "$meta")"
  integrity="$(jq -r '.dist.integrity' "$meta")"
  tgz="$tmpdl/claude-code-$JS_VERSION.tgz"
  curl --proto '=https' --tlsv1.2 -fsSL --retry 3 -o "$tgz" "$url" || die "could not download $url"
  got_b64="sha512-$(node -e 'const c=require("crypto"),f=require("fs");process.stdout.write(c.createHash("sha512").update(f.readFileSync(process.argv[1])).digest("base64"))' "$tgz")"
  [ "$got_b64" = "$integrity" ] || die "npm tarball integrity mismatch"
  tree="$tmpdl/js"
  mkdir -p "$tree"
  tar -xzf "$tgz" -C "$tree"
  pkgdir="$tree/package"
  [ -f "$pkgdir/cli.js" ] || die "unexpected npm tarball layout"

  dest="$ROOT/versions/$JS_VERSION"
  rm -rf "$dest"
  mkdir -p "$dest/vendor"
  cp "$pkgdir/cli.js" "$pkgdir/package.json" "$dest/"
  if [ -d "$pkgdir/vendor/ripgrep" ]; then
    mkdir -p "$dest/vendor/ripgrep"
    cp -R "$pkgdir/vendor/ripgrep/arm64-linux" "$dest/vendor/ripgrep/"
    [ -f "$pkgdir/vendor/ripgrep/COPYING" ] && cp "$pkgdir/vendor/ripgrep/COPYING" "$dest/vendor/ripgrep/"
  fi
  if [ -d "$pkgdir/vendor/seccomp" ]; then
    mkdir -p "$dest/vendor/seccomp"
    cp -R "$pkgdir/vendor/seccomp/arm64" "$dest/vendor/seccomp/"
  fi
  for extra in LICENSE NOTICE README.md; do
    [ -f "$pkgdir/$extra" ] && cp "$pkgdir/$extra" "$dest/"
  done
  printf '%s\n' "$JS_VERSION" >"$dest/VERSION"
  printf 'js\n' >"$ROOT/lane"
  ln -sfn "$JS_VERSION" "$ROOT/versions/current"
  rm -f "$ROOT/versions/previous"

  if [ "${CC_LITE_SKIP_SMOKE:-0}" != 1 ]; then
    out="$(cd "$dest" && node cli.js --version 2>&1 || true)"
    case "$out" in
      *"$JS_VERSION"*) say "smoke test ok: $out" ;;
      *) die "js lane smoke test failed: ${out:-no output}" ;;
    esac
  fi
  say "js lane installed: claude $JS_VERSION (Node.js $(node -v 2>/dev/null || echo '?'))"
}

if [ "$LANE" = js ]; then
  install_js_lane
else
  merge_settings
  say "installing claude (native linux-arm64 binary from Anthropic)"
  CC_LITE_VERSION="${CC_LITE_VERSION:-}" \
  CC_LITE_SKIP_SMOKE="${CC_LITE_SKIP_SMOKE:-0}" \
  CC_LITE_UPDATE_REPO="$REPO" \
    "$ROOT/scripts/cc-lite-update" --bootstrap || die "claude install failed"
fi

# --- 5. Symlink Anthropic's native-install path -------------------------------
local_bin="$HOME/.local/bin"
mkdir -p "$local_bin"
if [ ! -e "$local_bin/claude" ] || [ -L "$local_bin/claude" ]; then
  ln -sfn "$PREFIX/bin/claude" "$local_bin/claude"
fi

# --- 6. Smoke ----------------------------------------------------------------
if [ "${CC_LITE_SKIP_SMOKE:-0}" != 1 ]; then
  say "checking the launcher"
  "$PREFIX/bin/claude" --version || die "claude --version failed. Try the small lane: CC_LITE_LANE=js"
fi

say "installed: $("$PREFIX/bin/claude" --cc-version 2>/dev/null || printf 'claude')"
say "run: claude"
