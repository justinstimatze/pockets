#!/usr/bin/env bash
# Claude Code PreToolUse hook for Bash: blocks a command that would print a pocket's value into the
# agent's transcript. `pockets get NAME` is allowed where its output is captured: inside $( ) or
# backticks, redirected with > to a file, or piped into another command. It is blocked when its
# output reaches the transcript: bare, followed by ; && || or a newline, redirected to stderr with
# >&, passed to echo or printf, or piped into a command that only displays it (cat, head, tail,
# tee, less, od, xxd, base64). Text inside quotes that cannot expand is ignored.
set -uo pipefail
input=$(cat)
case "$input" in *"pockets get"*) ;; *) exit 0 ;; esac
cmd=$(printf '%s' "$input" | jq -r '.tool_input.command // empty' 2>/dev/null)
[ -n "$cmd" ] || exit 0

n='[A-Za-z0-9][A-Za-z0-9._-]*'
# -z reads the whole command as one record, so a quoted string spanning lines is seen whole.
rest=$(printf '%s' "$cmd" | sed -zE \
  -e "s/(^|[;&|[:space:]])(echo|printf)[^;&|]*(\\\$\\(|\`)[[:space:]]*pockets get/UNSAFE/g" \
  -e "s/'[^']*'//g" \
  -e "s/\"[^\"\$\`]*\"//g" \
  -e "s/pockets get ${n}[[:space:]]*>&/UNSAFE/g" \
  -e "s/pockets get ${n}[[:space:]]*\\|[[:space:]]*(cat|head|tail|tee|less|more|od|xxd|hexdump|base64|strings)([^A-Za-z0-9_-]|\$)/UNSAFE/g" \
  -e "s/\\\$\\([[:space:]]*pockets get ${n}[[:space:]]*\\)//g" \
  -e "s/\`[[:space:]]*pockets get ${n}[[:space:]]*\`//g" \
  -e "s/pockets get ${n}[[:space:]]*>[^&]//g" \
  -e "s/pockets get ${n}[[:space:]]*\\|//g")

case "$rest" in *"pockets get"*|*UNSAFE*) ;; *) exit 0 ;; esac

reason="This command prints a pocket's value, which puts the key into this conversation. Use it where its output is captured: VAR=\$(pockets get NAME) some-command, pockets get NAME > file, or pockets get NAME | some-command. If you need to check that a pocket exists, pockets ls shows names and sizes only."
jq -n --arg r "$reason" '{hookSpecificOutput:{hookEventName:"PreToolUse",permissionDecision:"deny",permissionDecisionReason:$r}}'
