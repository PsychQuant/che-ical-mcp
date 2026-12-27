#!/bin/bash
# Tests for plugin/hooks/multi-day-guard.sh, the PreToolUse hook that keeps a period of days from being
# written as a timed event (#743). Contract: openspec/specs/multi-day-period-guard/spec.md.
#
# Hermetic: HOME and CLAUDE_PLUGIN_DATA are temp dirs and TZ is fixed. The hook gets the JSON Claude Code
# would send; no calendar is read or written, and the MCP server is not called.
# Run: bash scripts/tests/multi-day-guard-test.sh
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
HOOK="$PROJECT_DIR/plugin/hooks/multi-day-guard.sh"
HOOKS_JSON="$PROJECT_DIR/plugin/hooks/hooks.json"
SKILL="$PROJECT_DIR/plugin/skills/calendar-management/SKILL.md"
QUICK="$PROJECT_DIR/plugin/commands/quick-event.md"

TMP=$(mktemp -d "${TMPDIR:-/tmp}/multi-day-guard-test.XXXXXX")
trap 'rm -rf "$TMP"' EXIT
PASS=0
FAIL=0
ok()  { echo "✓ $1"; PASS=$((PASS+1)); }
bad() { echo "✗ $1"; FAIL=$((FAIL+1)); }
has() { if printf '%s' "$2" | grep -qF -- "$3"; then ok "$1"; else bad "$1 (no '$3' in: $2)"; fi; }
# an empty text proves nothing, so it fails
hasnt() { if [ -z "$2" ] || printf '%s' "$2" | grep -qF -- "$3"; then bad "$1 ('$3' found, or no text)"; else ok "$1"; fi; }

export HOME="$TMP/home"
export TZ=Asia/Taipei
export CLAUDE_PLUGIN_DATA="$TMP/data"
RECORDS="$CLAUDE_PLUGIN_DATA/multi-day-guard"
mkdir -p "$HOME" "$CLAUDE_PLUGIN_DATA"

# run: gives the hook the file $TMP/in; sets OUT and RC, and leaves both streams in files for `silent`
run() { bash "$HOOK" <"$TMP/in" >"$TMP/out" 2>"$TMP/err"; RC=$?; OUT=$(cat "$TMP/out"); }
# call <tool> <tool_input JSON> [session]: what Claude Code sends; sets OUT and RC
SERVER=mcp__plugin_che-ical-mcp_ical__
call() {
  printf '{"session_id":"%s","hook_event_name":"PreToolUse","tool_name":"%s","tool_input":%s}' \
    "${3:-s1}" "$SERVER$1" "$2" >"$TMP/in"
  run
}
# the reason of a refusal: the whole of stdout must be one JSON object with the documented fields
reason() {
  printf '%s' "$OUT" | python3 -c '
import json, sys
h = json.load(sys.stdin)
assert list(h) == ["hookSpecificOutput"]
h = h["hookSpecificOutput"]
assert h["hookEventName"] == "PreToolUse" and h["permissionDecision"] == "deny"
print(h["permissionDecisionReason"])' 2>/dev/null
}
denied() {  # denied <name>; sets WHY
  WHY=$(reason)
  if [ "$RC" = 0 ] && [ -n "$WHY" ]; then ok "$1"; else bad "$1 (rc $RC, stdout: $OUT, stderr: $(cat "$TMP/err"))"; fi
}
silent() { [ "$RC" = 0 ] && [ ! -s "$TMP/out" ] && [ ! -s "$TMP/err" ]; }   # zero bytes, not a blank line
passes() { if silent; then ok "$1"; else bad "$1 (rc $RC, stdout: $OUT, stderr: $(cat "$TMP/err"))"; fi; }
span() { printf '{"title":"t","calendar_name":"c","start_time":"%s","end_time":"%s"%s}' "$1" "$2" "${3:-}"; }

# --- a period of whole days ----------------------------------------------------------------
# spectra-scenario: multi-day-period-guard / A week is sent from midnight to the last second / five days from midnight
WEEK=$(span 2026-10-26T00:00:00+08:00 2026-10-30T23:59:59+08:00)
call create_event "$WEEK"
denied "five days from midnight to 23:59:59 are refused"
has "  the reason gives the all-day dates" "$WHY" '-> all_day: true, start_time: "2026-10-26", end_time: "2026-10-31"'
hasnt "  the reason offers no second try" "$WHY" "unchanged"
call create_event "$WEEK"
denied "the same period sent again is refused again"

