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
        for line in SetupRunner.openingLines(nonInteractive: true) {
            XCTAssertFalse(step3.contains(line), "Step 3 shows no non-interactive line: \(line)")
        }
        XCTAssertFalse(step3.contains("pop up two dialogs"))
        XCTAssertFalse(step3.contains("access: ✓ granted"), "an interactive run prints no access line")
        // #672: what to do for each row of the window is in the grant-attribution source, which Step 3 links to.
        XCTAssertFalse(step3.contains("has its own **Open System Settings** button"))
        XCTAssertEqual(step3.components(separatedBy: "grant-attribution.md#4-giving-cheicalmcp-its-own-access)").count - 1, 1,
                       "Step 3 links to the source's section on the window once")
        let source = try repoFile(GrantGuidanceSingleSourceTests.sourcePath)
        XCTAssertEqual(source.components(separatedBy: "Builds with #622 give a denied, write-only or error row an Open System Settings button.").count - 1, 1,
                       "the source names a denied row's own settings button once")
        // #672: Step 3 no longer explains the line after the two; the source's section 4 does.
        XCTAssertFalse(step3.contains("or a `WARNING:` line when the grant will be recorded for another app"))
    }

    func testTheLaunchdBlockSaysAWindowOpens() throws {
        let block = try section("### launchd / Automation", in: try repoFile("README.md"))
        XCTAssertFalse(block.contains("triggers TCC permission dialog"))
        XCTAssertFalse(block.contains("in the dialog that appears"))
        XCTAssertEqual(block.components(separatedBy: "# Run once from Terminal.app on the Mac (opens the setup window)").count - 1, 1)
    }

    func testTheSourceCommentsNoLongerDescribeAHeadlessFallback() throws {
        let window = try SourcePins.source("SetupWindow.swift")
        let runner = try SourcePins.source("SetupRunner.swift")
        XCTAssertFalse(window.contains("degrades to the"))
        XCTAssertFalse(runner.contains("degrade to the headless"))
        XCTAssertFalse(runner.contains("minus\n/// the SwiftUI window"))
        XCTAssertFalse(runner.contains("minus the SwiftUI window"))
    }

    /// The troubleshooting skill's re-prompt step and its Claude Code checklist describe the window.
    func testTheTroubleshootingSkillDescribesTheWindow() throws {
        let skill = try repoFile("plugin/skills/troubleshoot-tcc/SKILL.md")
        XCTAssertFalse(skill.contains("Two macOS dialogs should appear"))
        XCTAssertFalse(skill.contains("click **Allow** on both dialogs (Calendar + Reminders)"))
        // #672: the skill's `--setup` step links to the source, which describes the window.
        let step5 = try section("### Step 5: Give CheICalMCP its own access with `--setup`", in: skill)
        XCTAssertEqual(step5.components(separatedBy: "references/grant-attribution.md#4-giving-cheicalmcp-its-own-access)").count - 1, 1)
        XCTAssertFalse(skill.contains("in the setup window click each Grant button"))
        let source = try repoFile(GrantGuidanceSingleSourceTests.sourcePath)
        XCTAssertEqual(source.components(separatedBy: "A window opens; nothing is requested until a Grant button is clicked (read from the code).").count - 1, 1)
    }

    /// The changelog entries and the user-present release gate of #621 / #622 stand once each.
    func testTheChangelogAndTheReleaseGateCarryTheChange() throws {
        let changelog = try repoFile("CHANGELOG.md")
        for phrase in ["**`--setup` window: each row opens its own System Settings pane, and the interactive run says a window opens** (#622)",
                       "**The never-compiled headless `--setup` fallback is removed** (#621)"] {
            XCTAssertEqual(changelog.components(separatedBy: phrase).count - 1, 1, phrase)
        }
        let gate = try repoFile(".claude/rules/mcp-binary-version-testing.md")
        XCTAssertEqual(gate.components(separatedBy: "\n## Release gate：`--setup` 視窗的設定頁按鈕與開頭兩行（#621、#622）\n").count - 1, 1)
    }
}
