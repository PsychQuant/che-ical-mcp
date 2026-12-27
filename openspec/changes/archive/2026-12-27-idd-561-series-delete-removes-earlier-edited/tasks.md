## 1. Removal

- [x] 1.1 Requirement "A whole-series delete removes the edited occurrences before its starting point": choose the edited occurrences by their start, remove them unsaved, then the rest saved, and reset after a failure, in Sources/CheICalMCP/EventKit/FirstRemainingOccurrence.swift, checked by Tests/CheICalMCPTests/WholeSeriesRemovalTests.swift (Examples "edited occurrences by their start", "the order of the removals", "which removal fails")
- [x] 1.2 Use it in `delete_event` and `delete_events_batch` with span `all` in Sources/CheICalMCP/EventKit/EventKitManager.swift, checked by the wiring test in Tests/CheICalMCPTests/WholeSeriesRemovalTests.swift and by the delete wiring tests that already exist

## 2. Records

- [x] 2.1 CHANGELOG entry in CHANGELOG.md
- [x] 2.2 Check on iCloud with disposable calendars that the measured shapes leave nothing behind