# spectra-scenario: multi-day-period-guard / A week is sent with a shifted start / five days from 01:45
call create_event "$(span 2026-12-21T01:45:00+08:00 2026-12-26T01:44:59+08:00)"
denied "five days less a second from 01:45 are refused"
has "  the reason gives the all-day dates" "$WHY" '-> all_day: true, start_time: "2026-12-21", end_time: "2026-12-26"'
hasnt "  the reason offers no second try" "$WHY" "unchanged"

whole() {  # whole <name> <start> <end> <more fields> <first day> <day after the last>
  call create_event "$(span "$2" "$3" "$4")"
  denied "refused: $1"
  has "  its all-day dates" "$WHY" "start_time: \"$5\", end_time: \"$6\""
  hasnt "  no second try" "$WHY" "unchanged"
}
whole "midnight to midnight, no offset" 2026-10-26T00:00:00 2026-10-31T00:00:00 "" 2026-10-26 2026-10-31
whole "date-only values" 2026-10-26 2026-10-31 "" 2026-10-26 2026-10-31
whole "no seconds, end 23:59" 2026-10-26T00:00+08:00 2026-10-30T23:59+08:00 "" 2026-10-26 2026-10-31
whole "one day, midnight to midnight" 2026-10-26T00:00:00 2026-10-27T00:00:00 "" 2026-10-26 2026-10-27
whole "local midnights written in UTC" 2026-10-25T16:00:00Z 2026-10-30T15:59:59Z "" 2026-10-26 2026-10-31
whole "midnights of the row's timezone" 2026-10-25T15:00:00Z 2026-10-30T15:00:00Z ',"timezone":"Asia/Tokyo"' 2026-10-26 2026-10-31
whole "midnights as written, in another zone than the Mac's" 2026-10-26T00:00:00+09:00 2026-10-31T00:00:00+09:00 "" 2026-10-26 2026-10-31
whole "midnights across the end of summer time" 2026-10-24T00:00:00+02:00 2026-10-27T00:00:00+01:00 "" 2026-10-24 2026-10-27
whole "the same, up to the last second" 2026-10-24T00:00:00+02:00 2026-10-26T23:59:59+01:00 "" 2026-10-24 2026-10-27
whole "less one second, written in UTC" 2026-12-20T17:45:00Z 2026-12-25T17:44:59Z "" 2026-12-21 2026-12-26
whole "less one second, in another zone near midnight" 2026-12-21T00:30:00+09:00 2026-12-26T00:29:59+09:00 "" 2026-12-21 2026-12-26
whole "a whole number of days less one minute" 2026-10-26T09:00:00 2026-10-29T08:59:00 "" 2026-10-26 2026-10-29
whole "all_day false" 2026-10-26T00:00:00 2026-10-31T00:00:00 ',"all_day":false' 2026-10-26 2026-10-31
whole "all_day null" 2026-10-26T00:00:00 2026-10-31T00:00:00 ',"all_day":null' 2026-10-26 2026-10-31
whole "across a month and a year" 2026-12-28T00:00:00 2027-01-03T23:59:59 "" 2026-12-28 2027-01-04
whole "an unknown timezone" 2026-10-26T00:00:00 2026-10-31T00:00:00 ',"timezone":"No/Such"' 2026-10-26 2026-10-31

# spectra-scenario: multi-day-period-guard / One row of a batch is a period / the second of three rows
HOUR=$(span 2026-10-26T10:00:00 2026-10-26T11:00:00)
PERIOD=$(span 2026-10-26T00:00:00 2026-10-31T00:00:00)
LONG=$(span 2026-10-26T09:00:00+08:00 2026-10-28T09:00:00+08:00)
call create_events_batch "{\"events\":[$HOUR,$PERIOD,$HOUR]}"
denied "a batch with one period is refused"
has "  the reason names the row" "$WHY" "events[1]"
hasnt "  the reason names no other row" "$WHY" "events[0]"
has "  the reason says that nothing of the batch was written" "$WHY" "Nothing of this batch was written"
call create_events_batch "{\"events\":[$LONG,$PERIOD]}"
denied "a batch with a period and a long event is refused"
hasnt "  no second try while a period is in it" "$WHY" "unchanged"
hasnt "  only the period is named" "$WHY" "events[0]"
call create_events_batch "{\"events\":[$LONG,$PERIOD]}"
denied "the same batch is refused again"
call create_events_batch "{\"events\":[$(span 0001-01-01T00:00:00+08:00 0001-01-09T00:00:00+08:00),3,$PERIOD]}"
denied "rows that cannot be judged do not hide a period in the same batch"
has "  the period is named" "$WHY" "events[2]"
call create_events_batch "{\"events\":[$HOUR,$HOUR]}"
passes "a batch of short events passes"

