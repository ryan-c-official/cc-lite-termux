# cc-lite-termux

Claude Code on Android, in a terminal app, without a desktop and without proot. One command installs it. A launcher keeps it patched and tells you when upstream moves. If 350 MB is too much, there's a 22 MB lane that runs the last JavaScript build.

## Install

Open Termux (the F-Droid or GitHub build, not Play) and run:

```bash
curl -fsSL https://raw.githubusercontent.com/ryan-c-official/cc-lite-termux/main/install.sh | bash
claude
```

You need a 64-bit phone and Android 8 or newer. The installer adds the glibc packages Termux needs, pulls Anthropic's own binary, checks its checksum against Anthropic's manifest, and patches it locally. Nothing from Anthropic is redistributed here.

## How big is it, really

Claude Code ships as a single native binary, built with Bun and linked against glibc. The current linux-arm64 build is about 350 MB. There is no Android build, which is why the usual `npm i -g @anthropic-ai/claude-code` fails in Termux.

So there are two lanes. The default one downloads that 350 MB binary and makes it run. Nothing about that size goes away. You get current Claude Code and all of its features.

The other lane is the interesting one for small devices:

```bash
curl -fsSL https://raw.githubusercontent.com/ryan-c-official/cc-lite-termux/main/install.sh | CC_LITE_LANE=js bash
```

That installs `@anthropic-ai/claude-code@2.1.112`, the last release that was plain JavaScript, with the vendored ripgrep trimmed to aarch64. About 22 MB of code, plus Node.js from Termux. It's from April 2026, it doesn't get security fixes, and Anthropic may stop honoring it at any point. I still think it's worth having, because it's the only version that doesn't need glibc tricks and the only one that fits on a phone that's already low on storage.

This repo's own releases are only a few hundred kilobytes. They contain a launcher, four small preload shims, and the installer.

## What the launcher does

Before starting Claude it checks, once a day, whether a newer Claude Code is out. If there is one, you get a single line telling you to run `claude --update-now`. The check has a five second timeout and fails silently, so a plane or a dead network won't hang your terminal.

```bash
claude --update-now     # fetch, patch, smoke test, swap
claude --cc-version     # which cc-lite release installed this
claude --cc-lane        # native or js
claude --cc-rollback    # go back to the previous version
```

Updates are staged in a temporary directory, tested with `claude --version`, then moved into place. The old build sticks around as `previous` until you roll forward again. Run `CC_LITE_UPDATE_DEBUG=1 claude` if you want to see the check's failures instead of silence.

Under the hood it sets three things so Claude behaves on Android: a `uname` shim that tells Bun the kernel is older than 5.11 (it crashes on `epoll_pwait2` otherwise), a resolver shim pointing at Termux's `resolv.conf`, and an exec-path shim so the `grep` and `find` forms re-enter through the launcher. It also points `TMPDIR` at the Termux prefix, because `/tmp` doesn't exist here.

The `~/.claude/settings.json` gets two keys merged in: `autoUpdates: false`, or Anthropic's own updater will replace the patched binary with a stock one, and an `LD_PRELOAD` line so the bionic shell shim keeps catching Claude's tool re-execs for child processes.

## Pointing it at another endpoint

`cc-switch` is installed alongside the launcher. It stores profiles in `~/.config/cc-lite/profiles/` and writes the active one to `active.env`, which the launcher sources before starting Claude. No shell reload, no editing `settings.json`, and switching only affects new `claude` launches.

```bash
cc-switch add work --base-url https://gateway.example.com --token @WORK_TOKEN --model claude-sonnet-4-5
cc-switch use work
cc-switch test            # one request to check endpoint and credentials
cc-switch list
cc-switch off             # back to Anthropic's endpoint
```

Profiles are plain `KEY=VALUE` files (`ANTHROPIC_BASE_URL`, `ANTHROPIC_AUTH_TOKEN`, `ANTHROPIC_API_KEY`, `ANTHROPIC_MODEL`, the `ANTHROPIC_DEFAULT_*_MODEL` trio, and a few others). A value of `@NAME` reads `$NAME` from the environment at launch instead of storing the secret. `cc-switch add` without flags asks for each field. Because the launcher replaces every managed `ANTHROPIC_*` variable, a profile can't accidentally inherit a stale key from your shell.

## Things that don't work

The MCP browser bridge writes to a hardcoded `/tmp` socket. Termux has no writable `/tmp`, so that one feature stays broken (upstream issue #15637). Everything else is fine.

Signing in is your own account. A Claude subscription or an Anthropic API key both work the same as on a desktop.

## How updates get built

A GitHub Action wakes up every six hours and reads Anthropic's release manifest. When the upstream version changes, it builds the shims, runs the installer in a Termux docker container, runs `claude --version`, signs the artifact, and makes a release. The launch check reads the latest release tag. No binaries are stored in the repo or attached to releases; the installer always fetches from Anthropic.

## Credits

The ELF patch trick and the shim list come from gtbuchanan's claude-code-termux. ferrumclaudepilgrim's claude-code-android showed that the launcher itself should handle updates with a crash check and a rollback. The CI layout and the update-check policy are lifted from wallentx's antigravity-cli-termux.

MIT for this repo's code. Claude Code is Anthropic's, under their terms. This project isn't affiliated with or endorsed by Anthropic.
