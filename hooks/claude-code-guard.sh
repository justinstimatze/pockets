#!/usr/bin/env bash
# Claude Code PreToolUse hook for Bash: blocks a command that would print a pocket's value into the
# agent's transcript.
#
# `pockets get NAME` is allowed where its output is captured: inside $( ) or backticks, redirected
# to a file, or piped into a command that consumes it. It is blocked when the output reaches the
# transcript: run bare, passed to echo or printf, sent to stderr or /dev/stdout, or piped into a
# command that prints what it reads. Mentions inside quotes that cannot expand are ignored.
#
# It reads the command text only. A value captured into a variable and printed later, or printed by
# a script that calls pockets itself, is not caught. Needs jq; the sed is POSIX ERE, so BSD and GNU
# sed both work. If jq is missing the hook refuses any command that mentions pockets get.
set -uo pipefail

deny() {
  jq -n --arg r "$1" '{hookSpecificOutput:{hookEventName:"PreToolUse",permissionDecision:"deny",permissionDecisionReason:$r}}' 2>/dev/null \
    || { echo "$1" >&2; exit 2; }
  exit 0
}

input=$(cat)
case "$input" in *pockets*get*|*pockets/*|*pockets-*|*POCKETS_DIR*) ;; *) exit 0 ;; esac
command -v jq >/dev/null || { echo "pockets guard: jq is not installed, so commands that mention pockets get are refused" >&2; exit 2; }
cmd=$(printf '%s' "$input" | jq -r '.tool_input.command // empty' 2>/dev/null) || exit 0
[ -n "$cmd" ] || exit 0

# A pocket's file named by its path, as in cat "$XDG_RUNTIME_DIR/pockets/openai", is refused
# whatever the command does with it: pockets get is the way to read one.
if printf '%s' "$cmd" | grep -Eq '(XDG_RUNTIME_DIR\}?|/run/user/[0-9]+|TMPDIR\}?|/tmp)/pockets(-[0-9]+)?/[A-Za-z0-9]|POCKETS_DIR\}?"?/[A-Za-z0-9]'; then
  deny "This command names a pocket's file by its path. Read a pocket with pockets get, inside the command that needs it, as \$(pockets get NAME)."
fi

# One line with single spaces, so a quoted string spanning lines and doubled spaces are seen whole.
flat=$(printf '%s' "$cmd" | tr '\n\t' '  ' | tr -s ' ')
n="[\"']?[A-Za-z0-9][A-Za-z0-9._-]*[\"']?"
printers='cat|head|tail|tee|less|more|od|xxd|hexdump|base64|strings|grep|egrep|rg|tr|jq|sed|awk|cut|rev|sort|uniq|fold|column|nl|wc'
rest=$(printf '%s' "$flat" | sed -E \
  -e "s/(^|[;&| ])(echo|printf)[^;&|]*(\\\$\\(|\`) ?pockets get/UNSAFE/g" \
  -e "s/pockets get $n ?>&/UNSAFE/g" \
  -e "s#pockets get $n ?> ?/dev/(stdout|stderr|tty|fd/[12])#UNSAFE#g" \
  -e "s/pockets get $n ?\\| ?($printers)([^A-Za-z0-9_-]|\$)/UNSAFE/g" \
  -e "s/\\\$\\( ?pockets get $n ?\\)//g" \
  -e "s/\`pockets get $n ?\`//g" \
  -e "s/pockets get $n ?>[^&]//g" \
  -e "s/pockets get $n ?\\|//g" \
  -e "s/'[^']*'//g" \
  -e "s/\"[^\"\$\`]*\"//g") || deny "pockets guard could not check this command, so it is refused."

case "$rest" in *"pockets get"*|*UNSAFE*) ;; *) exit 0 ;; esac
deny "This command prints a pocket's value, which puts the key into this conversation. Use it where its output is captured: VAR=\$(pockets get NAME) some-command, pockets get NAME > file, or pockets get NAME | some-command. To check that a pocket exists, pockets ls shows names and sizes only."
