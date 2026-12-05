import XCTest

/// #537: the documents say that the check of #321 finds a series under a new identifier this server's
/// move or calendar change gave it, and what was not measured or covered. Each phrase occurs exactly once.
final class SeriesRenameDocsTests: XCTestCase {
    private func text(_ relative: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(relative), encoding: .utf8)
    }

    private func assertOnce(_ phrases: [String], in relative: String, file: StaticString = #filePath, line: UInt = #line) throws {
        let body = try text(relative)
        for phrase in phrases {
            XCTAssertEqual(body.components(separatedBy: phrase).count - 1, 1, "\(relative): \(phrase)", file: file, line: line)
        }
    }

    func testTheReadmesSayTheCheckFollowsARename() throws {
        try assertOnce(["(or the series an undo recreated from it, also under a new identifier that this server's move, calendar change or their undo gave that series, #537)"],
                       in: "README.md")
        try assertOnce(["（或復原從它重建的系列；本伺服器的搬移、改行事曆或它們的復原讓該系列換了新的 identifier 時，也以新的 identifier 認得它，#537）"],
                       in: "README_zh-TW.md")
    }

    func testTheChangelogSaysWhatWasNotMeasuredAndNotCovered() throws {
        try assertOnce(["**Undoing an occurrence delete no longer writes a second event after a move renamed its series** (#537)",
                        "No undo record changes. The check can only find more occurrences of the same series than before, so an undo that wrote into a free slot still does.",
                        "Not measured: whether a whole-series move within a Google account renames the series, and the sequence on any store",
                        "Not covered: a series moved to another calendar and left there, since the check lists only the occurrence's recorded calendar (#653);",
                        "since the old name is noted by its event identifier only. That record finds the series as on `main`, so it can still get the second event."],
                       in: "CHANGELOG.md")
    }

    func testTheReleaseGateSaysItDoesNotBlockATag() throws {
        try assertOnce(["## Release gate：搬移讓系列換了 identifier 之後，單一場次刪除的復原仍認得它（#537）",
                        "整串搬移在 Google 帳號內會不會讓系列換 identifier\n沒有量過（#435 只量過一次性事件），這串步驟在任何 store 上都沒有跑過"],
                       in: ".claude/rules/mcp-binary-version-testing.md")
    }
}
