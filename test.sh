#!/usr/bin/env bash
# Tests pockets against a throwaway directory. Leaves the system clipboard alone unless
# POCKETS_TEST_CLIPBOARD=1.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
p=$here/pockets
POCKETS_DIR=$(mktemp -d); export POCKETS_DIR
trap 'rm -rf "$POCKETS_DIR"' EXIT
fails=0
check() { if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: got [$2] want [$3]"; fails=$((fails+1)); fi; }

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
check "dir is private" "$(stat -c %a "$POCKETS_DIR" 2>/dev/null || stat -f %Lp "$POCKETS_DIR")" "700"
check "file is private" "$(stat -c %a "$POCKETS_DIR/b" 2>/dev/null || stat -f %Lp "$POCKETS_DIR/b")" "600"

if [ "${POCKETS_TEST_CLIPBOARD:-}" = 1 ]; then
  export POCKETS_CLEAR_AFTER=2
  $p set c "clipboard round trip" && $p use c 2>/dev/null && $p grab d 2>/dev/null
  check "use then grab round-trips" "$($p get d)" "clipboard round trip"
  check "grab clears the clipboard" "$($p grab e 2>&1 >/dev/null | grep -c empty)" "1"
  $p use c 2>/dev/null; sleep 4
  check "use clears the clipboard after POCKETS_CLEAR_AFTER" "$($p grab e 2>&1 >/dev/null | grep -c empty)" "1"
fi

if [ $fails = 0 ]; then echo "all passed"; else echo "$fails failed"; exit 1; fi
