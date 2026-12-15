# Changelog

## Unreleased

- The extension reads only a tab that a catch is armed for (or whose guard is up). `pockets-host`
  now stays connected while Chrome runs and tells the extension which tabs those are; the
  extension asks for all sites so that it can read any of them, and Chrome 125 or later.
- 104 rules are generated from gitleaks' key formats (`extension/gen-rules.py`, `make rules`), so a
  catch works for providers beyond the hand-listed ones. Rules have ids; `--vendor` takes an id or
  the part before its first dash. Added hand-written rules for Groq, OpenRouter, Replicate and xAI.
- `pockets watched` lists the tabs the extension should read.

- `pockets grab NAME --wait [SECS] [--tab ID] [--match REGEX]`, started before a key is copied,
  takes the next copy that looks like a key, so an agent can collect it without asking you to run
  anything. It ignores values already in a pocket.
- `pockets catch NAME --tab ID --vendor V [SECS]` waits for the browser extension to send a key
  newly shown in that tab and stores it as NAME. Only a key first seen while the catch is armed
  counts, and two different keys make it fail. `pockets armed` reports whether a tab may be
  showing a key.
- `extension/`: a Chrome extension that finds a newly shown key on an allowlisted vendor page and
  sends it to `pockets-host` over native messaging, then masks it on the page.
- `pockets-host`: the native messaging host. `make install-extension` registers it.
- `hooks/claude-chrome-guard.sh`: blocks Claude in Chrome tools that return page content on a tab
  that may be showing a key, from when a catch is armed until the key is masked or the tab loads a
  new page. It fails closed.
- `hooks/claude-code-guard.sh` also blocks commands that name a pocket's file by its path.
- `SECURITY.md` describes the extension's and the hooks' trust boundaries.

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
