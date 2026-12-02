## Problem

Two choices left open by the #591 Diagnosis were decided by the maintainer (#591, decision of 2026-12-02):

- #588: a recurring all-day retry at the start of a timed series whose 00:00 first occurrence was made all-day on its own answers `skipped` with that series and writes nothing. It stays that way, pinned as chosen.
- #592: `similar_events_errors` of `create_events_batch` is an object keyed by title, while a title is searched once per calendar, so a title that fails in two calendars keeps one error.

## Proposed Solution

- `create-retry-edited-first-occurrence` says the answer is the chosen behaviour; `CreateRetryIdentityTests` and `ExclusionRetryTargetTests` pin it.
- `similar_events_errors` becomes a list of `{title, calendar, error}`, one per failed search (`calendar` is the identifier searched). BREAKING for a client that read it as an object; the CHANGELOG says so, and the `create_events_batch` description names the field.

## Non-Goals

- Any change to what a retry writes or answers, or to which calendars are searched.

## Success Criteria

- A handler test of the same title failing in two calendars sees two entries, and goes red when the list is keyed by title again.
