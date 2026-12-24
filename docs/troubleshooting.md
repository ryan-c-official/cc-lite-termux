# Troubleshooting

## `claude --version` fails right after install

Run `CC_LITE_UPDATE_DEBUG=1 claude --update-now` to see the download and patch steps. If the native lane keeps failing, try the small lane:

```bash
CC_LITE_LANE=js bash <(curl -fsSL https://raw.githubusercontent.com/ryan-c-official/cc-lite-termux/main/install.sh)
```

## `pkg install glibc-repo` fails

You are on the Play Store build of Termux. It has no glibc packages and its target SDK blocks executing the glibc loader. Uninstall it and use the F-Droid or GitHub APK.

## `invalid ELF header` or a crash at startup

Check that `claude --cc-version` reports a version and that `~/.claude/settings.json` still has `autoUpdates: false`. A manual `npm i -g @anthropic-ai/claude-code` or Anthropic's own updater can replace the patched binary with a stock one.

```bash
claude --cc-rollback
```

## DNS hangs, WebFetch times out

The resolver shim redirects `/etc/resolv.conf` to `$PREFIX/etc/resolv.conf`. If that file is missing, create it:

```bash
printf 'nameserver 8.8.8.8\n' > "$PREFIX/etc/resolv.conf"
```

## `grep`/`find` inside the Bash tool fail

Those tools re-exec through the launcher shim. Verify the shim is present and referenced:

```bash
ls -l "$PREFIX/opt/cc-lite/shims/launcher.so"
jq '.env.LD_PRELOAD' ~/.claude/settings.json
```

The value should start with `$PREFIX/opt/cc-lite/shims/launcher.so`.

## Browser MCP tools do not work

Known limitation: the browser bridge hardcodes a `/tmp` socket and Termux has no writable `/tmp` (upstream issue #15637).

## Update checks hang or print nothing

That is expected offline. The check is capped at five seconds and silent unless `CC_LITE_UPDATE_DEBUG=1`.
