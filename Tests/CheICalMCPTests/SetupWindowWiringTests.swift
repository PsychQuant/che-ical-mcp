import XCTest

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
        let run = try XCTUnwrap(SourcePins.body(of: "static func run() -> Never", in: try SourcePins.source("SetupWindow.swift")))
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

    /// #622: `main.swift` prints the opening lines of the path it takes, from one helper, and the old
    /// literals live only in that helper.
    func testMainPrintsThePathsOwnOpeningLines() throws {
        let main = try code("main.swift")
        XCTAssertEqual(SourcePins.ranges(ofPattern: #"SetupRunner\.openingLines\(\s*nonInteractive:\s*nonInteractive\s*\)"#, in: main).count, 1)
        let raw = try SourcePins.source("main.swift")
        XCTAssertFalse(raw.contains("Requesting Calendar & Reminders permissions"))
        XCTAssertFalse(raw.contains("the delegate exits once the TCC dialogs resolve"))
        XCTAssertEqual(raw.components(separatedBy: "runInteractive() never returns; the app ends when the setup window is closed").count - 1, 1)
    }
}
