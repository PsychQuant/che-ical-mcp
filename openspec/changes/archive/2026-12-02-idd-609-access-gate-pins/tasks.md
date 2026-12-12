## 1. Test

- [x] 1.1 Pin the store's `restoreCalendar` body, the getter's `restoreCalendar` closure and `init`'s `self.readRestoreCalendar = restoreCalendar`. Verify: a refresh added to the method or the closure goes red.
- [x] 1.2 Same-name pin on the test's mirror switches (`recordKind`, `recurringKind`, `calendarKind`) and a `Mirror` check of each fixture's case name. Verify: swapping two same-entity arms goes red while `testEveryRecordKindHasAFixture` stays green.
- [x] 1.3 Reword the records comment (tool-recorded delete batches vs synthetic batches) and the Not-covered text in the file header.
- [x] 1.4 Fixtures for every `RecurringUpdateKind` and `CalendarOperationKind`, `completeReminder` with `wasRecurring` true, and a batch of every other member kind; checks that each kind has a fixture and each `RecordKind` is a batch member. Verify: a pre-gate store use on one of these values stops the process; removing a fixture goes red.
- [x] 1.5 Ban `EventKitManager` in the `delete_reminder` handler pin. Verify: `EventKitManager.shared` before the call goes red.

## 2. Texts and checks

- [x] 2.1 CHANGELOG `[Unreleased]` #602 entry and the spec requirement.
- [x] 2.2 Suite in three zones, removed-test check, CI.
