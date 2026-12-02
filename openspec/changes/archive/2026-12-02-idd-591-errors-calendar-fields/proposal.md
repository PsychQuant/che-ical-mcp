## Problem

Round 1 of the PR #614 verify (#591) and a further maintainer decision (2026-12-02):

- `similar_events_errors` entries carried the calendar identifier as `calendar`, while every other `calendar` key of the responses is a name. The maintainer chose `{title, calendar, calendar_id, error}`: the name as `calendar`, the identifier as `calendar_id`.
- The #588 sentence of `create-retry-edited-first-occurrence` stated one answer, while the answer depends on whether the series object reads as a timed event or as the all-day first occurrence (not measured on a device).
- `recurrence-excluded-dates` did not say that its target rule compares no kind.

## Proposed Solution

- Each entry gets `calendar` (the name, read off the saved event's calendar object, the one the search reads) and `calendar_id` (the identifier). Still one breaking change with #614's list shape.
- The retry requirement states both readings and that neither was measured; the exclusion requirement says no kind is compared.

## Non-Goals

- Any change to what a retry answers or writes, or to which calendars are read.

## Success Criteria

- A handler test of the same title failing in two same-named calendars of two accounts sees two entries told apart by `calendar_id`.
