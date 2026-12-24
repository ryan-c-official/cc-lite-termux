# Security

This project ships only its own shell scripts and small C shims.

- Claude Code is downloaded directly from `downloads.claude.ai` at install or update time.
- The download's sha256 is verified against Anthropic's own per-version `manifest.json` before anything is executed.
- The only modification to the binary is the ELF interpreter header, set with `patchelf` so Termux's glibc loader can exec it. The binary contents are untouched.
- No Claude Code binary is committed to the repository, attached to a release, or mirrored anywhere.
- Release tarballs contain only the launcher, shims and scripts. Their sha256 is published in the release notes, recorded in the GitHub release asset digest, and attested with GitHub build provenance (`actions/attest-build-provenance`).

Termux's `glibc-repo` packages provide the glibc loader. They are installed from Termux's own repositories.

Your Claude account credentials are entered in Claude Code itself and never touch this project's code.

This is an independent community project, not affiliated with or endorsed by Anthropic. Claude Code is Anthropic's product and its terms apply.
