# Changelog

## v0.2.1

- The Bash guard hook now also covers the Read, Grep and Glob tools: add them to its matcher
  (`"matcher": "Bash|Read|Grep|Glob"`). It also refuses any path into the pockets directory,
  pockets' internal commands and state files, `bash -c` and `eval` strings, and more ways of
  printing a value. The README and `SECURITY.md` now say plainly that the hooks catch an agent's
  mistakes and do not stop a hijacked one.
- `pockets catch` prints `armed` only once the extension is reading the tab, and warns after 5
  seconds if it is not. Before, a key shown right after arming could be skipped.
- A tab id with a leading zero, as in `--tab 07`, left the tab unguarded. Tab ids are now numbers.
- A caught value containing shell syntax (`$`, backquotes, quotes, `;`, `|`, `&`, brackets) is
  refused. The Freemius rule and the older `s.` form of Vault tokens are dropped, since they match
  text that is not a key.
- The extension stops reading tabs when its host disconnects, retries a tab that was busy when a
  catch was armed, rereads per-page rules after in-page navigation, and backs off when the host
  fails at start instead of restarting it every second.
- `pockets-host` stops polling once a catch or guard has expired.
- `pockets reload-extension` makes Chrome reload the extension from its files, as after a
  `git pull`, without opening `chrome://extensions`.
- A key whose hand-off to the host failed (the service worker restarting, the host down) is sent
  again at the next scan; before, it stayed on the page and the catch timed out. The extension
  reconnects to a host that died even after Chrome has stopped its worker, using the new `alarms`
  permission, and injects into a tab once even when Chrome reports several updates at once.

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
