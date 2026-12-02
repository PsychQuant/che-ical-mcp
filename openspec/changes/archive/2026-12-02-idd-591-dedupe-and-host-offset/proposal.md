## Problem

Round 2 of the PR #614 verify (#591):

- The search list compared the calendar's name as well as the title and calendar identifier, so one calendar whose name read differently between two rows (renamed between them, or read without a name) was searched twice, against #590's one search per title and calendar.
- The #588 sentence of `create-retry-edited-first-occurrence` said the all-day reading keeps the matched occurrence's identifier. That holds only on a Mac east of UTC: at or west of UTC the floating date of the `/RID=` falls on the request's day, and the answer is the series there too.

## Proposed Solution

- A search is told apart by title and calendar identifier only; the entry of a failed search carries the name read for the first row.
- The retry requirement states the all-day reading by the Mac's offset from UTC.

## Non-Goals

- Any change to what a retry answers or writes, or to which calendars are read.

## Success Criteria

- A handler test of two rows in one calendar whose name differs between them sees one search and one entry with the first row's name.
- The two #588 tests assert the all-day reading on Taipei, UTC and Los Angeles hosts.
