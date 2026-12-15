#!/usr/bin/env bash
# Tests pockets against a throwaway directory and a fake clipboard, so the system clipboard is left
# alone unless POCKETS_TEST_CLIPBOARD=1.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
p=$here/pockets
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
POCKETS_DIR=$work/pockets; export POCKETS_DIR
# No browser extension here to say it is reading a tab, so catch does not wait for one.
POCKETS_SCAN_WAIT=0; export POCKETS_SCAN_WAIT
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
for _ in $(seq 1 50); do grep -q waiting "$work/wait.err" 2>/dev/null && break; sleep 0.1; done
fp grab w2 --wait 1 2>/dev/null; check "a second wait is refused" "$?" "1"
printf 'harness-ci-keyed' > "$clip"; sleep 1.5
check "wait ignores the old clipboard and an ordinary copy" "$($p ls | cut -f1 | grep -cx w)" "0"
check "wait leaves an ordinary copy on the clipboard" "$(cat "$clip")" "harness-ci-keyed"
printf 'fresh-key-0123456789abcdef' > "$clip"
wait $wpid; check "wait exits 0 once a key is copied" "$?" "0"
check "wait stores the copied key" "$($p get w)" "fresh-key-0123456789abcdef"
check "wait clears the clipboard" "$(cat "$clip")" ""
check "wait never prints the value" "$(grep -c fresh-key "$work/wait.err")" "0"
$p set held "held-key-0123456789abcdef"
fp grab w4 --wait 20 --tab 5 2>"$work/wait4.err" & wpid=$!
for _ in $(seq 1 50); do grep -q waiting "$work/wait4.err" && break; sleep 0.1; done
$p armed --tab 5; check "wait guards its tab" "$?" "0"
$p armed --tab 6; check "wait does not guard another tab" "$?" "1"
printf 'held-key-0123456789abcdef' > "$clip"; sleep 1.5
check "wait ignores a value already in a pocket" "$($p ls | cut -f1 | grep -cx w4)" "0"
printf '0b5f4f3c-1d2e-4a5b-9c8d-7e6f5a4b3c2d' > "$clip"; sleep 1.5
check "wait ignores a UUID" "$($p ls | cut -f1 | grep -cx w4)" "0"
printf 'fresh-key-9876543210fedcba' > "$clip"
wait $wpid; check "wait takes a new key after ignored copies" "$($p get w4)" "fresh-key-9876543210fedcba"
$p armed --tab 5; check "the tab stays guarded after the wait" "$?" "0"
rm -f "$POCKETS_DIR/.~guard.5"; $p rm w4; $p rm held
fp grab w3 --wait 1 2>/dev/null; check "wait times out" "$?" "1"
check "wait leaves no lock behind" "$([ -L "$POCKETS_DIR/.~waiting" ] && echo yes)" ""
$p rm w

