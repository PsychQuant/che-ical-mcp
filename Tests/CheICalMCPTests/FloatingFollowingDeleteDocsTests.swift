import XCTest

/// #549: the documents say that the delete is refused where an edited occurrence's `/RID=` reads two
/// ways, what was measured, what goes ahead unmeasured and what is left out (#647). Each phrase occurs
/// exactly once in its document (a `contains()` pin survives a restatement that drifted).
final class FloatingFollowingDeleteDocsTests: XCTestCase {
    private func assertOnce(_ phrases: [String], in relative: String, file: StaticString = #filePath, line: UInt = #line) throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let text = try String(contentsOf: root.appendingPathComponent(relative), encoding: .utf8)
        for phrase in phrases {
            XCTAssertEqual(text.components(separatedBy: phrase).count - 1, 1, "\(relative): \(phrase)", file: file, line: line)
        }
    }

    func testTheReadmesSayTheDeleteIsRefused() throws {
        try assertOnce(["it also says that `delete_event` refuses that delete for an occurrence with no time zone of its own wherever this Mac's offset from UTC is not 0 at that occurrence's original time",
                        "At offset 0 the delete goes ahead, which was not measured.",
                        "`delete_events_batch` with span `future` through such an identifier is not refused yet (#647)."],
                       in: "README.md")
        try assertOnce(["`delete_event` 會拒絕這個刪除，因為它的 `/RID=` 會讀成兩個不同的時間",
                        "時差是 0 時照常刪除，這種情況沒有量過。",
                        "`delete_events_batch` 經這種 ID 的 span `future` 還沒有拒絕（#647）。"],
                       in: "README_zh-TW.md")
        for readme in ["README.md", "README_zh-TW.md"] {
            let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            let text = try String(contentsOf: root.appendingPathComponent(readme), encoding: .utf8)
            XCTAssertFalse(text.contains("it also names a known defect (#549"), readme)
            XCTAssertFalse(text.contains("訊息還會點出一個已知缺陷（#549"), readme)
        }
    }

    func testTheChangelogSaysWhatIsRefusedAndWhatIsNot() throws {
        try assertOnce(["**BREAKING (behavior) — a span `future` delete through an edited occurrence whose `/RID=` reads two ways is refused** (#549)",
                        "A right call can now be refused (an occurrence edited while the series had a zone, whose digits are an instant).",
                        "Not covered: `delete_events_batch` with span `future` through such an identifier, which still makes that delete (#647)."],
                       in: "CHANGELOG.md")
    }

    func testTheReleaseGateHasTheRefusalAndCellEightSaysIt() throws {
        try assertOnce(["## Release gate：沒有時區的系列經修改場次的 id 做 span `future` 刪除被拒絕（#549）",
                        "（#549 修正後的文字；修正前是「已知缺陷 #549」那一句）",
                        "在時差為 0 的 Mac 上兩種讀法相同，第 2 步不會被拒絕"],
                       in: ".claude/rules/mcp-binary-version-testing.md")
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let rules = try String(contentsOf: root.appendingPathComponent(".claude/rules/mcp-binary-version-testing.md"), encoding: .utf8)
        XCTAssertFalse(rules.contains("#549 修好時，這一步的預期"), "the cell no longer waits for the fix")
    }
}