# spectra-scenario: multi-day-period-guard / Many rows of a batch are periods / eleven periods in one batch
TEN=$PERIOD; for _ in 1 2 3 4 5 6 7 8 9; do TEN="$TEN,$PERIOD"; done
call create_events_batch "{\"events\":[$TEN,$(span 2026-11-02 2026-11-07)]}"
denied "eleven periods in one batch are refused"
has "  the eleventh is named with its dates" "$WHY" 'events[10]: 2026-11-02 to 2026-11-07 -> all_day: true, start_time: "2026-11-02", end_time: "2026-11-07"'

# spectra-scenario: multi-day-period-guard / The two ends are midnights of far apart offsets / midnight at +14:00 to midnight at -12:00
whole "midnights of far apart offsets" 2026-10-26T00:00:00+14:00 2026-10-26T00:00:00-12:00 ',"timezone":"UTC"' 2026-10-25 2026-10-27

if random=$(python3 "$SCRIPT_DIR/multi-day-guard-random.py" 2>&1); then ok "random rows: $random"; else bad "random rows: $random"; fi

# spectra-scenario: multi-day-period-guard / The period is sent as an all-day event / five all-day days
call create_event "$(span 2026-10-26 2026-10-31 ',"all_day":true')"
passes "the all-day form passes"
call update_event '{"event_id":"x","start_time":"2026-10-26T00:00:00","end_time":"2026-10-31T00:00:00"}'
denied "update_event with a period is refused"
has "  the reason speaks of an event that is all-day already" "$WHY" "already all-day"
call update_event '{"event_id":"x","all_day":true,"start_time":"2026-10-26","end_time":"2026-10-31"}'
passes "update_event with all_day true passes"

# --- a long event with clock times ---------------------------------------------------------
# spectra-scenario: multi-day-period-guard / A continuous event is sent twice / a 48-hour event
call create_event "$LONG" long
denied "a 48-hour event is refused the first time"
has "  the reason offers the same call again" "$WHY" "unchanged"
has "  the reason says when" "$WHY" "without a break"
hasnt "  a single call has no row number" "$WHY" "events["
call update_event "$LONG" long
denied "update_event does not inherit the pass of create_event"
call create_event "$LONG" long
passes "the same call passes the second time"

# spectra-scenario: multi-day-period-guard / Another call or another session does not inherit the pass / a changed end time
call create_event "$(span 2026-10-26T09:00:00+08:00 2026-10-28T10:00:00+08:00)" long
denied "a call with another end is refused"
call create_event "$LONG" other
denied "the same call from another session is refused"
call create_event "$(span 2026-10-26T09:00:00+08:00 2026-10-27T09:00:00+08:00)" long
denied "exactly 24 hours are refused"
call create_event "$(span 2026-10-24T09:00:00+02:00 2026-10-25T08:30:00+01:00 ',"timezone":"Europe/Berlin"')" long
denied "24.5 hours across the end of summer time are refused, though the clock moved 23.5"
call create_events_batch "{\"events\":[$LONG]}" long
denied "a batch does not inherit the pass of create_event"
has "  the reason names the row" "$WHY" "events[0]"
call create_events_batch "{\"events\":[$LONG]}" long
passes "the same batch passes the second time"

# spectra-scenario: multi-day-period-guard / The other server name does not inherit the pass / the same input under the other server name
SERVER=mcp__che-ical-mcp__
call create_event "$LONG" long
denied "the same input under the other server name is refused"
SERVER=mcp__plugin_che-ical-mcp_ical__

# The record holds nothing of the call.
names=$(ls "$RECORDS" 2>/dev/null)
if [ -n "$names" ] && ! printf '%s\n' "$names" | grep -qvE '^[0-9a-f]{64}$'; then ok "records are named by a hash"; else bad "records are named by a hash ($names)"; fi
if [ -d "$RECORDS" ] && [ -z "$(find "$RECORDS" -type f -size +0)" ]; then ok "records are empty"; else bad "records are empty"; fi
# A record older than a day no longer counts.
for f in $names; do touch -t 202001010000 "$RECORDS/$f"; done
call create_event "$LONG" long
denied "a day later the same call is refused again"
if [ "$(ls "$RECORDS" 2>/dev/null | wc -l | tr -d ' ')" = 1 ]; then ok "old records are removed"; else bad "old records are removed"; fi

