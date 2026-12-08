# Security

## Reporting a vulnerability

Email **justin@justinstimatze.com** with `pockets-security` in the subject.
Please do not file public issues for suspected vulnerabilities.

## Threat model

`pockets` runs locally and opens no network connection.

**What it writes.** One file per pocket in `$POCKETS_DIR` (default `$XDG_RUNTIME_DIR/pockets`, or
`$TMPDIR/pockets-<uid>`). It creates the directory mode 700 and each file mode 600, writing through a
temporary file and a rename. Names are limited to letters, digits, dot, dash and underscore, so a
name cannot point outside the directory.

**Who can read a pocket.** Any process running as your user, and root. Pockets are not encrypted.
If you set `POCKETS_DIR` to a shared or persistent location, values persist and are exposed there.

**What it refuses.** Values matching common key and token patterns (Anthropic and OpenAI keys,
GitHub tokens, Slack tokens, AWS access key ids, PEM private keys). This catches accidents; it is
not a guarantee that no secret is ever stored.

**What it runs.** `use` and `grab` run one clipboard tool found on your `PATH` (`wl-copy`/`wl-paste`,
`pbcopy`/`pbpaste`, `xclip` or `xsel`). Nothing else is executed.
