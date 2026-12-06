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
                        "In a timed series with no time zone the refusal gives no such route: in its place it says that the call is refused for a timed occurrence with no time zone of its own when the occurrence that call would save carries `/RID=` digits at the end of its identifier or external identifier that give two different instants on this Mac (read as an instant and as its original wall-clock time written as UTC, which is so wherever this Mac's offset from UTC is not 0 at that instant) (#550), and that without such digits this check does not refuse it;",
                        // #652: what span `this` refuses on one occurrence, and the update is not refused without readable digits.
                        "it names `update_event` with span `this` for that occurrence only, says that where the store reports that occurrence as edited on its own span `this` there refuses a recurrence rule or `clear_recurrence`, making that timed occurrence all-day (#564), and a `calendar_name` other than its current calendar, each with an answer of its own, whose routes it does not repeat (the one for a rule goes through the series' identifier; the one for a `calendar_name` was not measured for an occurrence whose `/RID=` reads two ways, and across accounts gives routes for the whole series)",
                        "for an occurrence that is timed and has no time zone of its own when its `/RID=` digits give two different instants on this Mac, which is so wherever this Mac's offset from UTC is not 0 at that instant (#550, the maintainer's decision)",
                        "Without `/RID=` digits this server can read, it does not refuse the update either.",
                        "so that call may still go ahead there. At offset 0 this check does not refuse the update, and what the update does there was not measured."],
                       in: "README.md")
        try assertOnce(["就是如此），經它的 ID 做 span `future` 的 `update_event` 會被拒絕，什麼都不寫（#550，維護者的決定）",
                        "經系列第一個被單獨修改的場次做 span `all`（用它自己的 ID，或用系列識別碼）是從那個場次做同一個儲存，不會被這個檢查拒絕，這種形狀沒有量過。",
                        "沒有時區的非全天系列，訊息不給這條路，改說：場次是計時事件、本身沒有時區",
                        "沒有那些數字時這個檢查不拒絕；只改那個場次用 `update_event` 的 span `this`：store 把那個場次回報為單獨修改過時，span `this` 在那裡會拒絕重複規則或 `clear_recurrence`、把那個計時場次改成全天（#564）、換成別的日曆的 `calendar_name`，各有自己的訊息，這則訊息不重述它們給的路",
                        "沒有 `/RID=` 數字的場次，這個檢查也不拒絕這個更新。",
                        "所以那裡的呼叫仍可能照常執行。時差是 0 時這個檢查不拒絕這個更新，更新在那裡的結果沒有量過。"],
                       in: "README_zh-TW.md")
        for readme in ["README.md", "README_zh-TW.md"] {
            let body = try text(readme)
            XCTAssertFalse(body.contains("which takes no recurrence rule, `calendar_name` or `all_day` there"), readme)
            XCTAssertFalse(body.contains("那裡不能帶重複規則、`calendar_name` 或 `all_day`"), readme)
            // #652 verify round 1: the condition is the two readings, not the offset at an original time this server does not identify.
            XCTAssertFalse(body.contains("wherever this Mac's offset from UTC is not 0 at that occurrence's original time"), readme)
            XCTAssertFalse(body.contains("而這台 Mac 在該場次原本的時間與 UTC 的時差不是 0 時"), readme)
            XCTAssertFalse(body.contains("with an answer that names what to use instead"), readme)
        }
    }

    func testTheChangelogSaysWhatIsRefusedAndWhatIsNot() throws {
        try assertOnce(["**BREAKING (behavior) — a span `future` update through an edited occurrence whose `/RID=` reads two ways is refused** (#550",
                        "whether #550's occurrences read back that way after their series got its zone was not measured, so the measured call may still go ahead.",
                        "A right call can now be refused: an update through an occurrence moved later in a series with no time zone (gate cell 8, A2) went ahead on `main`.",
                        "Span `all` is not refused by this check: through the first occurrence edited on its own (its own identifier, or the series' identifier by the #428 route) it makes the same save with span `future` from that occurrence, which was not measured in this shape.",
                        "The refusal names `update_event` with span `this` for that occurrence only (where the store reports that occurrence as edited on its own, span `this` there refuses a recurrence rule or `clear_recurrence`, making that timed occurrence all-day (#564), and a `calendar_name` other than its current calendar, each with an answer of its own, whose routes the refusal does not repeat) and Calendar for the series or the part of it from an occurrence on.",
                        // #652
                        "### Changed\n\n- **Texts that describe the #549 and #550 refusals state their condition and what span `this` refuses on one occurrence** (#652, wording only)",
                        "The zh README's #549 paragraph and the delete bullet of gate cell 8 now say the occurrence is timed, as the English texts did.",
                        "The answer for a `calendar_name` within one account names `move_events_batch` with span `this`, which needs an `occurrence_dates` day the caller would have to work out (the same rule) and was not measured for an occurrence whose `/RID=` reads two ways",
                        "and that without them this check does not refuse the call; the previous wording made a nonzero offset from UTC sound sufficient."],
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
                        "改成一句：計時、本身沒有時區、`/RID=` 數字在這台 Mac 上讀成兩個不同瞬間的場次（時差不是 0 時就是如此），那個呼叫會被拒絕（沒有那些數字時不拒絕），",
                        "只改這一場用 `update_event` 的 span `this`（store 把那個場次回報為單獨修改過時，span `this` 拒絕重複規則或 `clear_recurrence`、改成全天（#564）、換成別的日曆的 `calendar_name`，各有自己的訊息，這句不重述它們給的路）",
                        // spec-example: edited-occurrence-addressing / The release gate gives the order of the refusal
                        // #652 verify round 1: the order by whether the resolved object has rules of its own, as the code splits it.
                        "拒絕的時機看解析出的物件有沒有自己的重複規則，與 canonical spec 那條 requirement 的分法相同：",
                        "沒有時，檢查的是那個物件本身，拒絕在用它建 undo 紀錄的 snapshot 之前；有時要帶 `occurrence_date`，檢查的是它選出的場次，拒絕在 snapshot 建好之後、指定任何欄位之前。",
                        "兩條路都不寫入、也不進 undo。下面的步驟都在 iCloud 上經場次自己的 id 做，那裡被單獨修改過的場次沒有自己的規則，走的是第一條路；物件回報自己的規則的第二條路",
                        "（Google、Exchange）沒有量過。這個拒絕是 stateless 的"],
                       in: ".claude/rules/mcp-binary-version-testing.md")
        XCTAssertFalse(try text(".claude/rules/mcp-binary-version-testing.md").contains("拒絕，訊息與有時區的系列相同（兩個方向、#550 那一句）"))
        XCTAssertFalse(try text(".claude/rules/mcp-binary-version-testing.md").contains("拒絕在讀紀錄與寫入之前"), "#652: the order is given per path")
        for gone in ["經場次自己的 id 時，拒絕在讀 undo 紀錄的 snapshot 之前", "經系列 id 加 `occurrence_date` 時，", "拒絕在從系列讀出那份 snapshot 之後"] {
            XCTAssertFalse(try text(".claude/rules/mcp-binary-version-testing.md").contains(gone), "#652 verify round 1: not by the kind of identifier: \(gone)")
        }
    }
}