# spectra-scenario: multi-day-period-guard / Something else lies in the record folder / an old file and a folder
record=$(ls "$RECORDS")    # one record is left: the call just refused
foreign=$(printf 'a%.0s' $(seq 64))
mkdir -p "$TMP/taken/multi-day-guard/$record" "$TMP/filled/multi-day-guard"
echo keep >"$TMP/taken/multi-day-guard/$foreign"; touch -t 202001010000 "$TMP/taken/multi-day-guard/$foreign"
echo x >"$TMP/filled/multi-day-guard/$record"
pipe=$(printf 'b%.0s' $(seq 64)); mkfifo "$TMP/taken/multi-day-guard/$pipe"; touch -t 202001010000 "$TMP/taken/multi-day-guard/$pipe"
export CLAUDE_PLUGIN_DATA="$TMP/taken"
call create_event "$LONG" long
passes "a folder at the record's name: the event passes"
if [ -d "$TMP/taken/multi-day-guard/$record" ] && [ "$(cat "$TMP/taken/multi-day-guard/$foreign" 2>/dev/null)" = keep ] && [ -p "$TMP/taken/multi-day-guard/$pipe" ]
then ok "the folder and the old file with content are still there"
else bad "the folder and the old file with content are still there"; fi
call create_event "$(span 2026-10-26T09:00:00+08:00 2026-10-28T11:00:00+08:00)" long
denied "in the same folder another long event is refused"
export CLAUDE_PLUGIN_DATA="$TMP/filled"
call create_event "$LONG" long
passes "a file with content at the record's name: the event passes"
export CLAUDE_PLUGIN_DATA="$TMP/data"

# spectra-scenario: multi-day-period-guard / The record cannot be kept / no data directory
without() {  # without <name> <data directory, or nothing for unset>
  if [ -n "$2" ]; then export CLAUDE_PLUGIN_DATA="$2"; else unset CLAUDE_PLUGIN_DATA; fi
  call create_event "$LONG" none
  passes "$1: a long event passes"
  call create_event "$WEEK" none
  denied "$1: a period is still refused"
  export CLAUDE_PLUGIN_DATA="$TMP/data"
}
without "no data directory" ""
without "a relative data directory" "data"
mkdir "$TMP/ro"; chmod 500 "$TMP/ro"
without "a data directory that cannot be written" "$TMP/ro"
mkdir "$TMP/linked" "$TMP/target"; ln -s "$TMP/target" "$TMP/linked/multi-day-guard"
without "a linked record directory" "$TMP/linked"
if [ -z "$(ls "$TMP/target")" ]; then ok "nothing is written through the link"; else bad "nothing is written through the link"; fi

# --- everything else passes ----------------------------------------------------------------
# spectra-scenario: multi-day-period-guard / An event only crosses midnight / a night shift
call create_event "$(span 2026-10-26T22:00:00+08:00 2026-10-27T07:00:00+08:00)"
passes "a night shift passes"
call create_event "$(span 2026-10-26T00:00:00 2026-10-26T23:59:59)"
passes "a single day up to 23:59:59 passes (shorter than 24 hours)"
call create_event "$(span 2026-10-26T23:55:00+08:00 2026-10-26T18:30:00-07:00)"
passes "a red-eye flight with two offsets passes"
call create_event "$(span 2026-10-26T10:00:00-07:00 2026-10-27T20:00:00+08:00)"
passes "a 19-hour flight that lands a day later by the clock passes"

# spectra-scenario: multi-day-period-guard / Only one side is given / an update of the end alone
call update_event '{"event_id":"x","end_time":"2026-10-30T23:59:59+08:00"}'
passes "update_event with the end alone passes"
call update_event '{"event_id":"x","title":"new"}'
passes "update_event without times passes"
call create_event "$(span 14:00 15:00)"
passes "time-only values pass"
call create_event "$(span 2026-10-30T00:00:00 2026-10-26T00:00:00)"
passes "an end before the start passes (the server refuses it)"
call create_event "$(span 2026-02-30 2026-03-05)"
passes "a date that does not exist passes (the server refuses it)"

# spectra-scenario: multi-day-period-guard / A value names no instant / four values that cannot be read
call create_event "$(span 00:00 2099-10-31)"
passes "a time alone as the start passes"
call create_event "$(span 2026-10-26T00:00:00+08:60 2026-10-31T00:00:00+08:60)"
passes "an offset that does not exist passes"
call create_event "$(span 2026-03-29T02:30:00 2026-03-31T02:29:59 ',"timezone":"Europe/Berlin"')"
passes "a clock reading the zone skips passes"
for value in '"true"' 1 0 '[]' '{}'; do
  call create_event "$(span 2026-10-26 2026-10-31 ",\"all_day\":$value")"
  passes "all_day $value passes"
