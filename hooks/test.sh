#!/usr/bin/env bash
# shellcheck disable=SC2016  # the commands are test data, meant to stay unexpanded
# Tests the Claude Code guard hook against commands it must allow and commands it must block.
set -uo pipefail
hook=$(cd "$(dirname "$0")" && pwd)/claude-code-guard.sh
fails=0
run() { jq -n --arg c "$1" '{tool_name:"Bash",tool_input:{command:$c}}' | "$hook"; }
expect() {
  local want=$1 cmd=$2 got
  if run "$cmd" | grep -q '"deny"'; then got=block; else got=allow; fi
  if [ "$got" = "$want" ]; then echo "ok   $want: $cmd"; else echo "FAIL want $want, got $got: $cmd"; fails=$((fails+1)); fi
}

expect allow 'ls -la'
expect allow 'OPENAI_API_KEY=$(pockets get openai) ./run.sh'
expect allow 'KEY=`pockets get openai` ./run.sh'
expect allow 'pockets get openai > ~/.config/openai/key'
expect allow 'pockets get gh | gh secret set TOKEN'
expect allow 'pockets ls'
expect allow 'pockets grab openai && pockets get openai >"$f"'
expect allow 'echo "run pockets get NAME" > notes.txt'
expect block 'pockets get openai'
expect block 'pockets get openai; echo done'
expect block 'pockets get openai && echo ok'
expect block 'pockets get openai | cat'
expect block 'pockets get openai | head -c 10'
expect block 'pockets get openai >&2'
expect block 'pockets get openai 2>/dev/null'
expect block 'X=$(pockets get a) cmd; pockets get b'
expect block 'echo $(pockets get openai)'
expect block 'printf "%s" "$(pockets get openai)"'
expect allow "echo 'pockets get openai'"
expect allow 'git commit -m "first line

it blocks pockets get output that reaches the transcript"'
expect block 'echo start
pockets get openai'
expect allow 'X=$(pockets get "openai") ./run'
expect allow "X=\$(pockets get 'openai') ./run"
expect block 'pockets  get openai'
expect block 'pockets get openai > /dev/stdout'
expect block 'pockets get openai | grep .'
expect block 'pockets get openai | tr -d x'
expect allow 'pockets get openai | gh secret set TOKEN --body-file -'
expect allow 'curl -H "Authorization: Bearer $(pockets get openai)" https://example.com'

# Without jq the hook must refuse (exit 2), not let the command through.
nojq=$(mktemp -d); trap 'rm -rf "$nojq"' EXIT
for t in bash cat tr sed; do ln -s "$(command -v $t)" "$nojq/$t"; done
printf '%s' '{"tool_name":"Bash","tool_input":{"command":"pockets get openai"}}' | PATH=$nojq bash "$hook" 2>/dev/null
got=$?
if [ "$got" = 2 ]; then echo "ok   refuses when jq is missing"; else echo "FAIL want exit 2 without jq, got $got"; fails=$((fails+1)); fi

