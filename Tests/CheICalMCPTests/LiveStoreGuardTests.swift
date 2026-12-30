import Darwin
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
    private static let tests = URL(fileURLWithPath: #filePath).deletingLastPathComponent()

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

    /// PR #603 verify r4, #591, #613: a release build compiles the deny variable out, so a launched
    /// release child would reach the live gate and store. `LaunchedBinary` locates the debug build only,
    /// and reads the images it is given for the variable's name (`spawn`'s binary, `process`'s executable
    /// unless it resolves under `/bin` or `/usr/bin`, and `running:`), so such a release image is refused;
    /// an image without it is refused here, before anything runs.
    func testNoTestLaunchesAReleaseBinary() throws {
        let helper = SourcePins.code(try String(contentsOf: Self.tests.appendingPathComponent("Helpers/LaunchedBinary.swift"), encoding: .utf8))
        let locator = try XCTUnwrap(SourcePins.body(of: "static func debugBuild() throws -> URL {", in: helper))
        XCTAssertEqual(SourcePins.ranges(of: "FileManager.default.currentDirectoryPath +", in: locator).count, 1)
        let raw = try String(contentsOf: Self.tests.appendingPathComponent("Helpers/LaunchedBinary.swift"), encoding: .utf8)
        let buildDirectory = "." + "build/"   // spelled apart, so this file names no build path itself
        XCTAssertEqual(raw.components(separatedBy: "\"/" + buildDirectory + "debug/CheICalMCP\"").count - 1, 1, "the debug build, the one path")
        XCTAssertEqual(raw.components(separatedBy: buildDirectory).count - 1, 1, "no other build path in the helper")
        // A system program the helper does not read (`/bin/sh -c`, `/usr/bin/env`) could still be handed
        // another build's path, so no file that launches through the helper spells a build path or asks
        // SwiftPM for one, in code or in a string.
        for file in try SourceScan.swiftFiles(under: Self.tests) where file.lastPathComponent != "LaunchedBinary.swift" {
            let text = try String(contentsOf: file, encoding: .utf8)
            guard !SourcePins.ranges(ofPattern: #"\bLaunchedBinary\.(process|spawn)\("#, in: SourceScan.codeOnly(text)).isEmpty else { continue }
            let codeAndStrings = SourceScan.strippingComments(text)
            XCTAssertNil(codeAndStrings.range(of: buildDirectory), file.lastPathComponent)
            XCTAssertNil(codeAndStrings.range(of: "show-" + "bin-path"), file.lastPathComponent)
        }

        let notDebug = FileManager.default.temporaryDirectory.appendingPathComponent("not-a-debug-build-\(UUID().uuidString)")
        try Data("a binary without the variable".utf8).write(to: notDebug)
        defer { try? FileManager.default.removeItem(at: notDebug) }
        // #613: each refusal is asserted by its reason. These files are not executable, so a launch of
        // one fails anyway, and a bare XCTAssertThrowsError would pass without the check.
        let noVariable = "does not carry \(LiveStoreGuard.childDenyVariable)"
        XCTAssertEqual(Self.refusal { try LaunchedBinary.process(notDebug) }?.contains(noVariable), true, "an image without the variable is not launched")
        XCTAssertEqual(Self.refusal { try LaunchedBinary.process(URL(fileURLWithPath: "/bin/sh"), arguments: ["-c", "exit 0"], running: notDebug) }?.contains(noVariable), true,
                       "nor run through a system program")
        var actions: posix_spawn_file_actions_t?
        posix_spawn_file_actions_init(&actions)
        defer { posix_spawn_file_actions_destroy(&actions) }
        XCTAssertEqual(Self.spawnRefusal(notDebug, environment: [:], fileActions: &actions)?.contains(noVariable), true)
        // #613: a system program is told by the resolved path, so `/bin/..` exempts no image, and `spawn`
        // reads its binary whatever its path (it launches the server only).
        let throughBin = URL(fileURLWithPath: "/bin/.." + notDebug.path)
        XCTAssertTrue(throughBin.path.hasPrefix("/bin/"), "the URL keeps the /bin/.. spelling: \(throughBin.path)")
        XCTAssertEqual(Self.refusal { try LaunchedBinary.process(throughBin) }?.contains(noVariable), true, "/bin/.. names no system program")
        XCTAssertEqual(Self.spawnRefusal(URL(fileURLWithPath: "/bin/sh"), arguments: ["-c", "exit 0"], environment: [:], fileActions: &actions)?.contains(noVariable), true,
                       "spawn reads a /bin path too")
        XCTAssertNoThrow(try LaunchedBinary.process(URL(fileURLWithPath: "/bin/sleep"), arguments: ["0"]), "a system program is not an image of the server")
        // An entry appended after the helper's own could unset the variable (a later duplicate wins, #361).
        // #613: refused on a file that carries the variable's bytes but cannot run, never on the debug
        // build, so a regressed guard starts nothing; the reason tells the guard from posix_spawn.
        // #618: before `debugBuild()`, which skips the test when the debug build is missing; this check
        // needs no build.
        let carries = FileManager.default.temporaryDirectory.appendingPathComponent("carries-the-variable-\(UUID().uuidString)")
        try Data(("not an executable, holding " + LiveStoreGuard.childDenyVariable).utf8).write(to: carries)
        defer { try? FileManager.default.removeItem(at: carries) }
        for entry in [LiveStoreGuard.childDenyVariable + "=", LiveStoreGuard.childDenyVariable + "=0"] {
            XCTAssertEqual(Self.spawnRefusal(carries, environment: [:], extraEntries: [entry], fileActions: &actions),
                           "an extra entry may not set \(LiveStoreGuard.childDenyVariable)", entry)
        }
        let debug = try LaunchedBinary.debugBuild()
        XCTAssertNoThrow(try LaunchedBinary.process(debug), "the debug build carries it")
    }

    /// The reason `LaunchedBinary` refused a launch with, or nil when it did not refuse.
    private static func refusal(_ launch: () throws -> Process) -> String? {
        do { _ = try launch(); return nil } catch { return (error as? LaunchedBinary.LaunchRefused)?.reason ?? "\(error)" }
    }

    /// `refusal` for `spawn`. A child it did start (a regressed check) is waited for, so none is left.
    private static func spawnRefusal(_ binary: URL, arguments: [String] = [], environment: [String: String], extraEntries: [String] = [],
                                     fileActions: inout posix_spawn_file_actions_t?) -> String? {
        do {
            let pid = try LaunchedBinary.spawn(binary, arguments: arguments, environment: environment, extraEntries: extraEntries, fileActions: &fileActions)
            var status: Int32 = 0
            waitpid(pid, &status, 0)
            return nil
        } catch {
            return (error as? LaunchedBinary.LaunchRefused)?.reason ?? "\(error)"
        }
    }

    /// PR #603 Codex seat M2: in a binary a test launched, both access checks answer denied before the
    /// gate reads the status, so a tool call there neither prompts nor reads. #591: each entity type is
    /// read from the raw text of its own function, so swapping the two labels is seen.
    func testALaunchedChildDeniesAccessBeforeTheGate() throws {
        let raw = try SourcePins.source("EventKit/EventKitManager.swift")
        let manager = SourcePins.code(raw)
        let rawCharacters = Array(raw)
        let types = ["Calendar", "Reminders"]
        for (entry, type) in [("func ensureCalendarAccess() async throws {", "Calendar"), ("func ensureReminderAccess() async throws {", "Reminders")] {
            let body = try XCTUnwrap(SourcePins.body(of: entry, in: manager), entry)
            let deny = try XCTUnwrap(body.range(of: "if LiveStoreGuard.isDeniedChild { throw EventKitError.accessDenied(type:"), entry)
            let gate = try XCTUnwrap(body.range(of: "try await AuthorizationGate.ensureAccess("), entry)
            XCTAssertLessThan(deny.lowerBound, gate.lowerBound, entry)
            XCTAssertEqual(SourcePins.ranges(of: "#if DEBUG", in: body).count, 1, entry)
            // `SourcePins.code` blanks string literals and keeps positions, so the body's raw text is
            // the same character range of the raw source.
            let offset = manager.distance(from: manager.startIndex, to: try XCTUnwrap(manager.range(of: entry)).lowerBound)
            let rawBody = String(rawCharacters[offset..<(offset + body.count)])
            for label in types {
                XCTAssertEqual(rawBody.components(separatedBy: "if LiveStoreGuard.isDeniedChild { throw EventKitError.accessDenied(type: \"\(label)\"").count - 1,
                               label == type ? 1 : 0, "\(entry): \(label)")
            }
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
        // #613: `LaunchedBinary` tells a debug image by this name's bytes, so the name is compiled only in
        // debug builds: in Sources with comments stripped it occurs once, between this file's `#if DEBUG`
        // and `#else`.
        // #618: every file under `Sources/`, `CheICalMCPObjC` included (it links into the binary): comments
        // stripped in Swift and Objective-C files, the raw text of the others (the property lists).
        let name = LiveStoreGuard.childDenyVariable
        var occurrences: [String: Int] = [:]
        var scanned: [String] = []
        let sources = try SourceScan.sourcesDirectory().deletingLastPathComponent()
        let files = try XCTUnwrap(FileManager.default.enumerator(at: sources, includingPropertiesForKeys: [.isRegularFileKey]))
        for case let file as URL in files {
            guard try file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else { continue }
            let text = String(decoding: try Data(contentsOf: file), as: UTF8.self)
            let code = ["swift", "m", "h"].contains(file.pathExtension) ? SourceScan.strippingComments(text) : text
            let count = code.components(separatedBy: name).count - 1
            if count > 0 { occurrences[file.lastPathComponent] = count }
            scanned.append(file.lastPathComponent)
        }
        for file in ["CheICalMCPObjC.m", "CheICalMCPObjC.h", "Info.plist", "LiveStoreGuard.swift"] {
            XCTAssertTrue(scanned.contains(file), "the scan reads \(file)")
        }
        XCTAssertEqual(occurrences, ["LiveStoreGuard.swift": 1], "the deny variable's name, outside comments")
        let stripped = SourceScan.strippingComments(raw)
        let literal = try XCTUnwrap(stripped.range(of: name))
        XCTAssertLessThan(try XCTUnwrap(stripped.range(of: "#if DEBUG")).upperBound, literal.lowerBound)
        XCTAssertLessThan(literal.upperBound, try XCTUnwrap(stripped.range(of: "#else")).lowerBound)
        // A store check stops in a launched child as well; an entry check only under XCTest.
        let store = try XCTUnwrap(SourcePins.body(of: "static func storeViolation(_ what: StaticString) -> String? {", in: code))
        XCTAssertTrue(store.contains("if let message = violation(what) { return message }"), store)
        XCTAssertTrue(store.contains("guard isDeniedChild, !liveStoreAllowed else { return nil }"), store)
        let entry = try XCTUnwrap(SourcePins.body(of: "static func violation(_ what: StaticString) -> String? {", in: code))
        XCTAssertTrue(entry.contains("guard isUnderXCTest, !liveStoreAllowed else { return nil }"), entry)
        XCTAssertFalse(entry.contains("isDeniedChild"), entry)
    }

    /// PR #603 Codex seat M2, #591: every launch in the tests goes through `LaunchedBinary`, which makes
    /// the `Process` (or calls `posix_spawn`) and sets its environment with `CHE_ICAL_DENY_LIVE_STORE=1`
    /// in the same body, unconditionally. No other test file makes a process, spawns, forks, or sets a
    /// process's executable or environment, except the two that launch other programs only:
    /// `LiveTCCDatabaseSourceTests` (`/usr/bin/sqlite3`) and `Helpers/ChildAttribution` (`/bin/sleep`).
    func testEveryLaunchOfTheBinarySetsTheDenyVariable() throws {
        let launch = Self.launch
        var others: [String: Int] = [:]
        var throughHelper: [String] = []
        for file in try SourceScan.swiftFiles(under: Self.tests) where file.lastPathComponent != "LaunchedBinary.swift" {
            // `SourceScan.codeOnly` reads raw strings (`SourcePins.code` does not), so the patterns in
            // this file's own raw string literals are blanked, not read as code.
            let code = SourceScan.codeOnly(try String(contentsOf: file, encoding: .utf8))
            let count = SourcePins.ranges(ofPattern: launch, in: code).count
            if count > 0 { others[file.lastPathComponent] = count }
            if !SourcePins.ranges(ofPattern: #"\bLaunchedBinary\.(process|spawn)\("#, in: code).isEmpty { throughHelper.append(file.lastPathComponent) }
        }
        // One `Process()` and its executable each; neither sets an environment.
        XCTAssertEqual(others, ["ChildAttribution.swift": 2, "LiveTCCDatabaseSourceTests.swift": 2])
        let sleep = try String(contentsOf: Self.tests.appendingPathComponent("Helpers/ChildAttribution.swift"), encoding: .utf8)
        XCTAssertEqual(sleep.components(separatedBy: #"executableURL = URL(fileURLWithPath: "/bin/sleep")"#).count - 1, 1)
        let sqlite = try String(contentsOf: Self.tests.appendingPathComponent("LiveTCCDatabaseSourceTests.swift"), encoding: .utf8)
        XCTAssertEqual(sqlite.components(separatedBy: #"executableURL = URL(fileURLWithPath: "/usr/bin/sqlite3")"#).count - 1, 1)
        XCTAssertEqual(throughHelper.sorted(), ["LiveStoreGuardTests.swift", "MultiDayGuardBinaryTests.swift", "PrintTCCPathBinaryTests.swift", "SelfDisclaimBinaryTests.swift",
                                                "StdioEOFDrainTests.swift", "TCCDriftDetectorBannerTests.swift", "WorkflowPermissionsTests.swift"])

        let raw = try String(contentsOf: Self.tests.appendingPathComponent("Helpers/LaunchedBinary.swift"), encoding: .utf8)
        let helper = SourcePins.code(raw)
        XCTAssertEqual(SourcePins.ranges(ofPattern: launch, in: SourceScan.codeOnly(raw)).count, 4, "one Process, its executable, its environment, one posix_spawn")
        let process = SourceScan.collapsingWhitespace(try XCTUnwrap(SourcePins.body(of: "static func process(", in: helper)))
        XCTAssertTrue(process.hasSuffix("{ try requireDebugImages(executable: executable, binary: binary) let process = Process() process.executableURL = executable process.arguments = arguments process.environment = Self.environment(environment) return process }"), process)
        let spawn = SourceScan.collapsingWhitespace(try XCTUnwrap(SourcePins.body(of: "static func spawn(", in: helper)))
        for line in ["{ guard !extraEntries.contains(where: { $0.hasPrefix(LiveStoreGuard.childDenyVariable +",
                     "try requireDebugImage(binary) let entries = Self.environment(environment).map { } + extraEntries",
                     // #613: the environment passed is the one built from those entries.
                     "let envp: [UnsafeMutablePointer<CChar>?] = entries.map { strdup($0) } + [nil]",
                     "let result = posix_spawn(&pid, binary.path, &fileActions, nil, argv, envp)"] {
            XCTAssertEqual(SourcePins.ranges(of: line, in: spawn).count, 1, line)
        }
        XCTAssertEqual(SourcePins.ranges(of: "envp", in: spawn).count, 3, "envp is built from the entries and passed as it is")
        // The value is a literal, blanked in the code, so it is read from the raw text.
        let environment = SourceScan.collapsingWhitespace(try XCTUnwrap(SourcePins.body(of: "private static func environment(", in: raw)))
        XCTAssertTrue(environment.hasSuffix("{ var environment = base ?? ProcessInfo.processInfo.environment environment[LiveStoreGuard.childDenyVariable] = return environment }"), environment)
        XCTAssertEqual(raw.components(separatedBy: #"environment[LiveStoreGuard.childDenyVariable] = "1""#).count - 1, 1)
    }

    /// #613: `CLAUDE.md` and the #600 entry name the helper's entry points, not its private `environment`.
    func testTheDocsNameTheLaunchHelpersEntryPoints() throws {
        let root = Self.tests.deletingLastPathComponent().deletingLastPathComponent()
        let claude = try String(contentsOf: root.appendingPathComponent("CLAUDE.md"), encoding: .utf8)
        let changelog = try String(contentsOf: root.appendingPathComponent("CHANGELOG.md"), encoding: .utf8)
        let unreleased = changelog.components(separatedBy: "\n## [1.23.0]").first ?? changelog
        for (name, text, phrase) in [
            ("CLAUDE.md", claude, "`LaunchedBinary.debugBuild()` locates it, and `LaunchedBinary.process(...)` or `LaunchedBinary.spawn(...)` launches it"),
            ("CHANGELOG [Unreleased]", unreleased, "(through `LaunchedBinary.process` or `LaunchedBinary.spawn`, on the image `LaunchedBinary.debugBuild` locates; #613)"),
        ] {
            XCTAssertEqual(text.components(separatedBy: phrase).count - 1, 1, "\(name): \(phrase)")
            XCTAssertNil(text.range(of: "LaunchedBinary.environment"), name)
        }
        // #618: the image is read only where the helper reads it, so a launch through a system program
        // passes it as `running:`.
        XCTAssertEqual(claude.components(separatedBy: "so a launch through a system program (`/usr/bin/env`, `/bin/sh`) must pass the server image as `running:`").count - 1, 1)
        XCTAssertNil(claude.range(of: "the server image they are given is read first"))
        // #626 item 1: only `process` leaves a program under `/bin` or `/usr/bin` unread; `spawn` reads whatever it
        // launches and refuses such a program (`testNoTestLaunchesAReleaseBinary` refuses a `spawn` of `/bin/sh`).
        XCTAssertEqual(claude.components(separatedBy: "For `process`, a program under `/bin` or `/usr/bin` is not read, nor any image it finds in its arguments").count - 1, 1)
        XCTAssertEqual(claude.components(separatedBy: "`spawn` reads whatever it launches, so it refuses such a program.").count - 1, 1)
        XCTAssertNil(claude.range(of: "`running:`; an image without that variable's name, such as a release build, is refused. A program under"))
    }

    /// What `testEveryLaunchOfTheBinarySetsTheDenyVariable` counts as launching, or as setting a launch's
    /// executable or environment. #613: an in-place write to a `Process`'s optional environment
    /// (`?[…] =`, `![…] =`, `removeValue` and the like), `popen(` and `launchedProcess(` count too; a
    /// read of `ProcessInfo`'s environment, which is not optional, does not. #618: also a compound
    /// assignment, a `?` or `!` after the subscript (a `!` followed by `=` stays a comparison), a key
    /// holding one level of brackets, a mutating method on the dictionary (`remove…`, `updateValue`,
    /// `merge`, `popFirst`, `reserveCapacity`) or on the value (`append…`, `insert…`, `remove…`,
    /// `replace…`), and the environment passed inout (`&…environment`, not after `&` or a word).
    private static let launch = #"\bProcess\s*\(\s*\)|\bProcess\.run\(|\bposix_spawnp?\(|\bfork\(|\bexecv[pe]*\(|\bsystem\(|\.(environment|executableURL|launchPath)\s*="#
        + #"|\.environment[?!]\s*"# + key + #"(?:\?|!(?!=))?\s*(?:[-+*/%&|^]|<<|>>)?=(?!=)"#
        + #"|\.environment[?!]\s*(?:"# + key + #"[?!]?\s*)?\.\s*(remove\w*|updateValue|merge|popFirst|reserveCapacity|append\w*|insert\w*|replace\w*)\b"#
        + #"|(?<![&\w])&[\w.?!\[\]]*\.environment\b|\bpopen\(|\blaunchedProcess\("#
    /// A subscript whose key may hold one level of brackets (`[keys[0]]`).
    private static let key = #"\[(?:[^\[\]\n]|\[[^\[\]\n]*\])*\]"#

    /// #613: each form the launch scan is meant to catch is caught, and a read is not.
    func testTheLaunchScanCatchesEveryForm() {
        func caught(_ text: String) -> Bool { !SourcePins.ranges(ofPattern: Self.launch, in: text).isEmpty }
        for text in ["let p = Process()", "try Process.run(url, arguments: [])", "posix_spawn(&pid, path, nil, nil, argv, envp)",
                     "posix_spawnp(&pid, name, nil, nil, argv, envp)", "fork()", "execve(path, argv, envp)", "system(command)",
                     "p.environment = [:]", "p.executableURL = url", "p.launchPath = path",
                     #"p.environment?["X"] = "0""#, #"p.environment!["X"]=nil"#, #"p.environment?.removeValue(forKey: "X")"#,
                     "p.environment!.removeValue(forKey: key)", "p.environment?.merge(extra) { $1 }", "p.environment?.removeAll()",
                     #"popen("ls", "r")"#, "Process.launchedProcess(launchPath: path, arguments: [])",
                     // #618: each row below is caught by one part of the pattern only (a compound assignment, a
                     // `?` or `!` after the subscript, a key holding brackets, a method on the value, `remove(at:)`,
                     // `updateValue`, an inout argument, and each other method name).
                     #"p.environment?["X"]? += "0""#, "p.environment![key]! = value", #"p.environment?[keys[0]] = "0""#,
                     #"p.environment?["X"]?.append("0")"#, "p.environment?.remove(at: index)",
                     #"p.environment?.updateValue("0", forKey: "X")"#, "strip(&p.environment)", "p.environment?.popFirst()",
                     "p.environment!.reserveCapacity(4)", #"p.environment?["X"]?.insert("0", at: i)"#,
                     #"p.environment?["X"]?.replaceSubrange(r, with: "0")"#] {
            XCTAssertTrue(caught(text), text)
        }
        for text in [#"ProcessInfo.processInfo.environment["TZ"]"#, #"ProcessInfo.processInfo.environment["TZ"] == zone"#,
                     #"if p.environment?["X"] == "1" {"#, #"let value = p.environment?["X"]"#, "p.environment?.keys",
                     // #618: comparisons and reads next to the new forms.
                     #"p.environment?["X"] != nil"#, #"p.environment!["X"]!="1""#, #"p.environment?["X"]?.hasPrefix("1")"#,
                     #"if a&&p.environment?["X"] == "1" {"#] {
            XCTAssertFalse(caught(text), text)
        }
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
        XCTAssertEqual(SourcePins.ranges(ofPattern: #"\bstore\b"#, in: try XCTUnwrap(SourcePins.body(of: "fileprivate init(fakes: Fakes = Fakes(),", in: manager))).count, 4,
                       "made, set as liveEventStore, and `store: store` to LiveAuthorizationStatusSource only when no probe is passed")
        XCTAssertEqual(SourcePins.ranges(of: "self.authorizationSource = fakes.probe ?? LiveAuthorizationStatusSource(store: store)", in: manager).count, 1)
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
