## Why

A user creates about fifteen all-day events a year that must not block the day (#657). `create_event` stored them with the calendar's default availability (busy), and each had to be switched to free in Calendar. The maintainer decided on 2026-12-12 to implement it.

## What Changes

- `create_event`, `create_events_batch` (each item) and `update_event` take `availability`: `busy`, `free`, `tentative` or `unavailable`.
- The value is written only when the event's calendar supports it, the rule copies (#272) and undo (#245) already follow; otherwise the default stays and the response says so.
- The response reports the value read off the event after the save; event reads return it.

Measured on iCloud on 2026-12-12 with a locally signed build through `--cli`: `free` and `busy` were kept and read back the same in a new process, also about two minutes later; `tentative` and `unavailable` are not supported there, so the event stayed `busy` and the note said so; a whole-series update to `free` and one occurrence's `busy` afterwards both read back. Google and Exchange were not measured, nor undo after such a write (a release-gate step).

## Non-Goals

- Undo changes: the snapshot undo restores already records availability (#245), and the post-state guard compares it.
- Through an occurrence edited on its own with span `all` or `future`: refused as an unlisted field (#416).

## Capabilities

### New Capabilities

- `event-availability`: the `availability` argument of the event write tools and the value event reads return.

### Modified Capabilities

(none)

## Impact

- `Sources/CheICalMCP/EventAvailabilityInput.swift`, `Server.swift`, `EventWriteSource.swift`, `EventKit/EventKitManager.swift`, `EventFormattingSource.swift`, `EventReadValue.swift`, `Validation.swift`
- Tests: `EventAvailabilityInputTests`, `EventAvailabilityHandlerTests`, `EventAvailabilityWiringTests`; fakes that conform to `EventFormattingSource`
- `README.md`, `plugin/skills/calendar-management/SKILL.md`, `CHANGELOG.md`, `plugin/CHANGELOG.md`, `.claude/rules/mcp-binary-version-testing.md`
