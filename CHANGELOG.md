# Changelog

## v0.2.0

- `pockets catch NAME --tab ID --vendor V [SECS]` takes a key newly shown in a Chrome tab and stores
  it, with no copy and no paste. It needs the extension in `extension/` and its native messaging
  host, `pockets-host`, which `make install-extension` registers. A key already on the page before
  the catch was armed is skipped, and two different keys fail the catch. The stored key is masked
  on the page.
- The extension reads a tab only while a catch is armed for it or its guard is up. It needs
  Chrome 125 or later and access to all sites.
- Keys are found by format: rules generated from gitleaks' key formats (`make rules`), plus
  hand-written ones for keys with no prefix and for Groq, OpenRouter, Replicate and xAI.
  `--vendor` takes a rule id or the part before its first dash, such as `github`.
- `pockets grab NAME --wait [SECS] [--tab ID] [--match REGEX]`, started before you copy a key, takes
  the next copied value that looks like a key. It ignores values already in a pocket.
- `hooks/claude-chrome-guard.sh` blocks Claude in Chrome tools that return page content on a tab
  that may be showing a key, until the key is masked or the tab loads a new page. It fails closed.
  `pockets armed` and `pockets watched` report which tabs those are.
- `hooks/claude-code-guard.sh` also blocks commands that name a pocket's file by its path.
- `SECURITY.md` describes the trust boundaries of the extension and the hooks.

## v0.1.1

- README: the clipboard prerequisite comes first, and it says which commands need a clone.

## v0.1.0

First tagged release.

- `pockets grab`, `set`, `get`, `use`, `ls` and `rm`: named values kept as mode-600 files in a
  private directory, in memory by default (`$XDG_RUNTIME_DIR/pockets`).
- `grab` moves the clipboard into a pocket and clears the clipboard; `use` puts a value back on it
  and clears it after `POCKETS_CLEAR_AFTER` seconds (default 45), even if the pocket was removed.
- The pockets directory must be owned by you and must not be a symlink. Without `XDG_RUNTIME_DIR`,
  `/run/user/<uid>` is tried before `$TMPDIR` and `/tmp`.
- Clipboard support for Wayland (`wl-clipboard`), X11 (`xclip`, `xsel`) and macOS.
- A Claude Code `PreToolUse` hook (`hooks/claude-code-guard.sh`) that blocks Bash commands printing
  a pocket's value into the transcript.
