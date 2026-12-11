## Why

The cross-model review of the #695 branch (2026-12-11) found that the narrow fix of row 3 (leave an occurrence kept apart to the rule when the record's windows leave a gap) loses the common case: an occurrence that was only retitled is then removed and not written. The shape it guarded against is rarer and loses nothing (one event too many).

## What Changes

- The narrowing is taken out. Row 3 is stated as a known limit, with rows 1 and 2.
- Three texts are made exact: which records take a slot first; the count's second "one too high" case in the manifest; the recorded slot being earlier than the first slot by a second or more.

## Non-Goals

- Telling a retitled occurrence from one moved out of the gap: the record holds each edited occurrence's start, not the slot it left (#673).

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `undo-history-discard`: the condition for writing an occurrence kept apart, and its known limits.

## Impact

- `Sources/CheICalMCP/EventKit/SeriesExceptions.swift` is as on `main` except for a comment. `mcpb/manifest.json`, `CHANGELOG.md`.
- Tests: the gap test records the known limit.
