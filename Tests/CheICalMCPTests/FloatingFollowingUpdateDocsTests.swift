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
                        "In a timed series with no time zone the refusal gives no such route: in its place it says that the call is refused for a timed occurrence with no time zone of its own whose `/RID=` digits this server can read (at the end of the identifier or external identifier of the occurrence that call would save) wherever this Mac's offset from UTC is not 0 at that occurrence's original time (#550), and that without such digits this check does not refuse it;",
                        // #652: what span `this` refuses on one occurrence, and the update is not refused without readable digits.
                        "it names `update_event` with span `this` for that occurrence only (which there takes no recurrence rule or `clear_recurrence`, refuses to make that timed occurrence all-day (#564), and refuses a `calendar_name` other than its current calendar with an answer that names what to use instead)",
                        "Without `/RID=` digits this server can read, it does not refuse the update either.",
                        "so that call may still go ahead there. At offset 0 this check does not refuse the update, and what the update does there was not measured."],
                       in: "README.md")
        try assertOnce(["這時經它的 ID 做 span `future` 的 `update_event` 會被拒絕，什麼都不寫（#550，維護者的決定）",
                        "經系列第一個被單獨修改的場次做 span `all`（用它自己的 ID，或用系列識別碼）是從那個場次做同一個儲存，不會被這個檢查拒絕，這種形狀沒有量過。",
                        "沒有時區的非全天系列，訊息不給這條路，改說：場次是計時事件、本身沒有時區",
                        "讀不到那些數字時這個檢查不拒絕；只改那個場次用 `update_event` 的 span `this`（那裡不能帶重複規則或 `clear_recurrence`，也會拒絕把那個計時場次改成全天（#564），`calendar_name` 換成別的日曆時會被拒絕，那則訊息會說改用什麼）",
                        "讀不到 `/RID=` 數字的場次，這個檢查也不拒絕這個更新。",
                        "所以那裡的呼叫仍可能照常執行。時差是 0 時這個檢查不拒絕這個更新，更新在那裡的結果沒有量過。"],
                       in: "README_zh-TW.md")
        for readme in ["README.md", "README_zh-TW.md"] {
            let body = try text(readme)
            XCTAssertFalse(body.contains("which takes no recurrence rule, `calendar_name` or `all_day` there"), readme)
            XCTAssertFalse(body.contains("那裡不能帶重複規則、`calendar_name` 或 `all_day`"), readme)
        }
    }

    func testTheChangelogSaysWhatIsRefusedAndWhatIsNot() throws {
        try assertOnce(["**BREAKING (behavior) — a span `future` update through an edited occurrence whose `/RID=` reads two ways is refused** (#550",
                        "whether #550's occurrences read back that way after their series got its zone was not measured, so the measured call may still go ahead.",
                        "A right call can now be refused: an update through an occurrence moved later in a series with no time zone (gate cell 8, A2) went ahead on `main`.",
                        "Span `all` is not refused by this check: through the first occurrence edited on its own (its own identifier, or the series' identifier by the #428 route) it makes the same save with span `future` from that occurrence, which was not measured in this shape.",
                        "The refusal names `update_event` with span `this` for that occurrence only (which there takes no recurrence rule or `clear_recurrence`, refuses to make that timed occurrence all-day (#564), and refuses a `calendar_name` other than its current calendar with an answer that names what to use instead) and Calendar for the series or the part of it from an occurrence on.",
                        // #652
                        "- **The #549 and #550 refusal texts state the whole condition and what span `this` refuses on one occurrence** (#652, wording only)",
                        "and that without them this check does not refuse the call; they read as if a nonzero offset from UTC were enough."],
                       in: "CHANGELOG.md")
    }

    func testTheReleaseGateHasTheRefusalAndCellEightSaysIt() throws {
        try assertOnce(["## Release gate：經 `/RID=` 讀成兩種時刻的修改場次做 span `future` 更新被拒絕（#550）",
                        "整個系列或從某一場起的部分用行事曆 App（#550 修正後）",
                        "記下之後的場次在哪一天（#550 的量測形狀，這個修正沒有涵蓋）",
                        "**`56d8d8c9` 之前的簽章 build 只用來替系列設時區**",
                        "在有時區系列的訊息裡接在後面的那條路（`For the rest:`）",
                        "只有第 3 場的標題改了（訊息不給經系列 id 的路",
                        "這兩個都不被這個檢查拒絕，做的是同一個從第一場起的 `.futureEvents`",
                        // #652: cell 8 names the readable digits and what span `this` refuses; the #550 section gives the order per path.
                        "改成一句：計時、本身沒有時區、讀得到 `/RID=` 數字的場次，時差不是 0 時那個呼叫會被拒絕（讀不到那些數字時不拒絕），",
                        "只改這一場用 `update_event` 的 span `this`（不能帶重複規則或 `clear_recurrence`，不能把計時場次改成全天（#564），換成別的日曆的 `calendar_name` 另有一則拒絕）",
                        "經場次自己的 id 時，拒絕在讀 undo 紀錄的 snapshot 之前；經系列 id 加 `occurrence_date` 時，",
                        "拒絕在從系列讀出那份 snapshot 之後、指定任何欄位與寫入之前。兩條路都不寫入、也不進 undo"],
                       in: ".claude/rules/mcp-binary-version-testing.md")
        XCTAssertFalse(try text(".claude/rules/mcp-binary-version-testing.md").contains("拒絕，訊息與有時區的系列相同（兩個方向、#550 那一句）"))
        XCTAssertFalse(try text(".claude/rules/mcp-binary-version-testing.md").contains("拒絕在讀紀錄與寫入之前"), "#652: the order is given per path")
    }
}
