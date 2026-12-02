import XCTest
@testable import CheICalMCP

/// #621 / #622: the texts that describe an interactive `--setup` run. Before #622 they described the
/// run before the window (#13, #163): two dialogs popping up and an access line per entity. The
/// interactive run opens the setup window and requests nothing until a Grant button is clicked.
final class SetupWindowDocsTests: XCTestCase {

    private func repoFile(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    /// The section from `heading` up to the next heading of the same or a higher level. A `#` line
    /// inside a fenced code block (a shell comment) is not a heading.
    private func section(_ heading: String, in text: String) throws -> String {
        let lines = text.components(separatedBy: "\n")
        let start = try XCTUnwrap(lines.firstIndex(of: heading), "missing heading \(heading)")
        let level = heading.prefix { $0 == "#" }.count
        var end = lines.endIndex
        var inFence = false
        for index in (start + 1)..<lines.endIndex {
            let line = lines[index]
            if line.hasPrefix("```") { inFence.toggle(); continue }
            let hashes = line.prefix { $0 == "#" }.count
            if !inFence, hashes > 0, hashes <= level, line.dropFirst(hashes).hasPrefix(" ") { end = index; break }
        }
        return lines[start..<end].joined(separator: "\n")
    }

    func testTheMcpbGuideShowsTheWindowRun() throws {
        let step3 = try section("### Step 3 — run `--setup` from Terminal", in: try repoFile("mcpb/README.md"))
        for line in SetupRunner.openingLines(nonInteractive: false) {
            XCTAssertEqual(step3.components(separatedBy: line).count - 1, 1, "Step 3 shows the interactive line once: \(line)")
        }
        XCTAssertFalse(step3.contains("Requesting Calendar & Reminders permissions"))
        XCTAssertFalse(step3.contains("pop up two dialogs"))
        XCTAssertFalse(step3.contains("access: ✓ granted"), "an interactive run prints no access line")
        XCTAssertTrue(step3.contains("**Open System Settings**"), "a denied row's own settings button is named")
    }

    func testTheLaunchdBlockSaysAWindowOpens() throws {
        let block = try section("### launchd / Automation", in: try repoFile("README.md"))
        XCTAssertFalse(block.contains("triggers TCC permission dialog"))
        XCTAssertFalse(block.contains("in the dialog that appears"))
        XCTAssertTrue(block.contains("# Step 1: Run once from Terminal (opens the setup window)"))
    }

    func testTheSourceCommentsNoLongerDescribeAHeadlessFallback() throws {
        let window = try SourcePins.source("SetupWindow.swift")
        let runner = try SourcePins.source("SetupRunner.swift")
        XCTAssertFalse(window.contains("degrades to the"))
        XCTAssertFalse(runner.contains("degrade to the headless"))
        XCTAssertFalse(runner.contains("minus\n/// the SwiftUI window"))
        XCTAssertFalse(runner.contains("minus the SwiftUI window"))
    }
}
