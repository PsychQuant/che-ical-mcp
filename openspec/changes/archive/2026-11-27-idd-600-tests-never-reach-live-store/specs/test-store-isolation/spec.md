## ADDED Requirements

### Requirement: No test reaches the live store or the shared undo history

Under XCTest, a DEBUG build SHALL stop the test process at each use of `EventKitManager.shared`, `CalendarUndoManager.shared`, `LiveAuthorizationStatusSource`, any manager's `eventStore` (`EventKitManager.forTesting` managers included), each use of the write stores, `NewObjectSave`'s fresh store, `SetupRunner.requestBoth`, and each member of the stores the tests build items and lookups on (`SharedTestStore.store`, `GuardedRaisingEventStore`) that reads, writes, commits or refreshes the store or asks for access. A binary a test launches SHALL get `CHE_ICAL_DENY_LIVE_STORE=1`; in a DEBUG build that child SHALL stop at the store and access-request checks and answer access denied before reading the authorization status. Release builds SHALL carry no check. Tests SHALL build the server with `TestServer.make`, which gives every source they leave out a double and an undo history of the server's own. No test SHALL opt out: `LiveStoreGuard.allowingLiveStore` is called only by its own scope test.

#### Scenario: A test builds the server with a source left at its default

- **WHEN** a test builds `CheICalMCPServer` with a source at `EventKitManager.shared`, or with the undo history at `CalendarUndoManager.shared`
- **THEN** the test process stops with the guard's message and the call stack, before any store is read

#### Scenario: A test launches the binary

- **WHEN** a test launches the binary and sends it a tool call
- **THEN** the child answers access denied without reading the status, and any store touch stops it
