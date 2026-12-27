## 1. The tools

- [x] 1.1 Requirement "calendar_id selects one calendar": the id arguments in Sources/CheICalMCP/Server.swift, through ReminderCleanup.swift, EventCopySource.swift, EventBatchDeletionSource.swift, ReminderReadSource.swift, ReminderWriteSource.swift to EventKitManager.swift, checked by Tests/CheICalMCPTests/CalendarIDEveryToolHandlerTests.swift
- [x] 1.2 Requirement "A name and source that match more than one calendar are refused": the refusals name the tool's arguments, Sources/CheICalMCP/EventKit/CalendarResolution.swift, checked by Tests/CheICalMCPTests/CalendarResolutionTests.swift

## 2. The routing rule

- [x] 2.1 Requirements "Routing rules are user-defined kinds with a required calendar and includes" and "A named calendar that does not exist is reported, never created": plugin/rules/calendar-routing.md, checked by Tests/CheICalMCPTests/CalendarRoutingIDDocsTests.swift

## 3. Records

- [x] 3.1 README.md, README_zh-TW.md, docs/DESIGN_PRINCIPLES.md, plugin/skills/calendar-management/SKILL.md, CHANGELOG.md and plugin/CHANGELOG.md
- [x] 3.2 Check on iCloud with two lists and two calendars of one name
