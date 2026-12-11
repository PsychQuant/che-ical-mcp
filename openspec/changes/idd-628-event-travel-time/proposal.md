## Why

Apple Calendar events have a Travel Time field, and an agent planning a trip could not set or read it without UI automation (#628). EventKit has no public API for it; the requester showed that `EKEvent` keeps it under the undocumented `travelTime` key. The maintainer decided on 2026-12-12 to implement it.

## What Changes

- `create_event`, `create_events_batch` (each item) and `update_event` take `travel_time_minutes`, an integer from 0 to 1440; 0 clears it.
- Reads and writes go through two Objective-C functions that check the key exists and catch an exception in their own frame (as #288); where the key is missing the call is refused with `TRAVEL_TIME_UNSUPPORTED` and nothing is written.
- The response gives the value read back after the save; event reads return it when it is above 0.
- The event snapshot records it, so delete-undo and update-undo on one-off events write it back and the post-state guard compares it (to the whole second, unknown counting as unchanged); copies carry it.

Measured on iCloud on 2026-12-12 with a locally signed build through `--cli`: 30, 45, 20 and 10 minutes were kept and read back the same in a new process, also about 100 seconds later; 0 cleared it; every occurrence of a weekly series created with 20 read 20; `copy_event` carried 45 minutes to another calendar. Not measured: Google and Exchange, a macOS whose EventKit lacks the key, and undo after such a write (a release-gate step); whether Calendar shows it was not looked at.

## Non-Goals

- Alarms relative to the start of travel.
- An opt-in flag: the call is refused where the key is missing, which the requester's notes asked for.

## Capabilities

### New Capabilities

- `event-travel-time`: the `travel_time_minutes` argument and read field.

### Modified Capabilities

(none)

## Impact

- `Sources/CheICalMCPObjC`, `Sources/CheICalMCP/EventKit/EventTravelTime.swift`, `Server.swift`, `EventWriteSource.swift`, `EventKitManager.swift`, `UndoManager.swift`, `UndoPostStateFields.swift`, `UndoKeepLaterEdits.swift`, `EventFormattingSource.swift`, `EventReadValue.swift`, `Validation.swift`
- Tests: `EventTravelTimeTests`, `EventTravelTimeHandlerTests`; fakes and pins of the changed signatures
- `README.md`, the skill, the changelogs, `.claude/rules/mcp-binary-version-testing.md`
