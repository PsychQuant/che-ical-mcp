"""Refuses a period of days written as a timed event (#743). Called by multi-day-guard.sh with the
PreToolUse JSON on stdin; prints one deny object, or nothing.

A timed event over whole days covers the calendar's week view from morning to night; as an all-day event it
is one banner. What is refused, among rows that do not pass all_day: true and are 24 hours long or longer:

- a whole-day shape (see `whole_days`): always. The same days as an all-day event say the same thing.
- any other row: once. The same call from the same session passes the second time, for an event that really
  runs without a break. When the refusal cannot be recorded the call passes at once, because a refusal with no
  way through would block the event for good.

Rows the hook cannot read pass, and the server judges them. The record of a refusal is an empty file named by
a hash, so no title, date or other input of the call is kept. Contract:
openspec/specs/multi-day-period-guard/spec.md in the source repository.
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
APART = timedelta(hours=2)    # how far a clock change can put the days of a row from its length
RECORD_SECONDS = 86400
# The forms of the server's date parser (Sources/CheICalMCP/FlexibleDate.swift) that name a day.
VALUE = re.compile(r"(\d{4})-(\d\d)-(\d\d)(?:T(\d\d):(\d\d)(?::(\d\d))?(Z|[+-](?:[01]\d|2[0-3]):?[0-5]\d)?)?", re.ASCII)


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
    if not name:
        return None
    try:
        from zoneinfo import ZoneInfo
        return ZoneInfo(name)
    except Exception:
        return None


def skipped(value, zone):
    """Is the value a clock reading that the zone's clock jumps over? The server refuses those."""
    if value.tzinfo is not None:
        return False
    aware = value.replace(tzinfo=zone) if zone else value
    return aware.astimezone(timezone.utc).astimezone(zone).replace(tzinfo=None) != value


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
    if days and abs((days[1] - days[0]) - length) > APART:
        # Midnights of two far apart offsets: the days between them say nothing, so take the days the row covers.
        days = local[0].date(), (local[1] - timedelta(microseconds=1)).date() + timedelta(days=1)
    if not days and any((length + short) % DAY == timedelta(0) for short in SHORT_BY):
        # The day the writer meant: the clock as written, except that UTC is read in the row's zone.
        first = (local if start.tzinfo == timezone.utc else written)[0].date()
        days = first, first + timedelta(days=round(length / DAY))
    return True, days


def is_record(name, folder):
    """An empty regular file named by a hash. Anything else in the folder is not the hook's."""
    if not re.fullmatch(r"[0-9a-f]{64}", name):
        return False
    info = os.stat(name, dir_fd=folder, follow_symlinks=False)
    return stat.S_ISREG(info.st_mode) and info.st_size == 0


def first_refusal(call, session):
    """True when the refusal of this very call in this session is recorded now, so the call is refused. False when
    it was recorded within a day, or cannot be recorded: the call passes."""
    base = os.environ.get("CLAUDE_PLUGIN_DATA", "")
    if not os.path.isabs(base) or not isinstance(session, str) or not session:
        return False
    path = os.path.join(base, "multi-day-guard")
    name = hashlib.sha256(json.dumps([session, call], sort_keys=True).encode()).hexdigest()
    try:
        os.makedirs(path, mode=0o700, exist_ok=True)
        # Every step below goes through this one descriptor; a link in the folder's place is not opened.
        folder = os.open(path, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    except OSError:
        return False
    try:
        oldest = time.time() - RECORD_SECONDS
        for entry in os.listdir(folder):
            if is_record(entry, folder) and os.stat(entry, dir_fd=folder, follow_symlinks=False).st_mtime < oldest:
                os.unlink(entry, dir_fd=folder)
        # Fails when the name exists: the record of an earlier refusal, or something else that has its name.
        os.close(os.open(name, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600, dir_fd=folder))
        return True
    except OSError:
        return False
    finally:
        os.close(folder)


def reason(tool, periods, longs):
    batch = tool == "create_events_batch"
    rows = periods or longs
    if periods:
        out = ["Refused: a period of whole days in timed form. The calendar draws it as a block over every hour "
               "of those days. Send it as an all-day event: end_time is the day after the last day, and no "
               "timezone, which the server refuses with all_day:"]
    else:
        out = ["Refused: a timed event of 24 hours or longer. The calendar draws it as a block over every hour "
               "it covers:"]
    for index, row, days in rows:
        line = "- " + (f"events[{index}]: " if batch else "") + f"{row['start_time']} to {row['end_time']}"
        if days:
            line += f' -> all_day: true, start_time: "{days[0]}", end_time: "{days[1]}"'
        out.append(line)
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


def judge(row):
    """(is it a long timed row, its days when it has a whole-day shape); (False, None) for a row that passes."""
    if not isinstance(row, dict):
        return False, None
    all_day, zone_name = row.get("all_day"), row.get("timezone")
    if (all_day is not None and all_day is not False) or not isinstance(zone_name, (str, type(None))):
        return False, None    # an all-day event, or a value of another type, which the server refuses
    start, end = read_value(row.get("start_time")), read_value(row.get("end_time"))
    if start is None or end is None:
        return False, None
    zone = read_zone(zone_name)
    try:
        if skipped(start, zone) or skipped(end, zone):
            return False, None
        return whole_days(start, end, zone)
    except (ValueError, OverflowError):    # a date at the edge of what python can hold
        return False, None


def main():
    data = json.loads(sys.stdin.read())
    call, tool = data["tool_input"], data["tool_name"]
    kind = tool.rsplit("__", 1)[-1]
    rows = call["events"] if kind == "create_events_batch" else [call]
    periods, longs = [], []
    for index, row in enumerate(rows):
        is_long, days = judge(row)
        if days:
            periods.append((index, row, days))
        elif is_long:
            longs.append((index, row, None))
    if not periods and not (longs and first_refusal([tool, call], data.get("session_id"))):
        return
    print(json.dumps({"hookSpecificOutput": {
        "hookEventName": "PreToolUse",
        "permissionDecision": "deny",
        "permissionDecisionReason": reason(kind, periods, longs),
    }}))


if __name__ == "__main__":
    main()
