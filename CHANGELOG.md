# Changelog

## Unreleased

- `pockets grab NAME --wait [SECS]`, started before a key is copied, takes the next copy that looks
  like a key, so an agent can collect it without asking you to run anything.
- `pockets catch NAME [SECS] [--tab ID] [--vendor V]` waits for the browser extension to send the
  next key shown on a vendor page and stores it as NAME. `pockets armed` reports whether a catch
  covers a tab.
- `extension/`: a Chrome extension that finds a newly shown key on an allowlisted vendor page and
  sends it to `pockets-host` over native messaging, then masks it on the page.
- `pockets-host`: the native messaging host. `make install-extension` registers it.
- `hooks/claude-chrome-guard.sh`: blocks Claude in Chrome page reads on a tab while a catch is armed
  for it.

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
