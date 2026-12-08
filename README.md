# pockets

A named clipboard for keys, tokens and the other values you pass between terminals, scripts and
coding agents. Each value goes in its own pocket, so nobody overwrites anybody through the one
system clipboard.

The system clipboard holds one value for the whole desktop. Copy an API key from a console, and by
the time you paste it a coding agent may have copied something else over it, or the key sits there
for anything to read until the next copy. `pockets grab` moves the key off the clipboard into a named
pocket and clears the clipboard. From there a script or an agent reads it by name, and the value
never has to be printed or pasted into a chat.

## Install

`pockets` is one bash script. Put it on your `PATH`:

    mkdir -p ~/.local/bin
    curl -fsSL https://raw.githubusercontent.com/justinstimatze/pockets/main/pockets -o ~/.local/bin/pockets
    chmod +x ~/.local/bin/pockets

or clone the repository and run `make install` (copies it to `~/.local/bin`, `PREFIX=` to change).

`grab` and `use` need a clipboard tool: `wl-clipboard` on Wayland, `xclip` or `xsel` on X11, and
`pbcopy`/`pbpaste` on macOS, which are built in. The Claude Code hook below also needs `jq`.
Everything else needs only bash.

## Quickstart

Copy a key in a web console, then:

    pockets grab openai                       # moves it off the clipboard into a pocket
    OPENAI_API_KEY=$(pockets get openai) ./run-eval.sh
    pockets get openai > ~/.config/openai/key # or write it where a tool expects it
    pockets use openai                        # back on the clipboard for 45 s, to paste once
    pockets ls                                # names and sizes, never values
    pockets rm openai

`set` stores a value from stdin (`pockets set name < file`, or piped from a command) and keeps it byte
for byte, trailing newline included. `pockets set name VALUE` also works, but puts the value in your
shell history, so use stdin for anything secret. `get` prints a value back exactly.

## With coding agents

Two habits keep a key out of an agent's transcript: the agent never prints it, and nobody pastes it
into the chat. A line like this in your `CLAUDE.md` or `AGENTS.md` sets both:

> When I copy a key for you, run `pockets grab <name>` and use it as `$(pockets get <name>)` inside
> the command that needs it. Never print a pocket's value. To hand me a value, `pockets set <name>`
> and tell me the name. Never write the system clipboard directly.

`pockets ls` shows names and sizes only, so listing pockets is safe in a transcript.

An instruction gets forgotten, so the repository also ships a Claude Code hook that blocks any Bash
command printing a pocket's value: a bare `pockets get`, one passed to `echo` or `printf`, sent to
stderr, or piped into `cat`, `head` and the like. Captured uses (`$(pockets get x)`, `> file`,
`| some-command`) run as normal. Install it with `make install-hook`, then add it to
`~/.claude/settings.json`:

    "hooks": { "PreToolUse": [ { "matcher": "Bash",
      "hooks": [ { "type": "command", "command": "~/.claude/hooks/pockets-guard.sh" } ] } ] }

It reads the command text only. It misses a value captured into a variable and echoed in a later
command, and a script that calls `pockets get` and prints the result itself. If `jq` is missing,
it refuses every command that mentions `pockets get`.

## Where pockets live

Each pocket is a mode-600 file named after it in `$POCKETS_DIR`, by default
`$XDG_RUNTIME_DIR/pockets`. On most Linux systems that is a per-user directory in memory, cleared
when you log out. Without `XDG_RUNTIME_DIR` (macOS, for example) the default is
`$TMPDIR/pockets-<uid>`, and `/tmp/pockets-<uid>` if `TMPDIR` is unset too. Names use letters, digits, dot, dash and underscore.

`use` clears the clipboard after 45 seconds if it still holds the value; set `POCKETS_CLEAR_AFTER`
to change that, or to 0 to leave it.

## Compared with a password manager

`pass` and other password managers keep secrets encrypted and for good. A pocket is a plaintext file
in memory, as safe as a mode-600 `.env` file, and gone at logout: a place to hold a key between
copying it and putting it where it belongs. If a key should live for months, store it in your
password manager and use pockets only for the hand-off.

## Development

    make test       # runs test.sh against a throwaway directory
    make lint       # shellcheck

`POCKETS_TEST_CLIPBOARD=1 make test` adds tests through the real system clipboard, which overwrite
what is on it.

## License

MIT
