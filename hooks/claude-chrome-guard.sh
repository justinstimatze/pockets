#!/usr/bin/env bash
# Claude Code PreToolUse hook for the Claude in Chrome tools. While a tab may be showing a key
# (`pockets armed --tab ID` succeeds: a catch is armed for it, its guard has not been lifted, or a
# `pockets grab --wait` covers it), it blocks every tool that could return that tab's content, so
# the key cannot reach the transcript.
#
# Allowed while guarded: clicks, typing, keys and hovering, which return no page content, and
# navigation and tab management. Screenshots, zoom, page reads, find, JavaScript, console and
# network reads, form tools, GIF recording and browser_batch are blocked. Find the button that
# reveals the key before arming. The guard lifts once the extension has masked the key and finds
# no key on the page; if nothing was caught, once the tab loads a new page.
#
# It fails closed: if jq or pockets cannot be found, or pockets cannot answer, browser tools are
# refused. Wire it with matcher mcp__claude-in-chrome__.* (see README). It finds pockets at
# POCKETS_BIN, on PATH, or in ~/.local/bin.
set -uo pipefail

deny() {
  jq -n --arg r "$1" '{hookSpecificOutput:{hookEventName:"PreToolUse",permissionDecision:"deny",permissionDecisionReason:$r}}' 2>/dev/null \
    || { echo "$1" >&2; exit 2; }
  exit 0
}

input=$(cat)
command -v jq >/dev/null || { echo "pockets chrome guard: jq is not installed, so browser tools are refused" >&2; exit 2; }
p=${POCKETS_BIN:-$(command -v pockets || echo "$HOME/.local/bin/pockets")}
[ -x "$p" ] || deny "pockets chrome guard: pockets was not found at $p, so it cannot tell whether a tab shows a key. Install pockets or set POCKETS_BIN."

# Several agents share one browser, so only calls that touch a guarded tab are blocked. Every
# tabId anywhere in the input counts, so a browser_batch cannot name one tab and read another. A
# call with no numeric tab id is checked against every tab.
tabs=()
while IFS= read -r t; do tabs+=("$t"); done < <(printf '%s' "$input" | jq -r '[.tool_input | .. | objects | .tabId? // empty] | unique | .[] | tostring' 2>/dev/null)
[ ${#tabs[@]} -gt 0 ] || tabs=(-)
guarded=0
for t in "${tabs[@]}"; do
  if [[ $t =~ ^[0-9]+$ ]]; then "$p" armed --tab "$t" 2>/dev/null; else "$p" armed 2>/dev/null; fi
  rc=$?
  # 1 is "not guarded"; anything else, an error included, counts as guarded.
  [ $rc = 1 ] || { guarded=1; break; }
done
[ $guarded = 1 ] || exit 0

tool=$(printf '%s' "$input" | jq -r '.tool_name // empty' 2>/dev/null)
action=$(printf '%s' "$input" | jq -r '.tool_input.action // empty' 2>/dev/null)
tool=${tool#mcp__claude-in-chrome__}

case "$tool" in
  computer)
    case "$action" in
      left_click|right_click|double_click|triple_click|left_click_drag|type|key|hover) exit 0 ;;
    esac ;;
  navigate|tabs_context_mcp|tabs_create_mcp|tabs_close_mcp|list_connected_browsers|select_browser|switch_browser|resize_window)
    exit 0 ;;
esac
deny "A tab may be showing a key that pockets is catching, so tools that return its content are blocked. Clicks, typing, keys and navigation are allowed. The block lifts once the key is caught and masked on the page; if pockets catch failed, navigate the tab to another page."