# The browser guard, against a real pockets in a throwaway directory with a catch armed for tab 7.
guard=$(cd "$(dirname "$0")" && pwd)/claude-chrome-guard.sh
gdir=$(mktemp -d); trap 'rm -rf "$nojq" "$gdir"' EXIT
export POCKETS_DIR=$gdir/p POCKETS_BIN
POCKETS_BIN=$(cd "$(dirname "$0")/.." && pwd)/pockets
gexpect() {
  local want=$1 tool=$2 action=$3 tab=$4 got
  if jq -n --arg t "mcp__claude-in-chrome__$tool" --arg a "$action" --argjson tab "$tab" \
      '{tool_name:$t,tool_input:({action:$a,tabId:$tab}|with_entries(select(.value != "" and .value != null)))}' \
      | "$guard" | grep -q '"deny"'; then got=block; else got=allow; fi
  if [ "$got" = "$want" ]; then echo "ok   guard $want: $tool $action tab $tab"; else echo "FAIL guard want $want, got $got: $tool $action tab $tab"; fails=$((fails+1)); fi
}
expect block 'cat "$XDG_RUNTIME_DIR/pockets/openai"'
expect block 'cat /run/user/1000/pockets/openai'
expect block 'head -c 99 "${POCKETS_DIR}/openai"'
expect block 'ls "$XDG_RUNTIME_DIR/pockets/"'
expect block 'cat /run/user/1000/pockets/*'
expect block 'grep -r . /run/user/1000/pockets/'
expect block 'cat /run/user/$(id -u)/pockets/x'
expect block 'cd $XDG_RUNTIME_DIR/pockets && cat x'
expect block 'cat "$(pockets _dir)"/x'
expect block 'pockets _clean 5 fresh'
expect block 'rm "$HOME/x/.~guard.5"'
expect block 'bash -c "pockets get x"'
expect block "sh -c 'pockets get x'"
expect block 'pockets get x | /bin/cat'
expect block 'pockets get x | xargs echo'
expect block 'pockets get x >> /dev/stdout'
expect block 'pockets get x > /proc/self/fd/1'
expect allow 'git commit -m "pockets _dir is internal"' # quoted text that is not run
expect allow 'pockets armed --tab 7'
fexpect() {
  local want=$1 tool=$2 input=$3 got
  if jq -n --arg t "$tool" --argjson i "$input" '{tool_name:$t,tool_input:$i}' | "$hook" | grep -q '"deny"'; then got=block; else got=allow; fi
  if [ "$got" = "$want" ]; then echo "ok   $want: $tool $input"; else echo "FAIL want $want, got $got: $tool $input"; fails=$((fails+1)); fi
}
fexpect block Read '{"file_path":"/run/user/1000/pockets/openai"}'
fexpect block Grep '{"pattern":".","path":"/run/user/1000/pockets"}'
fexpect block Glob '{"pattern":"/tmp/pockets-1000/*"}'
fexpect allow Read '{"file_path":"/home/me/src/pockets/README.md"}'

# rexpect WANT LABEL JSON: run the guard on raw input.
rexpect() {
  local got
  if printf '%s' "$3" | "$guard" | grep -q '"deny"'; then got=block; else got=allow; fi
  if [ "$got" = "$1" ]; then echo "ok   guard $1: $2"; else echo "FAIL guard want $1, got $got: $2"; fails=$((fails+1)); fi
}
gexpect allow computer screenshot 7
"$POCKETS_BIN" catch k 30 --tab 7 --vendor test 2>/dev/null & gpid=$!
for _ in $(seq 1 30); do "$POCKETS_BIN" armed --tab 7 && break; sleep 0.1; done
gexpect block computer screenshot 7
gexpect block computer zoom 7
gexpect block computer scroll 7
gexpect block computer "" 7
gexpect block get_page_text "" 7
gexpect block read_page "" 7
gexpect block find "" 7
gexpect block javascript_tool "" 7
gexpect block gif_creator "" 7
gexpect block browser_batch "" null
rexpect block "browser_batch naming tab 8 but reading tab 7" \
  '{"tool_name":"mcp__claude-in-chrome__browser_batch","tool_input":{"tabId":8,"actions":[{"tool":"get_page_text","tabId":7}]}}'
gexpect allow computer left_click 7
gexpect allow computer type 7
gexpect allow navigate "" 7
gexpect allow computer screenshot 8
gexpect allow get_page_text "" 8
kill $gpid 2>/dev/null; wait $gpid 2>/dev/null
gexpect block computer screenshot 7
echo "(the tab stays guarded after a failed catch, until it loads a new page)"
"$POCKETS_BIN" _clean 7 fresh >/dev/null
gexpect allow computer screenshot 7
POCKETS_BIN=$gdir/missing gexpect block computer screenshot 8
POCKETS_DIR=$gdir/notadir; : > "$gdir/notadir"
gexpect block computer screenshot 8
POCKETS_DIR=$gdir/p

if [ $fails = 0 ]; then echo "all passed"; else echo "$fails failed"; exit 1; fi
