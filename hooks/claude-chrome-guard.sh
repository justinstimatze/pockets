#!/usr/bin/env bash
# Claude Code PreToolUse hook for the Claude in Chrome tools: while `pockets catch` is armed for a
# tab, it blocks every tool that would return that tab's content to the agent, so a key shown there
# cannot reach the transcript before the extension has caught it and masked it.
#
# Clicks, typing, keys, scrolling, navigation and tab management stay allowed, so the agent can
# still press the button that reveals the key. Find the button before arming: `find`, screenshots
# and page reads are what this blocks. Once the key is caught the catch disarms itself, the page
# shows "[saved to pockets as NAME]" in place of the key, and every tool is allowed again.
#
# Wire it with matcher mcp__claude-in-chrome__.* (see README). Needs jq. It finds pockets on PATH,
# or at POCKETS_BIN.
set -uo pipefail

deny() {
  jq -n --arg r "$1" '{hookSpecificOutput:{hookEventName:"PreToolUse",permissionDecision:"deny",permissionDecisionReason:$r}}' 2>/dev/null \
    || { echo "$1" >&2; exit 2; }
  exit 0
}

input=$(cat)
p=${POCKETS_BIN:-$(command -v pockets || echo "$HOME/.local/bin/pockets")}
[ -x "$p" ] || exit 0
tab=$(printf '%s' "$input" | jq -r '.tool_input.tabId // empty' 2>/dev/null)
# Several agents share one browser: only calls on a tab a catch covers are blocked. A call with no
# tab id is checked against every armed catch.
if [[ $tab =~ ^[0-9]+$ ]]; then "$p" armed --tab "$tab" 2>/dev/null || exit 0
else "$p" armed 2>/dev/null || exit 0; fi

command -v jq >/dev/null || { echo "pockets chrome guard: a catch is armed and jq is missing, so browser tools are refused" >&2; exit 2; }
tool=$(printf '%s' "$input" | jq -r '.tool_name // empty' 2>/dev/null)
action=$(printf '%s' "$input" | jq -r '.tool_input.action // empty' 2>/dev/null)
tool=${tool#mcp__claude-in-chrome__}

case "$tool" in
  computer)
    case "$action" in
      screenshot|zoom) ;;
      *) exit 0 ;;
    esac ;;
  navigate|tabs_context_mcp|tabs_create_mcp|tabs_close_mcp|list_connected_browsers|select_browser|switch_browser|resize_window|gif_creator)
    exit 0 ;;
esac
deny "A pockets catch is armed, so tools that return page content are blocked until the key is caught: the page may be showing it. Clicks, keys and navigation are allowed. Wait for pockets catch to report the key, then look again."
