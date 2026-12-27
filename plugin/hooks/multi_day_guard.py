"""Refuses a period of days written as a timed event (#743). Called by multi-day-guard.sh with the
PreToolUse JSON on stdin; prints one deny object, or nothing.

A timed event over whole days covers the calendar's week view from morning to night; as an all-day event it
is one banner. What is refused, among rows that do not pass all_day: true and are 24 hours long or longer:

- a whole-day shape (see `whole_days`): always. The same days as an all-day event say the same thing.
- any other row: once. The same call from the same session passes the second time, for an event that really
  runs without a break. When the refusal cannot be recorded the call passes at once, because a refusal with no
  way through would block the event for good.

Rows the hook cannot read pass, and the server judges them. The record of a refusal is an empty file named by
a hash, so no title, date or other input of the call is kept.
"""

import hashlib
import json
import os
import re
import stat
import sys
import time
from datetime import datetime, timedelta, timezone

DAY = timedelta(hours=24)
SHORT_BY = (timedelta(seconds=1), timedelta(minutes=1))   # "one second to midnight", or one minute
RECORD_SECONDS = 86400
LISTED = 10    # rows named in a reason; the rest are counted
# The forms of the server's date parser (Sources/CheICalMCP/FlexibleDate.swift) that name a day.
VALUE = re.compile(r"(\d{4})-(\d\d)-(\d\d)(?:T(\d\d):(\d\d)(?::(\d\d))?(Z|[+-]\d\d:?\d\d)?)?", re.ASCII)


def read_value(text):
    """The datetime a value names, aware when it carries an offset, or None."""
    match = VALUE.fullmatch(text) if isinstance(text, str) else None
    if not match:
        return None
    parts = [int(p or 0) for p in match.groups()[:6]]
    offset = match.group(7)
    try:
        zone = None
        if offset == "Z":
            zone = timezone.utc
        elif offset:
            digits = offset[1:].replace(":", "")
            span = timedelta(hours=int(digits[:2]), minutes=int(digits[2:]))
            zone = timezone(-span if offset[0] == "-" else span)
        return datetime(*parts, tzinfo=zone)
    except ValueError:
        return None


def read_zone(name):
    """The zone a row names, or None for the zone of this Mac."""
    if not isinstance(name, str) or not name:
        return None
    try:
        from zoneinfo import ZoneInfo
        return ZoneInfo(name)
    except Exception:
        return None


def midnights(start, end):
    """The first day and the day after the last, when both clock readings are at a day's edge."""
    if (start.hour, start.minute, start.second) != (0, 0, 0):
        return None
    if (end.hour, end.minute, end.second) == (0, 0, 0):
        return start.date(), end.date()
    if (end.hour, end.minute) == (23, 59):
        return start.date(), end.date() + timedelta(days=1)
    return None


def whole_days(start, end, zone):
    """(is it 24 hours or longer, its first day and the day after its last when it has a whole-day shape).

    A whole-day shape: both ends at a day's edge, in the row's zone or as written; or a length one second or
    one minute short of a whole number of days, wherever the clock starts."""
    def clock(value):
        return value if value.tzinfo is None else value.astimezone(zone).replace(tzinfo=None)

    written = start.replace(tzinfo=None), end.replace(tzinfo=None)
    local = clock(start), clock(end)
    both_offsets = start.tzinfo is not None and end.tzinfo is not None
    length = end - start if both_offsets else local[1] - local[0]
    if length < DAY:
        return False, None
    days = midnights(*local) or midnights(*written)
    if not days and any((length + short) % DAY == timedelta(0) for short in SHORT_BY):
        # The day the writer meant: the clock as written, except that UTC is read in the row's zone.
        first = (local if start.tzinfo == timezone.utc else written)[0].date()
        days = first, first + timedelta(days=round(length / DAY))
    return True, days


def refused_before(call, session):
    """True when this session was refused this very call within a day. False when it was not, and the refusal
    is recorded now. None when it cannot be recorded."""
    base = os.environ.get("CLAUDE_PLUGIN_DATA", "")
    if not os.path.isabs(base) or not isinstance(session, str) or not session:
        return None
    folder = os.path.join(base, "multi-day-guard")
    name = hashlib.sha256(json.dumps([session, call], sort_keys=True).encode()).hexdigest()
    try:
        os.makedirs(folder, mode=0o700, exist_ok=True)
        if not stat.S_ISDIR(os.lstat(folder).st_mode):
            return None    # a link: nothing is written through it
        oldest = time.time() - RECORD_SECONDS
        for entry in os.listdir(folder):
            path = os.path.join(folder, entry)
            if re.fullmatch(r"[0-9a-f]{64}", entry) and os.lstat(path).st_mtime < oldest:
                os.unlink(path)
        try:
            os.close(os.open(os.path.join(folder, name), os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600))
        except FileExistsError:
            return True
        return False
    except OSError:
        return None


def reason(tool, periods, longs):
    batch = tool == "create_events_batch"
    rows = periods or longs
    if periods:
        out = ["Refused: a period of whole days in timed form. The calendar draws it as a block over every hour "
               "of those days. Send it as an all-day event (end_time is the day after the last day), without a "
               "timezone:"]
    else:
        out = ["Refused: a timed event of 24 hours or longer. The calendar draws it as a block over every hour "
               "it covers:"]
    for index, row, days in rows[:LISTED]:
        line = "- " + (f"events[{index}]: " if batch else "") + f"{row['start_time']} to {row['end_time']}"
        if days:
            line += f' -> all_day: true, start_time: "{days[0]}", end_time: "{days[1]}"'
        out.append(line)
    if len(rows) > LISTED:
        out.append(f"- and {len(rows) - LISTED} more")
    if not periods:
        out.append("If this is a period of days, send it with all_day: true, date-only values and end_time the "
                   "day after the last day. If it is several sessions, send one event for each. Only if the user "
                   "gave these clock times and the event runs without a break, send the same call again "
                   "unchanged: it then passes.")
    if batch:
        out.append("Nothing of this batch was written: correct these rows and send the whole batch again.")
    elif tool == "update_event":
        out.append("Nothing was written. If the event is already all-day, pass all_day: true in this call too.")
    else:
        out.append("Nothing was written.")
    return "\n".join(out)


def main():
    data = json.loads(sys.stdin.read())
    call = data["tool_input"]
    tool = data["tool_name"].rsplit("__", 1)[-1]
    rows = call["events"] if tool == "create_events_batch" else [call]
    periods, longs = [], []
    for index, row in enumerate(rows):
        if not isinstance(row, dict) or row.get("all_day") is True:
            continue
        start, end = read_value(row.get("start_time")), read_value(row.get("end_time"))
        if start is None or end is None:
            continue
        is_long, days = whole_days(start, end, read_zone(row.get("timezone")))
        if days:
            periods.append((index, row, days))
        elif is_long:
            longs.append((index, row, None))
    if not periods and (not longs or refused_before([tool, call], data.get("session_id")) is not False):
        return
    print(json.dumps({"hookSpecificOutput": {
        "hookEventName": "PreToolUse",
        "permissionDecision": "deny",
        "permissionDecisionReason": reason(tool, periods, longs),
    }}))


if __name__ == "__main__":
    main()
