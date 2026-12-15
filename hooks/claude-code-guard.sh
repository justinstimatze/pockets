#!/usr/bin/env bash
# Claude Code PreToolUse hook for Bash, Read, Grep and Glob: blocks a command that would print a
# pocket's value into the agent's transcript, and any of these tools naming the pockets directory.
#
# `pockets get NAME` is allowed where its output is captured: inside $( ) or backticks, redirected
# to a file, or piped into a command that consumes it. It is blocked when the output reaches the
# transcript: run bare, passed to echo or printf, sent to stderr or /dev/stdout, or piped into a
# command that prints what it reads. Mentions inside quotes that cannot expand are ignored.
#
# It reads the command text only, so it stops mistakes, not an agent set on reading a key: a value
# captured into a variable and printed later, a command name built at run time, or a script that
# calls pockets itself all get past it. It also refuses pockets' internal commands (pockets _NAME)
# and its state files (.~catch and the like), which only pockets-host uses. Needs jq; the sed is POSIX ERE, so BSD and GNU
# sed both work. If jq is missing the hook refuses any command that mentions pockets get.
set -uo pipefail

deny() {
  jq -n --arg r "$1" '{hookSpecificOutput:{hookEventName:"PreToolUse",permissionDecision:"deny",permissionDecisionReason:$r}}' 2>/dev/null \
    || { echo "$1" >&2; exit 2; }
  exit 0
}

input=$(cat)
case "$input" in *pockets*|*POCKETS_DIR*|*'.~'*) ;; *) exit 0 ;; esac
command -v jq >/dev/null || { echo "pockets guard: jq is not installed, so tool calls that mention pockets are refused" >&2; exit 2; }
# Every string in the tool's input: a Bash command, or a Read, Grep or Glob path or pattern.
all=$(printf '%s' "$input" | jq -r '[.tool_input | .. | strings] | join("\n")' 2>/dev/null) || exit 0

# The pockets directory named by its path, as in cat "$XDG_RUNTIME_DIR/pockets/openai", is refused
# whatever the tool does with it: pockets get is the way to read a pocket, pockets ls to list them.
if printf '%s' "$all" | grep -Eq '(XDG_RUNTIME_DIR\}?|/run/user/([0-9]+|\$\(id -u\)|\$\{?UID\}?)|TMPDIR\}?|/tmp)/pockets(-[0-9]+)?([/"'"'"' *]|$)|\$\{?POCKETS_DIR'; then
  deny "This names the pockets directory by its path. Read a pocket with pockets get, inside the command that needs it, as \$(pockets get NAME); list them with pockets ls."
fi
internal='(^|[^A-Za-z0-9_-])pockets +_[a-z]|\.~(catch|guard|cand|scan|tmp|waiting|reload)'
internal_msg="pockets' internal commands and state files are for pockets-host only. To see whether a tab is guarded, run pockets armed --tab ID."

cmd=$(printf '%s' "$input" | jq -r '.tool_input.command // empty' 2>/dev/null) || exit 0
if [ -z "$cmd" ]; then printf '%s' "$all" | grep -Eq "$internal" && deny "$internal_msg"; exit 0; fi

# One line with single spaces, so a quoted string spanning lines and doubled spaces are seen whole.
flat=$(printf '%s' "$cmd" | tr '\n\t' '  ' | tr -s ' ')
n="[\"']?[A-Za-z0-9][A-Za-z0-9._-]*[\"']?"
printers='([^ |]*/|\\)?(cat|head|tail|tee|less|more|od|xxd|hexdump|base64|strings|grep|egrep|rg|tr|jq|sed|awk|cut|rev|sort|uniq|fold|column|nl|wc|xargs|python3?|perl|ruby|node)'
# Quoted text is a command when given to a shell (bash -c "...", eval "..."), so it is then
# checked like the rest. Otherwise it is only a string, unless double quotes hold a $ or backquote.
sq="s/'[^']*'//g" dq="s/\"[^\"\$\`]*\"//g"
if printf '%s' "$flat" | grep -Eq '(^|[;&|( ])(ba|z|da|k)?sh +(-[a-z]+ +)*-[a-z]*c|(^|[;&|( ])eval '; then sq='s/^$//' dq='s/^$//'; fi
rest=$(printf '%s' "$flat" | sed -E \
  -e "s/(^|[;&| ])(echo|printf)[^;&|]*(\\\$\\(|\`) ?pockets get/UNSAFE/g" \
  -e "s/pockets get $n ?>&/UNSAFE/g" \
  -e "s#pockets get $n ?>>? ?/(dev/(stdout|stderr|tty|pts/[0-9]+|fd/[12])|proc/self/fd/[12])#UNSAFE#g" \
  -e "s#pockets get $n ?\\| ?$printers([^A-Za-z0-9_-]|\$)#UNSAFE#g" \
  -e "s/\\\$\\( ?pockets get $n ?\\)//g" \
  -e "s/\`pockets get $n ?\`//g" \
  -e "s/pockets get $n ?>[^&]//g" \
  -e "s/pockets get $n ?\\|//g" \
  -e "$sq" \
  -e "$dq") || deny "pockets guard could not check this command, so it is refused."

# Internal commands and state files count only outside quoted text that is not run.
printf '%s' "$rest" | grep -Eq "$internal" && deny "$internal_msg"
case "$rest" in *"pockets get"*|*UNSAFE*) ;; *) exit 0 ;; esac
deny "This command prints a pocket's value, which puts the key into this conversation. Use it where its output is captured: VAR=\$(pockets get NAME) some-command, pockets get NAME > file, or pockets get NAME | some-command. To check that a pocket exists, pockets ls shows names and sizes only."
