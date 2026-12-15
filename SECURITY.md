# Security

## Reporting a vulnerability

Email **justin@justinstimatze.com** with `pockets-security` in the subject.
Please do not file public issues for suspected vulnerabilities.

## Threat model

`pockets` runs locally and opens no network connection. It exists to hold keys and tokens briefly,
so it is built around who can read them.

**Where values are stored.** One plaintext file per pocket in `$POCKETS_DIR` (default
`$XDG_RUNTIME_DIR/pockets`, else `/run/user/<uid>/pockets` when that directory is yours, else
`$TMPDIR/pockets-<uid>`, else `/tmp/pockets-<uid>`). The directory is mode 700 and each file 600,
written under `umask 077` through a temporary file and a rename. Pockets refuses a directory that is
a symlink or is not owned by you, so another user cannot pre-create the path in a shared `/tmp` and
receive your values. Names are limited to letters, digits, dot, dash and underscore, so a name
cannot point outside the directory. The default directory lives in memory and is cleared at logout
on most Linux systems, unless lingering is enabled; the macOS fallback under `$TMPDIR` is on disk.

**Who can read a pocket.** Any process running as your user, and root. Pockets are not encrypted:
treat one like a mode-600 `.env` file. If you point `POCKETS_DIR` at a shared or persistent location,
values persist and are exposed there.

**The system clipboard.** `grab` clears the clipboard after moving a value into a pocket. `use`
copies a value to the clipboard and clears it after `POCKETS_CLEAR_AFTER` seconds (default 45) if it
still holds that value, even if the pocket was removed meanwhile; until then a background process
holds the value in memory. Clipboard managers and history tools may keep their own copy regardless.

**What leaks through the command line.** `pockets set NAME VALUE` puts the value in shell history and,
briefly, in the process list. Pipe secrets in on stdin, or use `grab`. Every other command passes
values through stdin, files and shell variables, never through another program's arguments or the
environment. `ls` prints names and sizes, never values, and error messages never include a value or
a rejected name.

**What it runs.** `grab` and `use` run one clipboard tool found on your `PATH` (`wl-copy`/`wl-paste`,
`pbcopy`/`pbpaste`, `xclip` or `xsel`). `pockets-host` runs `jq`, `od`, `dd` and `mktemp`, and
`pockets` from its own directory. It stays running while Chrome is connected to it, and checks the
pockets directory for catches every half second.

**`grab --wait`.** It takes the first copy that changes the clipboard and looks like a key (one
word, 20 or more characters, with a letter and a digit, and not a URL, a path or a UUID), or that
matches `--match`. It ignores a value that is already in a pocket. A copy that only looks like a
key, such as a commit id, is stored under the name you gave, and the clipboard is then cleared if
it still holds that value. Only one wait runs at a time.

**The catch extension.** These are its trust boundaries:

- The extension may read every site, but reads a tab only while `pockets-host` names it: while a
  catch is armed for it or its guard is up. Then its content script reads the page's text and form
  values and sends each value matching a rule to the background worker. A value already on the page
  when the catch was armed is not sent.
- The background worker sends a value on to `pockets-host` only from a named tab, and only if a rule
  for that tab's address matches the whole value. It sends the rule's id, never a vendor the page
  side named.
- `pockets-host` keeps a value only while `pockets catch` is armed for that tab and vendor, and
  only a value first seen while armed. Any page on a listed site can show key-shaped text, but text
  shown before arming cannot fill the catch. Two different values make the catch fail, rather than
  store the wrong one.
- Chrome starts the host only for the extension id in its manifest, and `make install-extension`
  writes that manifest. The id comes from a public key in the repository, so it identifies the
  extension but does not authenticate it. A process running as you can call the host, but it can
  already read your pockets.
- The value goes from the page to the content script, then the background worker, the host's
  stdin, and a mode-600 file in the pockets directory. It is never logged, put in an argument, or
  sent in a reply.

**The Claude Code hooks.** `pockets-guard.sh` blocks Bash commands that print a pocket's value, and
Bash, Read, Grep or Glob calls that name the pockets directory, its state files, or pockets'
internal commands. `pockets-chrome-guard.sh` blocks Claude in Chrome tools that return page content
while a tab may be showing a key. It refuses all browser tools if `jq` or `pockets` is missing.

The hooks catch an agent's mistakes. A hostile or hijacked agent, such as one following
instructions planted in a page, file or email, can still get a key into its transcript: both hooks read only the tool's input, so a command name built at run time, a value printed by a
script, or a browser tool other than Claude in Chrome gets past them. An agent that can run commands
as you can read your pockets. Keep keys out of reach of agents you do not trust with them.
