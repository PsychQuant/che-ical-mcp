import XCTest
@testable import CheICalMCP

/// #600: no test reaches the live EventKit store or the process-wide undo history. `LiveStoreGuard`
/// enforces that at run time. Under XCTest, `EventKitManager.shared`, `CalendarUndoManager.shared` and
/// `LiveAuthorizationStatusSource` stop the process (`check`), and so does every touch of a store or
/// access request (`checkStore`): every manager's `eventStore` (`forTesting` ones too), each use of the
/// write stores, `NewObjectSave`'s fresh store, `SetupRunner.requestBoth`, and the members of the
/// stores the tests build items and lookups on. In a binary a test launched
/// (`CHE_ICAL_DENY_LIVE_STORE=1`), `checkStore` stops it and the access gate answers denied. A trap
/// cannot be shown from inside the process it stops, so these tests show the guard is on here and
/// lifts only inside `allowingLiveStore`, and pin where it is called. Every other test shows the
/// rest: a server built with any source or the undo history left at its default stops the suite.
final class LiveStoreGuardTests: XCTestCase {
    func testTheGuardIsOnUnderXCTest() {
        XCTAssertTrue(LiveStoreGuard.isUnderXCTest)
        XCTAssertFalse(LiveStoreGuard.liveStoreAllowed)
        let message = try? XCTUnwrap(LiveStoreGuard.violation("EventKitManager.shared"))
        XCTAssertEqual(message?.hasPrefix("#600 LiveStoreGuard: EventKitManager.shared was used under XCTest."), true)
        // A store check stops wherever an entry check does.
        XCTAssertEqual(LiveStoreGuard.storeViolation("EventKitManager.eventStore")?.hasPrefix("#600 LiveStoreGuard: EventKitManager.eventStore was used under XCTest."), true)
        XCTAssertFalse(LiveStoreGuard.isDeniedChild, "the test process is not a launched child")
    }

    func testAllowingLiveStoreLiftsItForItsScopeOnly() async {
        var inside: String? = "not run"
        await LiveStoreGuard.allowingLiveStore { inside = LiveStoreGuard.violation("CalendarUndoManager.shared") }
        XCTAssertNil(inside)
        XCTAssertNotNil(LiveStoreGuard.violation("CalendarUndoManager.shared"))
    }

