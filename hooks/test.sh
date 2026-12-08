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
expect allow 'curl -H "Authorization: Bearer $(pockets get openai)" https://example.com'

if [ $fails = 0 ]; then echo "all passed"; else echo "$fails failed"; exit 1; fi
