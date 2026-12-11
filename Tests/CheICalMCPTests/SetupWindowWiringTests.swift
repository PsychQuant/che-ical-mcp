import XCTest
@testable import CheICalMCP

/// #621 / #622: wiring of the `--setup` window that no test can run (the window would take focus on
/// the machine running the suite, and the non-AppKit branch is never compiled). Read from the source
/// with comments and string literals blanked (`SourcePins.code`).
final class SetupWindowWiringTests: XCTestCase {

    private func code(_ file: String) throws -> String { SourcePins.code(try SourcePins.source(file)) }

    /// #621: the headless fallback blocked the main actor on a semaphore while the task that would
    /// signal it waited for the main actor. It is gone: a build without AppKit or SwiftUI stops at a
    /// compile-time `#error` instead.
    func testTheHeadlessFallbackIsACompileTimeError() throws {
        let window = try code("SetupWindow.swift")
        XCTAssertTrue(SourcePins.ranges(of: "DispatchSemaphore", in: window).isEmpty, "no semaphore in SetupWindow.swift")
        XCTAssertTrue(SourcePins.ranges(of: ".wait()", in: window).isEmpty, "nothing waits on the main actor")
        XCTAssertTrue(SourcePins.ranges(of: "requestBoth", in: window).isEmpty, "the window path issues no headless request")
        let run = try XCTUnwrap(SourcePins.body(of: "static func run(target: SetupGrantTarget) -> Never", in: try SourcePins.source("SetupWindow.swift")))
        XCTAssertEqual(SourcePins.ranges(ofPattern: #"#else\s*#error\("#, in: run).count, 1,
                       "run()'s non-AppKit branch is a compile-time #error")
        XCTAssertEqual(SourcePins.ranges(of: "app.run()", in: run).count, 1)
    }

    /// #622: the settings control sits in each row and opens that row's pane; nothing hard-codes the
    /// Calendars pane any more.
    func testEachRowOpensItsOwnSettingsPane() throws {
        let window = try code("SetupWindow.swift")
        XCTAssertTrue(SourcePins.ranges(ofPattern: #"openSettings\(\s*\.event\s*\)"#, in: window).isEmpty,
                      "no caller hard-codes the Calendars pane")
        let row = try XCTUnwrap(SourcePins.body(of: "private func entityRow(", in: try SourcePins.source("SetupWindow.swift")))
        XCTAssertEqual(SourcePins.ranges(ofPattern: #"if\s+state\.offersSettingsPane\s*\{"#, in: row).count, 1)
        XCTAssertEqual(SourcePins.ranges(ofPattern: #"model\.openSettings\(\s*entity\s*\)"#, in: row).count, 1)
        let open = try XCTUnwrap(SourcePins.body(of: "func openSettings(_ entity: EKEntityType)", in: try SourcePins.source("SetupWindow.swift")))
        XCTAssertEqual(SourcePins.ranges(ofPattern: #"SetupSettingsPane\.urlString\(\s*for:\s*entity\s*\)"#, in: open).count, 1)
    }

    /// #625: each row is built with its own label, state and entity. A swapped `entity:` would make the
    /// Calendar row's Grant and Open System Settings buttons act on Reminders, and no other test sees it.
    func testEachRowIsBuiltForItsOwnEntity() throws {
        let raw = try SourcePins.source("SetupWindow.swift")
        let body = try XCTUnwrap(SourcePins.body(of: "var body: some View", in: raw))
        XCTAssertEqual(SourcePins.ranges(ofPattern: #"entityRow\("#, in: body).count, 2, "two rows")
        XCTAssertEqual(SourcePins.ranges(ofPattern: #"entityRow\([^,]*,\s*state:\s*model\.calendar\s*,\s*entity:\s*\.event\s*\)"#, in: body).count, 1,
                       "the calendar state goes with the event entity")
        XCTAssertEqual(SourcePins.ranges(ofPattern: #"entityRow\([^,]*,\s*state:\s*model\.reminders\s*,\s*entity:\s*\.reminder\s*\)"#, in: body).count, 1,
                       "the reminders state goes with the reminder entity")
        // The labels are string literals, which the code pins blank; read them from the raw source.
        XCTAssertEqual(SourcePins.ranges(ofPattern: #"entityRow\("Calendar",\s*state:\s*model\.calendar,"#, in: raw).count, 1)
        XCTAssertEqual(SourcePins.ranges(ofPattern: #"entityRow\("Reminders",\s*state:\s*model\.reminders,"#, in: raw).count, 1)
    }

    /// #625: `requestBoth`'s doc says its only caller passes `nonInteractive: true`, so its request
    /// closures never run. One call in all of `Sources/`, with `true`.
    func testRequestBothHasOneCallerAndItPassesTrue() throws {
        var calls = 0
        var trueCalls = 0
        for url in try SourceScan.swiftFiles() {
            let code = SourcePins.code(try String(contentsOf: url, encoding: .utf8))
            calls += SourcePins.ranges(ofPattern: #"\brequestBoth\(\s*nonInteractive:(?!\s*Bool\b)"#, in: code).count
            trueCalls += SourcePins.ranges(ofPattern: #"\bSetupRunner\.requestBoth\(\s*nonInteractive:\s*true\s*\)"#, in: code).count
        }
        XCTAssertEqual(calls, 1, "one call of requestBoth")
        XCTAssertEqual(trueCalls, 1, "and it passes nonInteractive: true")
    }

    /// #625: the non-interactive run prints the per-state guidance from `requestBoth`, after both status lines;
    /// the old block that told every entity to "enable CheICalMCP" is gone.
    func testTheNonInteractiveRunPrintsThePerStateGuidance() throws {
        let runner = SourcePins.code(try SourcePins.source("SetupRunner.swift"))
        let body = try XCTUnwrap(SourcePins.body(of: "static func requestBoth(nonInteractive: Bool) async -> Bool {", in: try SourcePins.source("SetupRunner.swift")))
        let reminders = try XCTUnwrap(SourcePins.ranges(ofPattern: #"await\s+run\([^,]*,\s*entity:\s*\.reminder"#, in: body).first)
        let guidance = try XCTUnwrap(SourcePins.ranges(ofPattern: #"guidanceLines\(\s*reports\s*\)"#, in: body).first)
        XCTAssertLessThan(reminders.lowerBound, guidance.lowerBound, "guidance after both status lines")
        XCTAssertEqual(SourcePins.ranges(ofPattern: #"guidanceLines\("#, in: body).count, 1)
        // Printed, not only computed: the call is the sequence of a loop that prints each line.
        XCTAssertEqual(SourcePins.ranges(ofPattern: #"for\s+line\s+in\s+guidanceLines\(\s*reports\s*\)\s*\{\s*print\(\s*line\s*\)\s*\}"#, in: body).count, 1)
        XCTAssertTrue(SourcePins.ranges(of: "printGuidanceIfNeeded", in: runner).isEmpty)
        XCTAssertTrue(SourcePins.ranges(of: "printGuidanceIfNeeded", in: SourcePins.code(try SourcePins.source("main.swift"))).isEmpty)
    }

    /// #622: `main.swift` prints the opening lines of the path it takes, from one helper, and the old
    /// literals live only in that helper.
    func testMainPrintsThePathsOwnOpeningLines() throws {
        let main = try code("main.swift")
        XCTAssertEqual(SourcePins.ranges(ofPattern: #"SetupRunner\.openingLines\(\s*nonInteractive:\s*nonInteractive\s*\)"#, in: main).count, 1)
        let raw = try SourcePins.source("main.swift")
        XCTAssertFalse(raw.contains("Requesting Calendar & Reminders permissions"))
        for line in SetupRunner.openingLines(nonInteractive: true) + SetupRunner.openingLines(nonInteractive: false) {
            XCTAssertFalse(raw.contains(line), "main.swift holds no opening line of its own: \(line)")
        }
        XCTAssertFalse(raw.contains("the delegate exits once the TCC dialogs resolve"))
        XCTAssertEqual(raw.components(separatedBy: "runInteractive() never returns; the app ends when the setup window is closed").count - 1, 1)
    }
}
