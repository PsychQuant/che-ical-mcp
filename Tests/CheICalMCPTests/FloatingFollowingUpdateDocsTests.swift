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
                        "Span `all` through the series' first occurrence edited on its own (its own identifier, or the series' identifier) makes the same save from that occurrence and is not refused by this check; that was not measured in this shape.",
                        "In a timed series with no time zone the refusal gives no such route: in its place it says that the call is refused for a timed occurrence with no time zone of its own wherever this Mac's offset from UTC is not 0 (#550)",
                        "so that call may still go ahead there. At offset 0 this check does not refuse the update, and what the update does there was not measured."],
                       in: "README.md")
        try assertOnce(["這時經它的 ID 做 span `future` 的 `update_event` 會被拒絕，什麼都不寫（#550，維護者的決定）",
                        "經系列第一個被單獨修改的場次做 span `all`（用它自己的 ID，或用系列識別碼）是從那個場次做同一個儲存，不會被這個檢查拒絕，這種形狀沒有量過。",
                        "沒有時區的非全天系列，訊息不給這條路，改說：場次是計時事件、本身沒有時區",
                        "所以那裡的呼叫仍可能照常執行。時差是 0 時這個檢查不拒絕這個更新，更新在那裡的結果沒有量過。"],
                       in: "README_zh-TW.md")
    }

    func testTheChangelogSaysWhatIsRefusedAndWhatIsNot() throws {
        try assertOnce(["**BREAKING (behavior) — a span `future` update through an edited occurrence whose `/RID=` reads two ways is refused** (#550",
                        "whether #550's occurrences read back that way after their series got its zone was not measured, so the measured call may still go ahead.",
                        "A right call can now be refused: an update through an occurrence moved later in a series with no time zone (gate cell 8, A2) went ahead on `main`.",
                        "Span `all` is not refused by this check: through the first occurrence edited on its own (its own identifier, or the series' identifier by the #428 route) it makes the same save with span `future` from that occurrence, which was not measured in this shape.",
                        "The refusal names `update_event` with span `this` for that occurrence only (which takes no recurrence rule, `calendar_name` or `all_day` there) and Calendar for the series or the part of it from an occurrence on."],
                       in: "CHANGELOG.md")
    }

    func testTheReleaseGateHasTheRefusalAndCellEightSaysIt() throws {
        try assertOnce(["## Release gate：經 `/RID=` 讀成兩種時刻的修改場次做 span `future` 更新被拒絕（#550）",
                        "整個系列或從某一場起的部分用行事曆 App（#550 修正後）",
                        "記下之後的場次在哪一天（#550 的量測形狀，這個修正沒有涵蓋）",
                        "**`56d8d8c9` 之前的簽章 build 只用來替系列設時區**",
                        "在有時區系列的訊息裡接在後面的那條路（`For the rest:`）",
                        "只有第 3 場的標題改了（訊息不給經系列 id 的路",
                        "這兩個都不被這個檢查拒絕，做的是同一個從第一場起的 `.futureEvents`"],
                       in: ".claude/rules/mcp-binary-version-testing.md")
        XCTAssertFalse(try text(".claude/rules/mcp-binary-version-testing.md").contains("拒絕，訊息與有時區的系列相同（兩個方向、#550 那一句）"))
    }
}
