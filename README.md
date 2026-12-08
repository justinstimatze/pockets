# pockets

A named clipboard for the terminal. Each value goes in its own pocket, so terminals, scripts and
coding agents stop overwriting each other through the one system clipboard.

The system clipboard holds one value for the whole desktop. Run two coding agents, a script and a
browser at once and whoever copies last wins: the value you meant to paste is gone. `pockets` keeps
any number of values under names, and touches the system clipboard only at the moment you ask it to.

## Install

`pockets` is one bash script. Put it on your `PATH`:

    curl -fsSL https://raw.githubusercontent.com/justinstimatze/pockets/main/pockets -o ~/.local/bin/pockets
    chmod +x ~/.local/bin/pockets

or clone the repository and run `make install` (copies it to `~/.local/bin`, `PREFIX=` to change).

`use` and `grab` need a clipboard tool: `wl-clipboard` on Wayland, `xclip` or `xsel` on X11, and
`pbcopy`/`pbpaste` on macOS, which are built in. Everything else needs only bash.

## Quickstart

    pockets set deploy-url https://staging.example.com
    git log -1 --format=%H | pockets set sha
    pockets get sha                 # print it, to use in another command
    pockets use deploy-url          # put it on the system clipboard, then paste
    pockets grab note               # keep whatever you just copied, under a name
    pockets ls
    pockets rm note

`set` reads stdin when you give no value, and stores it byte for byte, trailing newline included.
`get` prints it back exactly.

## With coding agents

Agents running in parallel each tend to reach for the clipboard to hand a value to you or to each
other. Give them pockets instead. A line like this in your `CLAUDE.md` or `AGENTS.md` is enough:

> To hand me a value or pass one to another session, store it with `pockets set <name>` and tell me
> the name; I'll run `pockets use <name>` when I'm ready to paste. Never write the system clipboard
> directly.

## Where pockets live

Each pocket is a file named after it in `$POCKETS_DIR`, by default `$XDG_RUNTIME_DIR/pockets`. On
most Linux systems that is a per-user directory in memory that is cleared when you log out. Without
`XDG_RUNTIME_DIR` (macOS, for example) the default is `$TMPDIR/pockets-<uid>`. The directory is
mode 700 and each file 600. Names use letters, digits, dot, dash and underscore.

## Not for secrets

`pockets` refuses values that look like API keys, tokens or private keys (Anthropic, OpenAI, GitHub,
Slack and AWS key patterns, and PEM private keys). A pocket is a plain file any process running as
you can read, and the pattern check only catches accidents. Keep secrets in a
password manager.

## Development

    make test       # runs test.sh against a throwaway directory
    make lint       # shellcheck

`POCKETS_TEST_CLIPBOARD=1 make test` adds a round trip through the real system clipboard, which
overwrites what is on it.

## License

MIT
