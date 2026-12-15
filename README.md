# pockets

Keep keys and tokens off the system clipboard and out of coding-agent transcripts.

`pockets` is a named clipboard for the terminal. You copy an API key in a web console, run
`pockets grab openai`, and the key moves into a private file called `openai` (kept in memory on
most Linux systems) while the system clipboard is wiped. From then on a script or an agent uses it by name, as
`$(pockets get openai)` inside the command that needs it, so the value is never pasted into a chat,
printed into a transcript or left on the clipboard for the next app to read.

The system clipboard alone would not do: it holds one value for the whole desktop. A key you copy
sits there for anything to read until the next copy, and if a coding agent copies something in the
meantime, the key you meant to paste is gone. Pockets gives every value its own name, and touches
the clipboard only when you ask.

## Quick start

`grab` and `use` need a clipboard tool: `wl-clipboard` on Wayland, `xclip` or `xsel` on X11, and
`pbcopy`/`pbpaste` on macOS, which are built in (see [Install](#install)). With `pockets` on your
`PATH`, copy a key in a web console, then:

    pockets grab openai                       # moves it off the clipboard into a pocket
    OPENAI_API_KEY=$(pockets get openai) ./your-script.sh
    pockets get openai > ~/.config/openai/key # or write it where a tool expects it
    pockets use openai                        # back on the clipboard for 45 s, to paste once
    pockets ls                                # names and sizes, never values
    pockets rm openai

When an agent needs a key from you, it runs `pockets grab openai --wait` before asking. You copy the
key after that and are done: the waiting command moves it into the pocket. What was on the clipboard
when it started is ignored. It takes the first copy that looks like a key: one word of 20 or more
characters from letters, digits and `_+/=.:~-`, with at least one letter and one digit, that is not
a URL, a path or a UUID. Anything else stays on the clipboard, and so does a value already in a
pocket, such as one another agent put there with `pockets use`. A git commit id or a long word with
digits still looks like a key, so pass `--match REGEX` when you know the key's format. A clipboard
manager keeps its own copy.

`set` stores a value from stdin (`pockets set name < file`, or piped from a command) and keeps it byte
for byte, trailing newline included. `pockets set name VALUE` also works, but puts the value in your
shell history, so use stdin for anything secret. `grab`, `set` and `catch` replace a pocket that
already has the name. `get` prints a value back exactly; a file it writes gets your umask's mode, so
set `umask 077` first if that matters. `pockets --help` lists every command.

## Install

`pockets` is one bash script. Put it on your `PATH`:

    mkdir -p ~/.local/bin
    curl -fsSL https://raw.githubusercontent.com/justinstimatze/pockets/main/pockets -o ~/.local/bin/pockets
    chmod +x ~/.local/bin/pockets

or clone the repository and run `make install` (copies it to `~/.local/bin`, `PREFIX=` to change).
Only `make install` from a git clone stamps the version from the tag: a copy fetched with `curl`
reports `pockets dev` for `pockets --version`.

To uninstall, delete `~/.local/bin/pockets`. If you installed the extension or the hooks, also
delete `~/.local/bin/pockets-host`, Chrome's native messaging manifest
`io.github.justinstimatze.pockets.json` (in `~/.config/google-chrome/NativeMessagingHosts` on Linux,
`~/Library/Application Support/Google/Chrome/NativeMessagingHosts` on macOS), the hooks in
`~/.claude/hooks/pockets-*.sh` and their lines in `~/.claude/settings.json`, and remove the
extension in `chrome://extensions`.

**Platforms:** Linux (Wayland or X11) and macOS. CI runs the tests on both.

**Dependencies:** bash. `grab` and `use` also need a clipboard tool:

| Desktop   | Tool                                                    |
| --------- | ------------------------------------------------------- |
| Wayland   | `wl-clipboard` (`wl-copy`, `wl-paste`)                  |
| X11       | `xclip` or `xsel`                                       |
| macOS     | `pbcopy` and `pbpaste`, built in                        |

On Wayland without `wl-clipboard`, `xclip` or `xsel` work through XWayland. The Claude Code hook
below also needs `jq`.

## With coding agents

Two habits keep a key out of an agent's transcript: the agent never prints it, and nobody pastes it
into the chat. A line like this in your `CLAUDE.md` or `AGENTS.md` sets both:

> When you need me to copy a key, first start `pockets grab <name> --wait` yourself in the background
> (with `--tab <id>` if the key is in a Chrome tab you drive), then ask me to copy it; never ask me to
> run a command. Use it as `$(pockets get <name>)` inside
> the command that needs it. Never print a pocket's value. To hand me a value, `pockets set <name>`
> and tell me the name. Never write the system clipboard directly.

`pockets ls` shows names and sizes only, so listing pockets is safe in a transcript.

An instruction gets forgotten, so the repository also ships a Claude Code hook that blocks any Bash
command printing a pocket's value: a bare `pockets get`, one passed to `echo` or `printf`, sent to
stderr, or piped into `cat`, `head` and the like. Captured uses (`$(pockets get x)`, `> file`, `|
some-command`) run as normal. It also blocks Bash, Read, Grep and Glob from naming the pockets
directory, and pockets' internal commands. The hook is not part of the `curl` install: from a clone
of the repository, run `make install-hook`, then add it to `~/.claude/settings.json`:

    "hooks": { "PreToolUse": [ { "matcher": "Bash|Read|Grep|Glob",
      "hooks": [ { "type": "command", "command": "~/.claude/hooks/pockets-guard.sh" } ] } ] }

The hook catches an agent's mistakes. It does not stop an agent that sets out to read a key, for
instance one following instructions planted in a page it read: it checks the command text only, so
a value captured into a variable and echoed later, a command name built at run time, or a script
that prints the value itself all get past it. If `jq` is missing, it refuses every tool call that
mentions pockets.

## Catching a key from a vendor page

Most vendors show a new key once, on a web page, and expect you to copy it. Copying it yourself
works with `pockets grab`, but an agent driving the browser cannot: Chrome does not count an
automated click as a user gesture, so a site's Copy button leaves the clipboard unchanged. The
`extension/` directory holds a small Chrome extension that reads the key off the page instead and
hands it to pockets over native messaging, without the clipboard. The agent never sees it.

    pockets catch openai --tab 123 --vendor openai   # arm first, for the tab and the vendor
    # pockets: armed; a key shown in tab 123 (openai) goes to openai, for 300s
    # ...the agent clicks Create in tab 123...
    # pockets: caught openai (164 chars)

An agent runs `catch` in the background and clicks only after it prints `armed`, which it does once
the extension is reading the tab. If the extension is not loaded, or the tab id is wrong, it warns
after 5 seconds.

The extension reads a tab only while a catch is armed for it, or while that tab's guard is up.
The `pockets-host` program stays connected while Chrome runs and tells the extension which tabs
those are; it puts its script into them and reads nothing else. It finds a key by its format: rules
generated from gitleaks' list of key formats (`extension/rules.generated.js`), plus a few written
by hand for keys gitleaks has no rule for (`extension/rules.js`). A key with no prefix, such
as Mistral's or Cloudflare's, is looked for only on that vendor's key page. `--vendor` takes a
rule's id or the part before its first dash, so `--vendor github` covers `github-pat` and
`github-fine-grained-pat`. The host keeps a key only while a catch is armed for that tab and
vendor. A key already on the page when the catch was armed is skipped. If two different keys arrive
within two seconds, neither is stored. Once stored, the key on the page is replaced with
`[saved to pockets as openai]`. Several agents can share one browser, since a catch takes keys only
from its own tab.

To install, from a clone:

1. `make install-extension` installs `pockets-host` and registers it with Chrome.
2. In Chrome, open `chrome://extensions`, turn on Developer mode, click Load unpacked and choose
   the `extension` directory. Chrome allows no other way to add an unpacked extension. It needs
   Chrome 125 or later, and asks to read all sites so that it can read whichever tab a catch is
   armed for. The extension runs from your clone, so a `git pull` changes the code Chrome runs:
   run `pockets reload-extension` to make Chrome load it again.

To update the generated rules, run `extension/gen-rules.py` on a copy of gitleaks'
`config/gitleaks.toml`, as `make rules` does.

`extension/test/index.html` is a stand-in key page for trying it without minting a real key.

`make install-hook` also installs `pockets-chrome-guard.sh`, a Claude Code hook for the Claude in
Chrome tools. From the moment a catch is armed for a tab, it blocks screenshots, `find`, page reads,
JavaScript, GIF recording and `browser_batch` on that tab. Clicks, typing and navigation stay
allowed, so find the button that reveals the key before arming. The block lifts once the extension
has masked the key and finds no key left on the page. If nothing was caught, it lifts when the tab
loads a new page, or after 10 minutes. `pockets grab --wait --tab ID` blocks the same way, since the
key you copy stays on the page. Add the hook with:

    { "matcher": "mcp__claude-in-chrome__.*",
      "hooks": [ { "type": "command", "command": "~/.claude/hooks/pockets-chrome-guard.sh" } ] }

What it does not cover:

- **Other browser tools.** The hook covers only Claude in Chrome. A Playwright or CDP browser tool,
  a whole-desktop screenshot, and a page title or URL that contains the key are all outside it.
- **Keys the rules miss.** A key in a format no rule matches is not caught. Nothing can mask it,
  and the guard lifts on the next page load. Most rules come from gitleaks; if one misses a
  vendor's real key, please open an issue.
- **A planted look-alike.** The first value matching the vendor's rule after arming is the one
  kept. A page that shows a fake value of that format first, before the real key, fills the
  catch with it. `pockets ls` shows its size; check the key works before relying on it.
- **Frames and shadow DOM.** The extension reads only the top frame's light DOM, so a key shown in
  an iframe is not caught.
- **The extension id.** The id is fixed by the public key in `manifest.json`, so anyone can load an
  extension with the same id. `allowed_origins` keeps other extensions and web pages away from the
  host, but it does not prove the caller is this extension. Code already running as you can store
  a value in an armed catch, and it could read your pockets anyway.

## Where pockets live

Each pocket is a file named after it, with mode 600 (only you can read or write it), in
`$POCKETS_DIR`, by default `$XDG_RUNTIME_DIR/pockets`. On most Linux systems that is a per-user
directory in memory, emptied at reboot and when you log out (unless lingering is enabled with `loginctl
enable-linger`). Without `XDG_RUNTIME_DIR`, pockets uses `/run/user/<uid>/pockets` if that directory
is yours, then `$TMPDIR/pockets-<uid>`, then `/tmp/pockets-<uid>`. On macOS that means `$TMPDIR`,
which is on disk. The directory must be owned by you and must not be a symlink, or pockets refuses
to use it. Names use letters, digits, dot, dash and underscore.

`use` clears the clipboard after 45 seconds if it still holds the value; set `POCKETS_CLEAR_AFTER`
to change that, or to 0 to leave it.

## Compared with a password manager

`pass` and other password managers keep secrets encrypted and for good. A pocket is a plaintext file
in memory, as safe as a mode-600 `.env` file, and gone at logout: a place to hold a key between
copying it and putting it where it belongs. If a key should live for months, store it in your
password manager and use pockets only for the hand-off.

## Security

A pocket is a plaintext file, and anything running as you can read it. See
[SECURITY.md](SECURITY.md) for what pockets protects against and what it does not.

## Development

    make test       # throwaway directory and a fake clipboard; also tests the hook
    make lint       # shellcheck

`POCKETS_TEST_CLIPBOARD=1 make test` adds tests through the real system clipboard, which overwrite
what is on it.

## License

MIT
