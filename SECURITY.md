# Security

## Reporting a vulnerability

Email **justin@justinstimatze.com** with `pockets-security` in the subject.
Please do not file public issues for suspected vulnerabilities.

## Threat model

`pockets` runs locally and opens no network connection. It exists to hold keys and tokens briefly,
so it is built around who can read them.

**Where values are stored.** One plaintext file per pocket in `$POCKETS_DIR` (default
`$XDG_RUNTIME_DIR/pockets`, else `$TMPDIR/pockets-<uid>`, else `/tmp/pockets-<uid>`). The directory
is mode 700 and each file 600, written through a temporary file and a rename. Names are limited to letters, digits, dot, dash and
underscore, so a name cannot point outside the directory. The default directory lives in memory and
is cleared at logout on most Linux systems; the macOS fallback under `$TMPDIR` is on disk.

**Who can read a pocket.** Any process running as your user, and root. Pockets are not encrypted:
treat one like a mode-600 `.env` file. If you point `POCKETS_DIR` at a shared or persistent location,
values persist and are exposed there.

**The system clipboard.** `grab` clears the clipboard after moving a value into a pocket. `use`
copies a value to the clipboard and clears it after `POCKETS_CLEAR_AFTER` seconds (default 45) if it
still holds that value. Clipboard managers and history tools may keep their own copy regardless.

**What leaks through the command line.** `pockets set NAME VALUE` puts the value in shell history and,
briefly, in the process list. Pipe secrets in on stdin, or use `grab`. `ls` prints names and sizes,
never values.

**What it runs.** `grab` and `use` run one clipboard tool found on your `PATH` (`wl-copy`/`wl-paste`,
`pbcopy`/`pbpaste`, `xclip` or `xsel`). Nothing else is executed.