    /// Each entry to the live store checks on each use: the two `shared` accessors and the live
    /// authorization source (`check`); every touch of a store and the setup request (`checkStore`).
    func testEveryLiveEntryIsChecked() throws {
        let manager = SourcePins.code(try SourcePins.source("EventKit/EventKitManager.swift"))
        XCTAssertEqual(SourcePins.ranges(of: "static var shared: EventKitManager {\n        LiveStoreGuard.check(", in: manager).count, 1)
        XCTAssertEqual(SourcePins.ranges(of: "private static let liveShared = EventKitManager()", in: manager).count, 1)
        XCTAssertEqual(SourcePins.ranges(ofPattern: #"static\s+let\s+shared\b"#, in: manager).count, 0)

        let undo = SourcePins.code(try SourcePins.source("EventKit/UndoManager.swift"))
        XCTAssertEqual(SourcePins.ranges(of: "static var shared: CalendarUndoManager {\n        LiveStoreGuard.check(", in: undo).count, 1)
        XCTAssertEqual(SourcePins.ranges(of: "private static let processWide = CalendarUndoManager()", in: undo).count, 1)
        XCTAssertEqual(SourcePins.ranges(ofPattern: #"static\s+let\s+shared\b"#, in: undo).count, 0)

        // PR #603 verify r1: every manager's store, `forTesting` ones too, is checked on each use, and
        // so is making a write store or the fresh store `NewObjectSave` reads after a save. A data
        // call through a `forTesting` manager whose probe grants access stops here before it touches
        // a store (seen on a run with such a test added locally; a trap cannot be shown in-process).
        XCTAssertEqual(SourcePins.ranges(of: "nonisolated var eventStore: CountingEventStore {\n        LiveStoreGuard.checkStore(", in: manager).count, 1)
        XCTAssertEqual(SourcePins.ranges(of: "private let liveEventStore: CountingEventStore", in: manager).count, 1)
        XCTAssertEqual(SourcePins.ranges(of: "self.liveEventStore = store", in: manager).count, 1, "the init's own store, set once")
        XCTAssertEqual(SourcePins.ranges(of: "liveEventStore", in: manager).count, 3, "declared, set, and returned by the checked accessor only")
        let managerFile = try SourcePins.source("EventKit/EventKitManager.swift")
        XCTAssertEqual(SourcePins.ranges(of: "liveEventStore", in: managerFile).count, 3, "PR #603 verify r3: in the whole file, comments included")
        XCTAssertEqual(SourcePins.ranges(of: "WriteStorePool<EKEventStore>(make: { LiveStoreGuard.checkStore(", in: manager).count, 1)
        // PR #603 Codex seat M3: each use of the write stores, a lease reused by a batch included.
        let save = SourcePins.code(try SourcePins.source("EventKit/ExistingReminderSave.swift"))
        let onWriteStore = try XCTUnwrap(SourcePins.body(of: "func onWriteStore<T>(_ body: (EKEventStore) throws -> T) throws -> T {", in: save))
        XCTAssertTrue(onWriteStore.drop { $0 != "{" }.dropFirst().drop { $0.isWhitespace }.hasPrefix("LiveStoreGuard.checkStore("), onWriteStore)
        let fresh = SourcePins.code(try SourcePins.source("EventKit/NewObjectSave.swift"))
        let finds = try XCTUnwrap(SourcePins.body(of: "static func freshStoreFinds(_ check: (EKEventStore) -> Found) -> Found? {", in: fresh))
        let freshCheck = try XCTUnwrap(finds.range(of: "LiveStoreGuard.checkStore("))
        let freshStore = try XCTUnwrap(finds.range(of: "let store = EKEventStore()"))
        XCTAssertLessThan(freshCheck.lowerBound, freshStore.lowerBound)

        let authorization = SourcePins.code(try SourcePins.source("EventKit/AuthorizationStatusSource.swift"))
        let liveInit = try XCTUnwrap(SourcePins.body(of: "init(store: EKEventStore = EKEventStore()) {", in: authorization))
        XCTAssertTrue(liveInit.contains("LiveStoreGuard.check("))
        let setup = SourcePins.code(try SourcePins.source("SetupRunner.swift"))
        let request = try XCTUnwrap(SourcePins.body(of: "static func requestBoth(nonInteractive: Bool) async -> Bool {", in: setup))
        let check = try XCTUnwrap(request.range(of: "LiveStoreGuard.checkStore("))
        let store = try XCTUnwrap(request.range(of: "let store = EKEventStore()"))
        XCTAssertLessThan(check.lowerBound, store.lowerBound, "checked before its EKEventStore is made")
    }

    /// PR #603 Codex seat M2: in a binary a test launched, both access checks answer denied before the
    /// gate reads the status, so a tool call there neither prompts nor reads.
    func testNoTestLaunchesAReleaseBinary() throws {
        // PR #603 verify r4: a release build compiles the deny variable out, so a launched release
        // child would reach the live gate and store; every launcher takes the debug binary only.
        let tests = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        let release = ".build/" + "release/CheICalMCP"
        // Only files that launch a program count: a release path elsewhere is test data (e.g. an
        // install path a sanitizer is given), not a launch.
        let found = try SourceScan.swiftFiles(under: tests).filter {
            let text = try String(contentsOf: $0, encoding: .utf8)
            let launches = SourcePins.ranges(ofPattern: #"\bProcess\(\)|\bposix_spawn\("#, in: SourcePins.code(text)).count
            return launches > 0 && text.contains(release)
        }.map(\.lastPathComponent)
        XCTAssertEqual(found, [])
    }

    func testALaunchedChildDeniesAccessBeforeTheGate() throws {
        let raw = try SourcePins.source("EventKit/EventKitManager.swift")
        let manager = SourcePins.code(raw)
        for (entry, type) in [("func ensureCalendarAccess() async throws {", "Calendar"), ("func ensureReminderAccess() async throws {", "Reminders")] {
            let body = try XCTUnwrap(SourcePins.body(of: entry, in: manager), entry)
            let deny = try XCTUnwrap(body.range(of: "if LiveStoreGuard.isDeniedChild { throw EventKitError.accessDenied(type:"), entry)
            let gate = try XCTUnwrap(body.range(of: "try await AuthorizationGate.ensureAccess("), entry)
            XCTAssertLessThan(deny.lowerBound, gate.lowerBound, entry)
            XCTAssertEqual(SourcePins.ranges(of: "#if DEBUG", in: body).count, 1, entry)
            // `SourcePins.code` blanks string literals, so the entity type is read from the raw source.
            XCTAssertEqual(raw.components(separatedBy: "if LiveStoreGuard.isDeniedChild { throw EventKitError.accessDenied(type: \"\(type)\"").count - 1, 1, entry)
        }
    }

    /// Only DEBUG builds carry the checks. The test process is detected by XCTest being loaded; a
    /// launched child, by the one variable the tests set on it.
    func testReleaseBuildsCarryNoCheckAndTheDetection() throws {
        let raw = try SourcePins.source("EventKit/LiveStoreGuard.swift")
        let code = SourcePins.code(raw)
        let debug = try XCTUnwrap(code.range(of: "#if DEBUG"))
        let release = try XCTUnwrap(code.range(of: "#else"))
        let end = try XCTUnwrap(code.range(of: "#endif"))
        XCTAssertLessThan(debug.lowerBound, release.lowerBound)
        XCTAssertEqual(code[release.upperBound..<end.lowerBound].split(whereSeparator: \.isNewline)
                        .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty },
                       ["@inline(__always) static func check(_ what: StaticString) {}",
                        "@inline(__always) static func checkStore(_ what: StaticString) {}"])
        XCTAssertTrue(raw.contains(#"static let isUnderXCTest: Bool = NSClassFromString("XCTestCase") != nil"#))
        XCTAssertTrue(raw.contains(#"static let childDenyVariable = "CHE_ICAL_DENY_LIVE_STORE""#))
        XCTAssertTrue(raw.contains("static let isDeniedChild: Bool = ProcessInfo.processInfo.environment[childDenyVariable] == \"1\""))
        XCTAssertEqual(SourcePins.ranges(of: "environment", in: code).count, 1, "the guard reads that one variable only")
        // A store check stops in a launched child as well; an entry check only under XCTest.
        let store = try XCTUnwrap(SourcePins.body(of: "static func storeViolation(_ what: StaticString) -> String? {", in: code))
        XCTAssertTrue(store.contains("if let message = violation(what) { return message }"), store)
        XCTAssertTrue(store.contains("guard isDeniedChild, !liveStoreAllowed else { return nil }"), store)
        let entry = try XCTUnwrap(SourcePins.body(of: "static func violation(_ what: StaticString) -> String? {", in: code))
        XCTAssertTrue(entry.contains("guard isUnderXCTest, !liveStoreAllowed else { return nil }"), entry)
        XCTAssertFalse(entry.contains("isDeniedChild"), entry)
    }

    /// PR #603 Codex seat M2: every launch of the binary in the tests sets `CHE_ICAL_DENY_LIVE_STORE=1`
    /// through `LaunchedBinary.environment`: each `Process` or `posix_spawn` environment in a file that
    /// launches the binary is built there. Two files launch other programs only and are left:
    /// `LiveTCCDatabaseSourceTests` (`/usr/bin/sqlite3`) and `Helpers/ChildAttribution` (`/bin/sleep`).
    func testEveryLaunchOfTheBinarySetsTheDenyVariable() throws {
        let tests = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        var launchers: [String: Int] = [:]
        var others: [String] = []
        for file in try SourceScan.swiftFiles(under: tests) where !["LaunchedBinary.swift", "LiveStoreGuardTests.swift"].contains(file.lastPathComponent) {
            let code = SourcePins.code(try String(contentsOf: file, encoding: .utf8))
            let launches = SourcePins.ranges(ofPattern: #"\bProcess\(\)|\bposix_spawn\("#, in: code).count
            guard launches > 0 else { continue }
            let environments = SourcePins.ranges(ofPattern: #"\.environment\s*=|posix_spawn\([^)]*envp"#, in: code).count
            let throughHelper = SourcePins.ranges(ofPattern: #"\.environment\s*=\s*LaunchedBinary\.environment\(|=\s*LaunchedBinary\.environment\("#, in: code).count
            if throughHelper == 0 { others.append(file.lastPathComponent); continue }
            // PR #603 verify r4: every launch in a launcher file sets an environment (a second
            // `Process()` that inherits the test runner's would carry no deny variable).
            XCTAssertEqual(launches, environments, file.lastPathComponent)
            XCTAssertEqual(SourcePins.ranges(ofPattern: #"\.environment\s*="#, in: code).count,
                           SourcePins.ranges(ofPattern: #"\.environment\s*=\s*LaunchedBinary\.environment\("#, in: code).count,
                           "\(file.lastPathComponent): every Process environment through LaunchedBinary")
            launchers[file.lastPathComponent] = environments
        }
        XCTAssertEqual(Set(launchers.keys), ["StdioEOFDrainTests.swift", "TCCDriftDetectorBannerTests.swift",
                                             "PrintTCCPathBinaryTests.swift", "SelfDisclaimBinaryTests.swift"])
        XCTAssertEqual(others.sorted(), ["ChildAttribution.swift", "LiveTCCDatabaseSourceTests.swift"])
        let selfDisclaim = SourcePins.code(try String(contentsOf: tests.appendingPathComponent("SelfDisclaimBinaryTests.swift"), encoding: .utf8))
        XCTAssertEqual(SourcePins.ranges(of: "let entries = LaunchedBinary.environment(", in: selfDisclaim).count, 1, "the posix_spawn environment too")
        XCTAssertEqual(SourcePins.ranges(of: "posix_spawn(&pid", in: selfDisclaim).count, 1)
        let helper = SourcePins.code(try String(contentsOf: tests.appendingPathComponent("Helpers/LaunchedBinary.swift"), encoding: .utf8))
        XCTAssertTrue(helper.contains("environment[LiveStoreGuard.childDenyVariable] ="))
    }

    /// PR #603 verify r2 and r3, Codex seat M1: the stores tests build on are guarded. `SharedTestStore.store`
    /// (`GuardedTestStore`, for in-memory items) checks every member below before calling EventKit;
    /// `GuardedRaisingEventStore` (the #288 lookup fixture) checks the same members except the two
    /// lookups its Objective-C parent answers itself, so neither can read the live store, whatever a
    /// test or the code under test asks it.
    func testTheTestStoresCheckEveryStoreMember() throws {
        let helper = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Helpers/SharedTestStore.swift")
        let code = SourcePins.code(try String(contentsOf: helper, encoding: .utf8))
        XCTAssertEqual(SourcePins.ranges(ofPattern: #"static\s+let\s+store\s*=\s*GuardedTestStore\(\)"#, in: code).count, 1)
        // The EKEventStore members (macOS 14 SDK) treated as data or permission: each one reads,
        // writes, commits or refreshes the store, or asks for access. Overridden, each checks first.
        let members = ["override var sources:", "override var delegateSources:", "override func source(withIdentifier",
                       "override func calendars(for", "override func calendar(withIdentifier",
                       "override var defaultCalendarForNewEvents:", "override func defaultCalendarForNewReminders(",
                       "override func saveCalendar(", "override func removeCalendar(",
                       "override func calendarItem(withIdentifier", "override func calendarItems(withExternalIdentifier",
                       "override func save(_ event: EKEvent, span: EKSpan)", "override func save(_ event: EKEvent, span: EKSpan, commit: Bool)",
                       "override func remove(_ event: EKEvent, span: EKSpan)", "override func remove(_ event: EKEvent, span: EKSpan, commit: Bool)",
                       "override func event(withIdentifier", "override func events(matching", "override func enumerateEvents(matching",
                       "override func save(_ reminder: EKReminder", "override func remove(_ reminder: EKReminder",
                       "override func fetchReminders(matching", "override func commit()", "override func reset()",
                       "override func refreshSourcesIfNecessary()",
                       "override func requestFullAccessToEvents(", "override func requestWriteOnlyAccessToEvents(",
                       "override func requestFullAccessToReminders(", "override func requestAccess(to"]
        // The two lookups `CheICalRaisingEventStore` implements in Objective-C without EventKit.
        let raisingOwn = ["override func calendarItem(withIdentifier", "override func event(withIdentifier"]
        // Left deliberately, as they touch no data and ask for nothing: the predicate builders
        // (`predicateForEvents`, `predicateForReminders`, `predicateForIncompleteReminders`,
        // `predicateForCompletedReminders`), `cancelFetchRequest(_:)`, `eventStoreIdentifier`, the
        // initializers, and the class method `authorizationStatus(for:)`. Item-level methods (an
        // item's `refresh()`, `rollback()`) are not intercepted.
        let left = ["predicateFor", "cancelFetchRequest", "eventStoreIdentifier", "init(", "authorizationStatus"]
        for (name, expected) in [("final class GuardedTestStore: EKEventStore", members),
                                 ("final class GuardedRaisingEventStore: CheICalRaisingEventStore", members.filter { !raisingOwn.contains($0) })] {
            let start = try XCTUnwrap(code.range(of: name), name)
            let body = try XCTUnwrap(SourcePins.body(of: name, in: code), name)
            _ = start
            let overrides = SourcePins.ranges(ofPattern: #"\boverride\s+(?:func|var)\s+[^{]*"#, in: body).map { String(body[$0]) }
            XCTAssertEqual(overrides.count, expected.count, "\(name): \(overrides)")
            for member in expected {
                XCTAssertEqual(overrides.filter { $0.hasPrefix(member) }.count, 1, "\(name): \(member)")
                let memberStart = try XCTUnwrap(body.range(of: member), member)
                let brace = try XCTUnwrap(body.range(of: "{", range: memberStart.upperBound..<body.endIndex), member)
                let rest = body[brace.upperBound...].drop { $0.isWhitespace }
                XCTAssertTrue(rest.hasPrefix("LiveStoreGuard.check("), "\(name): \(member) checks first")
            }
            for name in left {
                XCTAssertFalse(overrides.contains { $0.contains(name) }, "\(name) is left deliberately")
            }
        }
    }

    /// A forTesting manager's store is reached only through the checked `eventStore`: the init sets
    /// it once, and hands it to the live authorization source only when no probe is given (`shared`).
    func testTheManagersOwnStoreIsReachedOnlyThroughTheCheckedAccessor() throws {
        let manager = SourcePins.code(try SourcePins.source("EventKit/EventKitManager.swift"))
        XCTAssertEqual(SourcePins.ranges(ofPattern: #"\bstore\b"#, in: try XCTUnwrap(SourcePins.body(of: "fileprivate init(authorizationSource: AuthorizationStatusSource? = nil,", in: manager))).count, 4,
                       "made, set as liveEventStore, and `store: store` to LiveAuthorizationStatusSource only when no probe is passed")
        XCTAssertEqual(SourcePins.ranges(of: "self.authorizationSource = authorizationSource ?? LiveAuthorizationStatusSource(store: store)", in: manager).count, 1)
    }

    /// PR #603 Codex seat M3: no test opts in. The only call of `allowingLiveStore` is this file's own
    /// test of its scope, and it returns nothing, so no store leaves the scope through its result.
    func testNoTestOptsIntoTheLiveStore() throws {
        let tests = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        var sites: [String] = []
        for file in try SourceScan.swiftFiles(under: tests) {
            // Comments blanked, strings kept (`SourcePins.code` misreads CalendarEmptinessTests' multi-line
            // string); the pattern is a call with a trailing closure, which no string here spells.
            let code = SourceScan.codeOnly(try String(contentsOf: file, encoding: .utf8))
            for range in SourcePins.ranges(ofPattern: #"\ballowingLiveStore\s*[\{(]"#, in: code) {
                // The test whose body holds the call: the last `func test…` before it.
                let before = code[..<range.lowerBound]
                let test = before.range(of: "func test", options: .backwards).map { before[$0.lowerBound...].prefix { $0 != "(" } }
                sites.append("\(file.lastPathComponent): \(test.map(String.init) ?? "?")")
            }
        }
        XCTAssertEqual(sites.sorted(), ["LiveStoreGuardTests.swift: func testAllowingLiveStoreLiftsItForItsScopeOnly"])
        let guardCode = SourcePins.code(try SourcePins.source("EventKit/LiveStoreGuard.swift"))
        XCTAssertEqual(SourcePins.ranges(of: "static func allowingLiveStore(_ body: () async throws -> Void) async rethrows {", in: guardCode).count, 1)
        let sources = try SourceScan.swiftFiles().map { SourcePins.code(try String(contentsOf: $0, encoding: .utf8)) }.joined()
        XCTAssertEqual(SourcePins.ranges(of: "allowingLiveStore", in: sources).count, 1, "declared, and called from no Sources file")
    }
}
