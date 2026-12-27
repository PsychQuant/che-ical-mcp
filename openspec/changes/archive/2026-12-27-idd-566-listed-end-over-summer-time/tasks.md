## 1. Listing

- [x] 1.1 Requirement "A listed event over a change to summer time has its stored end" in Sources/CheICalMCP/EventKit/ListedEventEnd.swift, used by Sources/CheICalMCP/EventKit/EventRangeQuery.swift Sources/CheICalMCP/EventKit/SeriesExceptionsStoreSource.swift and Sources/CheICalMCP/EventKit/UndoPostStateGuard.swift, checked by Tests/CheICalMCPTests/ListedEventEndTests.swift (Examples "which listed events are looked up", "which of the two is used", and a wiring test)

## 2. All-day to timed

- [x] 2.1 Requirement "An all-day event is read as the days it stands for": the days as a timed range in Sources/CheICalMCP/EventKit/AllDayRange.swift, written after the flag in Sources/CheICalMCP/EventKit/EventKitManager.swift, checked by Tests/CheICalMCPTests/AllDayRangeTests.swift (Example "the days as a timed range")

## 3. Records

- [x] 3.1 README.md, README_zh-TW.md and CHANGELOG.md
- [x] 3.2 Check on iCloud with disposable calendars, and observe the second row of the issue again on iCloud and Exchange
