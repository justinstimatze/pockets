#!/usr/bin/env bash
# Tests pockets against a throwaway directory and a fake clipboard, so the system clipboard is left
# alone unless POCKETS_TEST_CLIPBOARD=1.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
p=$here/pockets
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
POCKETS_DIR=$work/pockets; export POCKETS_DIR
fails=0
check() { if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: got [$2] want [$3]"; fails=$((fails+1)); fi; }
mode() { stat -c %a "$1" 2>/dev/null || stat -f %Lp "$1"; }

$p set a "hello world"; check "set from argument" "$($p get a)" "hello world"
printf 'two\nlines\n' | $p set b; check "set from stdin keeps trailing newline" "$($p get b | od -c | tr -s ' ')" "$(printf 'two\nlines\n' | od -c | tr -s ' ')"
$p set a "replaced"; check "set overwrites" "$($p get a)" "replaced"
check "ls lists both" "$($p ls | cut -f1 | sort | tr '\n' ' ')" "a b "
printf 'sk-ant-api03-notarealkey' | $p set k; check "stores a key-shaped value" "$($p get k)" "sk-ant-api03-notarealkey"
check "ls never prints a value" "$($p ls | grep -c notarealkey)" "0"
$p rm k
$p set ../x "nope" 2>/dev/null; check "refuses a path in a name" "$?" "1"
$p get missing 2>/dev/null; check "get on a missing pocket fails" "$?" "1"
$p rm a; check "rm deletes" "$($p ls | cut -f1)" "b"
check "dir is private" "$(mode "$POCKETS_DIR")" "700"
check "file is private" "$(mode "$POCKETS_DIR/b")" "600"
(umask 000; printf v | $p set loose); check "file is private under a permissive umask" "$(mode "$POCKETS_DIR/loose")" "600"
check "invalid name is not echoed" "$($p set 'sk-not a name' x 2>&1 | grep -c 'sk-not')" "0"

mkdir "$work/target"; ln -s "$work/target" "$work/link"
printf v | POCKETS_DIR=$work/link $p set x 2>/dev/null; check "refuses a symlinked directory" "$?" "1"
check "writes nothing through the symlink" "$(ls -A "$work/target")" ""
mkdir "$work/run"
printf v | env -u POCKETS_DIR XDG_RUNTIME_DIR="$work/run" "$p" set x
check "defaults to XDG_RUNTIME_DIR/pockets" "$(cat "$work/run/pockets/x")" "v"

# A fake clipboard: pbcopy and pbpaste are tried before xclip and xsel, so these win on every
# platform once WAYLAND_DISPLAY is unset.
fake=$work/fakebin; mkdir "$fake"; clip=$work/clipboard; : > "$clip"
printf '#!/bin/sh\ncat > "%s"\n' "$clip" > "$fake/pbcopy"
printf '#!/bin/sh\ncat "%s"\n' "$clip" > "$fake/pbpaste"
chmod +x "$fake/pbcopy" "$fake/pbpaste"
fp() { env -u WAYLAND_DISPLAY PATH="$fake:$PATH" "$p" "$@"; }
# Prints the fake clipboard once it is empty, or after 10 s, so a slow machine does not fail a test.
cleared() { local _; for _ in $(seq 1 40); do [ -s "$clip" ] || break; sleep 0.25; done; cat "$clip"; }
printf 'copied-key' > "$clip"
fp grab g 2>/dev/null; check "grab moves the clipboard into a pocket" "$($p get g)" "copied-key"
check "grab clears the clipboard" "$(cat "$clip")" ""
fp grab h 2>/dev/null; check "grab on an empty clipboard fails" "$?" "1"
POCKETS_CLEAR_AFTER=1 fp use g 2>/dev/null; check "use puts the value on the clipboard" "$(cat "$clip")" "copied-key"
check "use clears the clipboard after POCKETS_CLEAR_AFTER" "$(cleared)" ""
POCKETS_CLEAR_AFTER=1 fp use g 2>/dev/null; $p rm g
check "use still clears after the pocket is removed" "$(cleared)" ""
$p set u "first"; POCKETS_CLEAR_AFTER=1 fp use u 2>/dev/null; printf 'later copy' > "$clip"
sleep 2; check "use leaves a newer copy alone" "$(cat "$clip")" "later copy"
POCKETS_CLEAR_AFTER=soon fp use u 2>/dev/null; check "use rejects a non-numeric POCKETS_CLEAR_AFTER" "$?" "1"

if [ "${POCKETS_TEST_CLIPBOARD:-}" = 1 ]; then
  export POCKETS_CLEAR_AFTER=2
  $p set c "clipboard round trip" && $p use c 2>/dev/null && $p grab d 2>/dev/null
  check "use then grab round-trips" "$($p get d)" "clipboard round trip"
  check "grab clears the clipboard" "$($p grab e 2>&1 >/dev/null | grep -c empty)" "1"
  $p use c 2>/dev/null; sleep 4
  check "use clears the real clipboard after POCKETS_CLEAR_AFTER" "$($p grab e 2>&1 >/dev/null | grep -c empty)" "1"
fi

if [ $fails = 0 ]; then echo "all passed"; else echo "$fails failed"; exit 1; fi
