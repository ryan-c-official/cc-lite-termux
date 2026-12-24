# Installation

## Requirements

- Termux from F-Droid or GitHub (the Play Store build has no glibc packages)
- aarch64 device
- Android 8 or newer
- about 400 MB free for the native lane, or about 150 MB with Node for the js lane

## Default install

```bash
curl -fsSL https://raw.githubusercontent.com/ryan-c-official/cc-lite-termux/main/install.sh | bash
```

The installer:

1. checks the architecture and Termux build,
2. installs `glibc-repo`, `glibc-runner`, `patchelf-glibc`, `jq`, `curl`, `tar`, `coreutils`,
3. downloads the latest cc-lite release tarball (launcher + shims) and verifies its sha256,
4. downloads the `linux-arm64` Claude Code binary from Anthropic, verifies it against Anthropic's manifest,
5. patches only the ELF interpreter to point at `$PREFIX/glibc/lib/ld-linux-aarch64.so.1`,
6. merges `autoUpdates: false` and `env.LD_PRELOAD` into `~/.claude/settings.json`,
7. runs `claude --version`.

## Environment variables

| Variable | Meaning |
|---|---|
| `CC_LITE_LANE` | `native` (default) or `js` |
| `CC_LITE_VERSION` | pin an upstream Claude Code version |
| `CC_LITE_TARBALL` | install from a local release tarball |
| `CC_LITE_SKIP_SMOKE` | set to `1` to skip the final smoke test |
| `CC_LITE_UPDATE_REPO` | override the repo releases are read from |
| `CC_LITE_NO_UPDATE` | set to `1` to disable the daily version check |
| `CC_LITE_UPDATE_DEBUG` | set to `1` to log update-check failures |

## The js lane

```bash
curl -fsSL https://raw.githubusercontent.com/ryan-c-official/cc-lite-termux/main/install.sh | CC_LITE_LANE=js bash
```

Installs `@anthropic-ai/claude-code@2.1.112` (pure JavaScript, from April 2026) with only the aarch64 ripgrep and seccomp binaries kept. Needs `nodejs-lts`. No patchelf, no glibc.

## Where things go

```
$PREFIX/opt/cc-lite/bin/cc-lite      launcher
$PREFIX/opt/cc-lite/shims/*.so       preload shims
$PREFIX/opt/cc-lite/versions/<ver>/  patched claude binary (or cli.js)
$PREFIX/opt/cc-lite/versions/current symlink to the active version
$PREFIX/opt/cc-lite/versions/previous
$PREFIX/var/lib/cc-lite/             state, logs, update lock
$PREFIX/bin/claude                   symlink to the launcher
```