# catch, armed and the native host. Messages are framed as Chrome frames them: a 4-byte
# little-endian length, then JSON. The host keeps reading until its input closes.
host=$here/pockets-host
frame() { local n=${#1}; printf '%b' "$(printf '\\x%02x\\x%02x\\x%02x\\x%02x' $((n & 255)) $(((n >> 8) & 255)) 0 0)"; printf '%s' "$1"; }
# Every message the host wrote, one JSON object a line.
unframe() { python3 -c 'import sys, struct
b = sys.stdin.buffer.read(); i = 0
while i + 4 <= len(b):
    n = struct.unpack("<I", b[i:i + 4])[0]; print(b[i + 4:i + 4 + n].decode()); i += 4 + n'; }
# ask JSON: the host's answer to one request.
ask() { frame "$1" | "$host" | unframe | jq -c 'select(.id == 1)'; }
# send2 VALUE VALUE: both values over one connection, as the extension sends them; prints the
# stored flags of the two answers.
send2() { { frame "{\"id\":1,\"value\":\"$1\",\"rule\":\"test-key\",\"tab\":7}"; frame "{\"id\":2,\"value\":\"$2\",\"rule\":\"test-key\",\"tab\":7}"; } \
  | "$host" | unframe | jq -r 'select(.id) | .stored' | tr '\n' ' '; }
# send VALUE [TAB] [RULE]; clean TAB [fresh]
send() { ask "{\"id\":1,\"value\":\"$1\",\"rule\":\"${3:-test-key}\",\"tab\":${2:-7}}"; }
clean() { ask "{\"id\":1,\"clean\":true,\"fresh\":$([ "${2:-}" = fresh ] && echo true || echo false),\"tab\":$1}" | jq -r .guarded; }
# The tabs the host tells the extension to watch, as "TAB:ARMED-OR-0" words.
watchlist() { sleep 2 | "$host" | unframe | jq -r 'select(.watch) | .watch | map("\(.tab):\(if .armed > 0 then "armed" else 0 end)") | join(" ")'; }
armwait() { for _ in $(seq 1 30); do [ -s "$POCKETS_DIR/.~catch.$1" ] && return; sleep 0.1; done; }
K=pockets-test-
$p armed; check "armed is false with no catch" "$?" "1"
before=$($p ls | wc -l)
check "host refuses when nothing is armed" "$(send ${K}AAAAAAAAAAAAAAAAAAAAAAAA | jq -r .stored)" "false"
check "host stores nothing when not armed" "$($p ls | wc -l)" "$before"
$p catch x 5 2>/dev/null; check "catch requires --tab" "$?" "1"
$p catch x 5 --tab 7 2>/dev/null; check "catch requires --vendor" "$?" "1"

$p catch caught 30 --tab 7 --vendor test 2>"$work/catch.err" & cpid=$!; armwait caught
$p armed; check "armed is true while a catch waits" "$?" "0"
$p armed --tab 7; check "armed covers the catch's own tab" "$?" "0"
$p armed --tab 8; check "armed does not cover another tab" "$?" "1"
$p catch caught 5 --tab 9 --vendor test 2>/dev/null; check "a second catch for the same name is refused" "$?" "1"
$p catch other 5 --tab 7 --vendor test 2>/dev/null; check "a second catch for the same tab and vendor is refused" "$?" "1"
check "a key from another tab is refused" "$(send ${K}EEEEEEEEEEEEEEEEEEEEEEEE 8 | jq -r .stored)" "false"
check "a key from another vendor's rule is refused" "$(send ${K}EEEEEEEEEEEEEEEEEEEEEEEE 7 github-pat | jq -r .stored)" "false"
check "the host tells the extension to watch an armed tab" "$(watchlist)" "7:armed"
check "an empty value is refused" "$(send '' | jq -r .stored)" "false"
check "a value with a space is refused" "$(send 'a b' | jq -r .stored)" "false"
check "a non-string value is refused" "$(ask '{"id":1,"value":{"a":1},"rule":"test-key","tab":7}' | jq -r .stored)" "false"
check "answers carry the request's id" "$(frame '{"id":5,"clean":true,"tab":7}' | "$host" | unframe | jq -c 'select(.id) | .id')" "5"
$p armed --tab 7; check "refused values leave the catch armed" "$?" "0"
check "clean does not lift the guard while a catch is armed" "$(clean 7 fresh)" "true"
check "host accepts the key while armed, and the same key again" "$(send2 ${K}BBBBBBBBBBBBBBBBBBBBBBBB ${K}BBBBBBBBBBBBBBBBBBBBBBBB)" "true true "
wait $cpid; check "catch exits 0 once caught" "$?" "0"
check "catch reports the name and size, never the value" "$(grep -c 'caught caught (37 chars)' "$work/catch.err")" "1"
check "caught value is stored exactly" "$($p get caught)" "${K}BBBBBBBBBBBBBBBBBBBBBBBB"
$p armed --tab 7; check "the tab stays guarded after the catch until the page is clean" "$?" "0"
check "the host keeps watching a guarded tab" "$(watchlist)" "7:0"
check "a second key is refused" "$(send ${K}CCCCCCCCCCCCCCCCCCCCCCCC | jq -r .stored)" "false"
check "the second key did not overwrite the first" "$($p get caught)" "${K}BBBBBBBBBBBBBBBBBBBBBBBB"
check "clean lifts the guard after a catch" "$(clean 7)" "false"
$p armed --tab 7; check "the tab is not guarded once clean" "$?" "1"
check "the host stops watching it" "$(watchlist)" ""

$p catch two 30 --tab 7 --vendor test 2>"$work/two.err" & cpid=$!; armwait two
send2 ${K}PPPPPPPPPPPPPPPPPPPPPPPP ${K}QQQQQQQQQQQQQQQQQQQQQQQQ >/dev/null
wait $cpid; check "two different keys fail the catch" "$?" "1"
check "two different keys store nothing" "$($p ls | cut -f1 | grep -cx two)" "0"
check "clean does not lift a failed catch's guard" "$(clean 7)" "true"
check "a fresh page lifts a failed catch's guard" "$(clean 7 fresh)" "false"

$p catch late 1 --tab 7 --vendor test 2>/dev/null; check "catch times out with exit 1" "$?" "1"
$p armed --tab 7; check "a timed-out catch leaves the tab guarded" "$?" "0"
clean 7 fresh >/dev/null
$p armed --tab 7; check "a fresh page lifts it" "$?" "1"

sp=$(sh -c 'echo $$') # a process that has already exited
printf 'dead %s %s 7 test %s\n' 0123456789abcdef $(( $(date +%s) + 100 )) "$sp" > "$POCKETS_DIR/.~catch.dead"
check "a dead process's catch takes no key" "$(send ${K}DDDDDDDDDDDDDDDDDDDDDDDD | jq -r .stored)" "false"
check "a dead process's catch can be armed again" "$($p catch dead 1 --tab 7 --vendor test 2>&1 | grep -c already)" "0"
clean 7 fresh >/dev/null
check "host output never contains the value" "$(frame "{\"id\":1,\"value\":\"${K}DDDDDDDDDDDDDDDDDDDDDDDD\",\"rule\":\"test-key\",\"tab\":7}" | "$host" | grep -c DDDD)" "0"

# A value with shell syntax in it is refused even while armed.
$p catch meta 30 --tab 7 --vendor test 2>/dev/null & cpid=$!; armwait meta
# shellcheck disable=SC2016 # the $( ) is the test value
bad=$K'$(id)AAAAAAAAAAAAAAAAA'
check "a value with shell syntax is refused" "$(send "$bad" | jq -r .reason)" "not a key"
check "a value with a semicolon is refused" "$(send "${K}AAAAAAAAAAAAAAAAAAAAAAA;" | jq -r .reason)" "not a key"
# A tab id with a leading zero is the same tab.
$p armed --tab 07; check "armed --tab 07 sees tab 7's catch" "$?" "0"
kill "$cpid" 2>/dev/null; wait "$cpid" 2>/dev/null
clean 7 fresh >/dev/null
$p catch lead 30 --tab 08 --vendor test 2>/dev/null & cpid=$!; armwait lead
$p armed --tab 8; check "catch --tab 08 guards tab 8" "$?" "0"
check "watched names it as tab 8" "$($p watched | cut -d' ' -f1)" "8"
kill "$cpid" 2>/dev/null; wait "$cpid" 2>/dev/null
clean 8 fresh >/dev/null
# watched removes the files it skips, so the host stops checking them.
echo "100 live" > "$POCKETS_DIR/.~guard.9"
$p watched >/dev/null
check "watched removes an expired guard" "$(set -- "$POCKETS_DIR"/.~guard.*; [ -e "$1" ] && echo $# || echo 0)" "0"
# catch waits for the extension to say it is reading the tab, and warns if it never does.
POCKETS_SCAN_WAIT=1 $p catch slow 2 --tab 7 --vendor test 2>"$work/slow.err"
check "catch warns when the extension is not reading the tab" "$(grep -c 'not reading tab 7' "$work/slow.err")" "1"
clean 7 fresh >/dev/null
(sleep 0.5; $p _scanning 7) & POCKETS_SCAN_WAIT=5 $p catch quick 2 --tab 7 --vendor test 2>"$work/quick.err"
check "catch does not warn once the extension says it is reading" "$(grep -c 'not reading' "$work/quick.err")" "0"
check "the scanning note is used up" "$(set -- "$POCKETS_DIR"/.~scan.*; [ -e "$1" ] && echo $# || echo 0)" "0"
# reload-extension leaves a note for the host, and gives up if no host takes it.
check "reload-extension fails with no host running" "$($p reload-extension 2>/dev/null; echo $?)" "1"
check "it removes its note when it gives up" "$(set -- "$POCKETS_DIR"/.~reload; [ -e "$1" ] && echo 1 || echo 0)" "0"
check "the host passes a reload on" "$( ($p reload-extension 2>/dev/null &) ; sleep 1 | "$host" | unframe | jq -r 'select(.reload) | .reload')" "true"
clean 7 fresh >/dev/null
$p rm caught

if [ "${POCKETS_TEST_CLIPBOARD:-}" = 1 ]; then
  export POCKETS_CLEAR_AFTER=2
  $p set c "clipboard round trip" && $p use c 2>/dev/null && $p grab d 2>/dev/null
  check "use then grab round-trips" "$($p get d)" "clipboard round trip"
  check "grab clears the clipboard" "$($p grab e 2>&1 >/dev/null | grep -c empty)" "1"
  $p use c 2>/dev/null; sleep 4
  check "use clears the real clipboard after POCKETS_CLEAR_AFTER" "$($p grab e 2>&1 >/dev/null | grep -c empty)" "1"
fi

if [ $fails = 0 ]; then echo "all passed"; else echo "$fails failed"; exit 1; fi
