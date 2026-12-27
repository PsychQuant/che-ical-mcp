#!/bin/bash
# Multi-day guard (#743). PreToolUse hook for create_event, create_events_batch and update_event: refuses a
# period of days that is about to be written as a timed event, and tells Claude how to send it as an all-day
# event. The judgement is the server's own (`--check-event-input`, Sources/CheICalMCP/MultiDayGuard.swift).
# A refusal is one JSON object on stdout with exit 0. Every failure is silent and exits 0, so a broken hook
# never blocks a call (exit 2 would).
bin="$HOME/bin/CheICalMCP"   # where che-ical-mcp-wrapper.sh installs it
[ -x "$bin" ] || exit 0
# An older binary does not know the option and would start as a server, so it is looked for in the file first.
LC_ALL=C grep -qF -e '--check-event-input' "$bin" 2>/dev/null || exit 0
answer="$("$bin" --check-event-input 2>/dev/null)" || exit 0
case "$answer" in
  '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny",'*'"}}') printf '%s\n' "$answer" ;;
esac
exit 0
