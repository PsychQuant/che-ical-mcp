"""Random rows through the real entry of the multi-day guard (#743): plugin/hooks/multi-day-guard.sh.

One batch of 2,000 rows from a fixed seed. What is checked is a property of the output, not a stored answer:
- a row whose ends are midnights of its zone and that is 24 hours long or longer is named;
- a row shorter than 24 hours is not named;
- in every named row the first day is before the day after the last, and the days are at least as long as the
  row less two hours.
A failure prints the seed and the row. Run by multi-day-guard-test.sh, or: python3 <this file>
"""
# spectra-scenario: multi-day-period-guard / Rows of any offsets and zones / two thousand random rows

import json
import os
import random
import re
import subprocess
import sys
from datetime import date, datetime, timedelta, timezone
from zoneinfo import ZoneInfo

SEED = 743
ROWS = 2000
MAC = "Asia/Taipei"
ZONES = [None, "UTC", "Asia/Tokyo", "Europe/Berlin", "America/New_York", "America/Los_Angeles", "Pacific/Kiritimati"]
HOOK = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "plugin", "hooks", "multi-day-guard.sh")
DAY = timedelta(hours=24)


def written(moment, zone, how):
    """A moment as the row writes it: a clock reading, or with the zone's offset, in UTC, or with any offset."""
    if how == "clock":
        return moment.astimezone(zone).strftime("%Y-%m-%dT%H:%M:%S")
    if how == "utc":
        return moment.astimezone(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    if how == "any":
        zone = timezone(timedelta(minutes=30 * random.randint(-24, 28)))
    return moment.astimezone(zone).isoformat()


def make_row():
    """(the row, its length, are both ends midnights of its zone)."""
    name = random.choice(ZONES)
    zone = ZoneInfo(name or MAC)
    first = datetime(2026, random.randint(1, 12), random.randint(1, 28))
    kind = random.choice(["days", "days", "edges", "clock"])
    if kind == "days":        # whole days of the row's zone
        last = first + timedelta(days=random.randint(1, 9))
        if random.random() < 0.5:
            last -= timedelta(seconds=random.choice([1, 60]))
        start, end = first.replace(tzinfo=zone), last.replace(tzinfo=zone)
    elif kind == "edges":     # midnights as written, each with an offset of its own
        offsets = [timezone(timedelta(hours=random.randint(-12, 14))) for _ in range(2)]
        start = first.replace(tzinfo=offsets[0])
        end = (first + timedelta(days=random.randint(0, 5))).replace(tzinfo=offsets[1])
    else:                     # any clock times
        start = (first + timedelta(minutes=random.randint(0, 1439))).replace(tzinfo=zone)
        end = start + timedelta(minutes=random.randint(1, 9 * 1440))
    how = "own" if kind == "edges" else random.choice(["clock", "offset", "utc", "any"])
    if how == "own":
        row = {"start_time": start.isoformat(), "end_time": end.isoformat()}
    else:
        row = {"start_time": written(start, zone, how), "end_time": written(end, zone, how)}
    if name:
        row["timezone"] = name
    if how == "clock":        # the length of two clock readings is their difference
        length = datetime.fromisoformat(row["end_time"]) - datetime.fromisoformat(row["start_time"])
    else:
        length = end.astimezone(timezone.utc) - start.astimezone(timezone.utc)
    return row, length, kind == "days"


def main():
    random.seed(SEED)
    made = [make_row() for _ in range(ROWS)]
    call = {"session_id": "random", "hook_event_name": "PreToolUse",
            "tool_name": "mcp__plugin_che-ical-mcp_ical__create_events_batch",
            "tool_input": {"events": [row for row, _, _ in made]}}
    run = subprocess.run(["bash", HOOK], input=json.dumps(call), capture_output=True, text=True,
                         env={**os.environ, "TZ": MAC})
    why = json.loads(run.stdout)["hookSpecificOutput"]["permissionDecisionReason"]
    line = re.compile(r'^- events\[(\d+)\]: .* -> all_day: true, start_time: "(\S+)", end_time: "(\S+)"$', re.M)
    named = {int(i): (date.fromisoformat(a), date.fromisoformat(b)) for i, a, b in line.findall(why)}
    wrong = []
    for index, (row, length, midnights) in enumerate(made):
        if midnights and length >= DAY and index not in named:
            wrong.append((index, row, "a period that is not named"))
        if index in named:
            first, after = named[index]
            if length < DAY:
                wrong.append((index, row, "shorter than 24 hours, and named"))
            if first >= after or (after - first) < length - timedelta(hours=2):
                wrong.append((index, row, f"days {first} to {after} for a length of {length}"))
    for index, row, what in wrong[:5]:
        print(f"seed {SEED}, events[{index}] {json.dumps(row)}: {what}")
    print(f"{ROWS} rows, {len(named)} named, {len(wrong)} wrong")
    return 1 if wrong or len(named) < ROWS // 4 else 0


if __name__ == "__main__":
    sys.exit(main())
