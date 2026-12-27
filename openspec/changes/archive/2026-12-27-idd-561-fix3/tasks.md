## 1. Removal

- [x] 1.1 Requirement "A whole-series delete removes the occurrences its first removal leaves": look at every listed occurrence, fail without a removal when nothing is listed, and leave out of the undo record what could not be removed, in Sources/CheICalMCP/EventKit/FirstRemainingOccurrence.swift and Sources/CheICalMCP/EventKit/EventKitManager.swift, checked by Tests/CheICalMCPTests/WholeSeriesRemovalTests.swift
- [x] 1.2 Check the shapes again on iCloud, with a build whose later removals fail as well, and update CHANGELOG.md