done
call create_event "$(span 2026-10-26 2026-10-31 ',"timezone":3')"
passes "a period with a number as timezone passes"
call create_event "$(span 2026-10-26 2026-10-31 ',"timezone":null')"
denied "a period with timezone null is refused"
export TZ=Europe/Berlin
call create_event "$(span 2026-03-29T02:30:00 2026-03-31T02:29:59)"
passes "a clock reading the Mac's zone skips passes"
export TZ=Asia/Taipei

# spectra-scenario: multi-day-period-guard / The hook cannot read its input / malformed input
for raw in 'not json' '' '[]' 'null' '{"tool_input": 3}' '{"tool_input": null}' \
  '{"tool_name":"mcp__che-ical-mcp__create_events_batch","tool_input":{"events":"x"}}' \
  '{"tool_name":"mcp__che-ical-mcp__create_events_batch","tool_input":{"events":[3,null,{"start_time":5,"end_time":{}}]}}' \
  '{"tool_name":7,"tool_input":{"start_time":"2026-10-26T00:00:00","end_time":[]}}'; do
  printf '%s' "$raw" >"$TMP/in"; run
  passes "malformed input passes: $raw"
done
for zone in 3 '""' '"../../etc/passwd"' '"/etc/passwd"' '[]'; do
  call create_event "$(span 2026-10-26T10:00:00 2026-10-26T11:00:00 ",\"timezone\":$zone")"
  passes "a timezone of $zone does not break the hook"
done

# --- hooks.json ----------------------------------------------------------------------------
if python3 - "$HOOKS_JSON" 2>/dev/null <<'PY'
import json, sys
groups = json.load(open(sys.argv[1]))["hooks"]["PreToolUse"]
mine = [g for g in groups if any("multi-day-guard.sh" in h["command"] for h in g["hooks"])]
assert len(mine) == 1
want = {s + t for s in ("mcp__che-ical-mcp__", "mcp__plugin_che-ical-mcp_ical__")
        for t in ("create_event", "create_events_batch", "update_event")}
assert set(mine[0]["matcher"].split("|")) == want
(hook,) = mine[0]["hooks"]
assert hook["command"] == '"${CLAUDE_PLUGIN_ROOT}"/hooks/multi-day-guard.sh' and hook["timeout"] <= 10
PY
then ok "hooks.json runs the hook for the three tools under both server names"
else bad "hooks.json runs the hook for the three tools under both server names"; fi
if [ -x "$HOOK" ]; then ok "the hook is executable"; else bad "the hook is executable"; fi

# --- the skill and /quick-event ------------------------------------------------------------
# spectra-scenario: multi-day-period-guard / Claude reads the skill before it creates a period / the rule in both documents
part() { awk -v h="$2" '$0 == h {on=1; next} on && /^##/ {exit} on' "$1"; }   # the text under one heading
rule=$(part "$SKILL" "### Days or Clock Times")
has "the skill has the all-day rule" "$rule" "A period of days without clock times is an all-day event"
has "  its example is an all-day call" "$rule" 'all_day: true, start_time: "2026-10-26", end_time: "2026-10-31"'
has "  dates only, no timezone" "$rule" "Dates only, no time and no \`timezone\`"
has "  the exclusive end" "$rule" "\`end_time\` is the day after the last day"
has "  an event over midnight stays timed" "$rule" "crosses midnight"
has "  several sessions are several events" "$rule" "one for each session"
has "  a refused call: send the all-day form" "$rule" "Send the all-day form it gives"
has "  a refused call: when to send it again" "$rule" "only when the user gave those times and the event runs without a break"
steps=$(part "$SKILL" "### Turn Multi-Day Timed Events into All-Day Events")
has "the skill has the steps for existing events: find" "$steps" "1. list_events("
has "  show, and ask first" "$steps" "change nothing until the user agrees"
has "  change" "$steps" "3. update_event(event_id, all_day: true, start_time: first day, end_time: day after the last day)"
has "  read back" "$steps" "4. list_events(...) again"
has "  repeating events are left to the user" "$steps" "repeating events"
quick=$(grep -F "A period of days without clock times is an all-day event" "$QUICK")
has "/quick-event has the all-day rule" "$quick" "\`all_day: true\`, date-only values, \`end_time\` the day after the last day"
has "  its example" "$(cat "$QUICK")" 'all_day=true, start_time="2026-10-26", end_time="2026-10-31"'
has "  a single day keeps the default" "$(cat "$QUICK")" "- Default event duration: 1 hour if not specified"

echo
echo "$PASS passed, $FAIL failed"
[ "$FAIL" = 0 ]
