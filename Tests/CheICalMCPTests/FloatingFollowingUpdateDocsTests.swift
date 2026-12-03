import XCTest

/// #550: the documents say that the update is refused where an edited occurrence's `/RID=` reads two
/// ways, and what that leaves out (an occurrence that reads back with a zone of its own). Each phrase
/// occurs exactly once in its document.
final class FloatingFollowingUpdateDocsTests: XCTestCase {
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

    func testTheReadmesSayTheUpdateIsRefusedAndWhatIsNotCovered() throws {
        try assertOnce(["`update_event` with span `future` through such an identifier is refused, writing nothing, for an occurrence that is timed and has no time zone of its own",
                        "so that call may still go ahead there. At offset 0 the update goes ahead, which was not measured."],
                       in: "README.md")
        try assertOnce(["這時經它的 ID 做 span `future` 的 `update_event` 會被拒絕，什麼都不寫（#550，維護者的決定）",
                        "所以那裡的呼叫仍可能照常執行。時差是 0 時照常更新，這種情況沒有量過。"],
                       in: "README_zh-TW.md")
    }

    func testTheChangelogSaysWhatIsRefusedAndWhatIsNot() throws {
        try assertOnce(["**BREAKING (behavior) — a span `future` update through an edited occurrence whose `/RID=` reads two ways is refused** (#550",
                        "whether #550's occurrences read back that way after their series got its zone was not measured, so the measured call may still go ahead.",
                        "A right call can now be refused: an update through an occurrence moved later in a series with no time zone (gate cell 8, A2) went ahead on `main`."],
                       in: "CHANGELOG.md")
    }

    func testTheReleaseGateHasTheRefusalAndCellEightSaysIt() throws {
        try assertOnce(["## Release gate：經 `/RID=` 讀成兩種時刻的修改場次做 span `future` 更新被拒絕（#550）",
                        "沒有時區、時差不是 0 時，那個呼叫會被拒絕（#550 修正後）",
                        "記下之後的場次在哪一天（#550 的量測形狀，這個修正沒有涵蓋）"],
                       in: ".claude/rules/mcp-binary-version-testing.md")
        XCTAssertFalse(try text(".claude/rules/mcp-binary-version-testing.md").contains("拒絕，訊息與有時區的系列相同（兩個方向、#550 那一句）"))
    }
}
