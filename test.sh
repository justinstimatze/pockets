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

# grab --wait: started first, it takes the next copy that looks like a key.
printf 'stale-key-0123456789abcdef' > "$clip"
fp grab w --wait 20 2>"$work/wait.err" & wpid=$!
for _ in $(seq 1 50); do grep -q waiting "$work/wait.err" && break; sleep 0.1; done
fp grab w2 --wait 1 2>/dev/null; check "a second wait is refused" "$?" "1"
printf 'harness-ci-keyed' > "$clip"; sleep 1.5
check "wait ignores the old clipboard and an ordinary copy" "$($p ls | cut -f1 | grep -cx w)" "0"
check "wait leaves an ordinary copy on the clipboard" "$(cat "$clip")" "harness-ci-keyed"
printf 'fresh-key-0123456789abcdef' > "$clip"
wait $wpid; check "wait exits 0 once a key is copied" "$?" "0"
check "wait stores the copied key" "$($p get w)" "fresh-key-0123456789abcdef"
check "wait clears the clipboard" "$(cat "$clip")" ""
check "wait never prints the value" "$(grep -c fresh-key "$work/wait.err")" "0"
fp grab w3 --wait 1 2>/dev/null; check "wait times out" "$?" "1"
check "wait leaves no lock behind" "$([ -e "$POCKETS_DIR/.waiting" ] && echo yes)" ""
$p rm w

# catch, armed and the native host. A message is framed as Chrome frames it: a 4-byte
# little-endian length, then JSON.
host=$here/pockets-host
frame() { local n=${#1}; printf '%b' "$(printf '\\x%02x\\x%02x\\x%02x\\x%02x' $((n & 255)) $(((n >> 8) & 255)) 0 0)"; printf '%s' "$1"; }
send() { frame "{\"value\":\"$1\",\"vendor\":\"test\",\"tab\":${2:-7}}" | "$host" | tail -c +5; }
$p armed; check "armed is false with no catch" "$?" "1"
before=$($p ls | wc -l)
check "host refuses when nothing is armed" "$(send pockets-test-AAAAAAAAAAAAAAAAAAAAAAAA | jq -r .stored)" "false"
check "host stores nothing when not armed" "$($p ls | wc -l)" "$before"
$p catch caught 5 --tab 7 2>"$work/catch.err" & cpid=$!
for _ in $(seq 1 20); do $p armed && break; sleep 0.1; done
$p armed; check "armed is true while a catch waits" "$?" "0"
$p armed --tab 7; check "armed covers the catch's own tab" "$?" "0"
$p armed --tab 8; check "armed does not cover another tab" "$?" "1"
check "a key from another tab is refused" "$(send pockets-test-EEEEEEEEEEEEEEEEEEEEEEEE 8 | jq -r .stored)" "false"
check "host stores the key while armed" "$(send pockets-test-BBBBBBBBBBBBBBBBBBBBBBBB | jq -r .name)" "caught"
wait $cpid; check "catch exits 0 once caught" "$?" "0"
check "catch reports the name and size, never the value" "$(grep -c 'caught caught (37 chars)' "$work/catch.err")" "1"
check "caught value is stored exactly" "$($p get caught)" "pockets-test-BBBBBBBBBBBBBBBBBBBBBBBB"
$p armed; check "a catch is spent after one key" "$?" "1"
check "a second key is refused" "$(send pockets-test-CCCCCCCCCCCCCCCCCCCCCCCC | jq -r .stored)" "false"
check "the second key did not overwrite the first" "$($p get caught)" "pockets-test-BBBBBBBBBBBBBBBBBBBBBBBB"
$p catch late 1 2>/dev/null; check "catch times out with exit 1" "$?" "1"
$p catch one 5 2>/dev/null & c1=$!; $p catch two 5 2>/dev/null & c2=$!
for _ in $(seq 1 20); do [ -f "$POCKETS_DIR/.catch.one" ] && [ -f "$POCKETS_DIR/.catch.two" ] && break; sleep 0.1; done
check "two untabbed catches make a key ambiguous" "$(send pockets-test-FFFFFFFFFFFFFFFFFFFFFFFF | jq -r .reason | grep -c 'more than one')" "1"
$p catch three 5 --tab 9 2>/dev/null & c3=$!
for _ in $(seq 1 20); do $p armed --tab 9 && [ -f "$POCKETS_DIR/.catch.three" ] && break; sleep 0.1; done
check "a tabbed catch wins over untabbed ones" "$(send pockets-test-GGGGGGGGGGGGGGGGGGGGGGGG 9 | jq -r .name)" "three"
wait $c3; kill $c1 $c2 2>/dev/null; wait $c1 $c2 2>/dev/null
$p armed; check "a timed-out catch disarms" "$?" "1"
check "host reply never contains the value" "$(send pockets-test-DDDDDDDDDDDDDDDDDDDDDDDD | grep -c DDDD)" "0"

if [ "${POCKETS_TEST_CLIPBOARD:-}" = 1 ]; then
  export POCKETS_CLEAR_AFTER=2
  $p set c "clipboard round trip" && $p use c 2>/dev/null && $p grab d 2>/dev/null
  check "use then grab round-trips" "$($p get d)" "clipboard round trip"
  check "grab clears the clipboard" "$($p grab e 2>&1 >/dev/null | grep -c empty)" "1"
  $p use c 2>/dev/null; sleep 4
  check "use clears the real clipboard after POCKETS_CLEAR_AFTER" "$($p grab e 2>&1 >/dev/null | grep -c empty)" "1"
fi

if [ $fails = 0 ]; then echo "all passed"; else echo "$fails failed"; exit 1; fi
