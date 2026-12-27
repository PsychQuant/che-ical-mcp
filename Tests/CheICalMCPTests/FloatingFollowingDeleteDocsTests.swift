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
        try assertOnce(["it also says that `delete_event` refuses that delete for a timed occurrence with no time zone of its own when the occurrence that delete would remove carries `/RID=` digits at the end of its identifier or external identifier that give two different instants on this Mac",
                        "Without such digits it does not refuse the delete either.",
                        "Where the two readings are one instant, as at offset 0 outside a daylight-saving change, this check does not refuse the delete, and what the delete does there was not measured.",
                        "`delete_events_batch` with span `future` through such an identifier refuses that row in the same cases, by `event_ids` or by date range, in the dry run too (#647); by date range the dry run takes the rows it shows no refusal for as going ahead, so it shows no refusal after one that the real call then refuses or fails, nor one that is only found on the occurrence of the row's date.",
                        "and names `delete_event` with span `this` for that occurrence only and Calendar for the series or the part of it from an occurrence on."],
                       in: "README.md")
        try assertOnce(["`delete_event` 會拒絕這個刪除（#549",
                        // #652: the delete paragraph says timed (計時), as the update paragraph does, and names the readable digits.
                        "訊息還會說：場次是計時事件、本身沒有時區，要刪的場次在識別碼或外部識別碼結尾有 `/RID=` 數字，而那些數字在這台 Mac 上讀成兩個不同的瞬間時",
                        "沒有那些數字時，這個檢查也不拒絕這個刪除。",
                        "兩種讀法是同一個瞬間時（例如時差是 0、又不在夏令時間切換時），這個檢查不拒絕這個刪除，刪除在那裡的結果沒有量過。",
                        "`delete_events_batch` 經這種 ID 的 span `future`（依 `event_ids` 或依日期範圍）在相同情況下會拒絕那一列，預演也一樣（#647）；依日期範圍的預演把沒有顯示拒絕的列都當成會刪除，所以這種列在真的刪除時被拒絕或失敗的話，它之後的拒絕不會顯示，只有找到那一列日期的場次才看得出來的拒絕也不會顯示。",
                        "並改指用 `delete_event` 的 span `this` 只刪那個場次；整個系列或從某一場起的部分請用行事曆 App。"],
                       in: "README_zh-TW.md")
        for readme in ["README.md", "README_zh-TW.md"] {
            let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            let text = try String(contentsOf: root.appendingPathComponent(readme), encoding: .utf8)
            XCTAssertFalse(text.contains("it also names a known defect (#549"), readme)
            XCTAssertFalse(text.contains("訊息還會點出一個已知缺陷（#549"), readme)
            XCTAssertFalse(text.contains("訊息還會說：場次本身沒有時區"), readme)
        }
    }

    func testTheChangelogSaysWhatIsRefusedAndWhatIsNot() throws {
        try assertOnce(["**BREAKING (behavior) — a span `future` delete through an edited occurrence whose `/RID=` reads two ways is refused** (#549)",
                        "A right call can now be refused (an occurrence edited while the series had a zone, whose digits are an instant).",
                        // #652 verify round 3: the #549 entry gives the two-readings condition the #550 texts give.
                        "With a zone of its own, all-day, where the two readings are one instant (as at offset 0 outside a daylight-saving change), or without `/RID=` digits, this check does not refuse the delete",
                        "Not covered: `delete_events_batch` with span `future` through such an identifier, by `event_ids` or by date range, which still makes that delete (#647).",
                        "that refusal says which occurrence (the first, or the earliest one left after the first was deleted), offers `delete_event` with span `this` for one occurrence (an undo brings it back as a one-off event) and Calendar for the series, and a batch row ends `This row deleted nothing.`",
                        "The #416 refusals that name span `future` through an edited occurrence (`seriesDeleteRoute`, the span `all` update refusal) now say where that call is refused (#549, #550), and that `delete_events_batch` with span `future` has no such guard yet, so not to use it for such a series (#647)."],
                       in: "CHANGELOG.md")
    }

    /// #652 verify round 3: the #549 entry no longer gives offset 0 alone as the condition.
    func testTheChangelogEntryOf549StatesTheTwoReadings() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let changelog = try String(contentsOf: root.appendingPathComponent("CHANGELOG.md"), encoding: .utf8)
        for gone in ["(wherever this Mac's offset from UTC is not 0 at that time)", "all-day, at offset 0, or without `/RID=` digits"] {
            XCTAssertFalse(changelog.contains(gone), gone)
        }
        // #667 (F3, pinned in verify round 1): "those digits" has an antecedent; the old wording is checked in the #549 entry only.
        try assertOnce(["has no time zone of its own and its `/RID=` digits read as two different times on this Mac (which is so wherever the wall-clock time those digits give"],
                       in: "CHANGELOG.md")
        let entry = try XCTUnwrap(DocSections.line(of: changelog, startingWith: "- **BREAKING (behavior) — a span `future` delete through an edited occurrence whose `/RID=` reads two ways is refused** (#549)"))
        XCTAssertFalse(entry.contains("its `/RID=` reads as two different times on this Mac (which"))
    }

    func testTheReleaseGateHasTheRefusalAndCellEightSaysIt() throws {
        try assertOnce(["## Release gate：沒有時區的系列經修改場次的 id 做 span `future` 刪除被拒絕（#549）",
                        "（#549 修正後的文字；修正前是「已知缺陷 #549」那一句）",
                        // #667: the offset at the time the third occurrence's digits give, not the Mac's offset now.
                        "這台 Mac 在第 3 場 `/RID=` 數字給的時刻與 UTC 的時差為 0（不在夏令時間切換時）時，兩種讀法相同，第 2 步不會被拒絕",
                        // #667: cell 8 gives offset 0 as an example of one instant.
                        "兩種讀法是同一個瞬間時（例如時差是 0、又不在夏令時間切換時）",
                        "經它的 id、span `future` 刪除：拒絕，與第 2 步同一則",
                        "只有第 3 場不在，其他 5 場不變。",
                        "`This series' first occurrence was edited on its own` 開頭",
                        "`This series' first occurrence was deleted and the earliest one left was edited on its own` 開頭",
                        // #652: cell 8's delete bullet says timed and names the readable digits.
                        "說 #549：這種系列裡，計時、本身沒有時區、`/RID=` 數字在這台 Mac 上讀成兩個不同瞬間的場次（數字給的牆上時間只出現一次、不被夏令時間切換跳過或重複，而且那時時差不是 0 時，就是如此），",
                        "那個呼叫會被拒絕（沒有那些數字時不拒絕），只刪那一場"],
                       in: ".claude/rules/mcp-binary-version-testing.md")
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let rules = try String(contentsOf: root.appendingPathComponent(".claude/rules/mcp-binary-version-testing.md"), encoding: .utf8)
        XCTAssertFalse(rules.contains("#549 修好時，這一步的預期"), "the cell no longer waits for the fix")
        // #667: the replaced wordings, each checked only where it was (verify round 1): offset 0 as a
        // definition in cell 8 (the #532 section), and the Mac's offset not tied to the occurrence's time
        // in the last line of the #549 gate (the #549 section).
        let cell8 = try XCTUnwrap(DocSections.section(of: rules, heading: "## Release gate：系列識別碼加日期指到被單獨修改過的場次（#532、#534、#535）"))
        XCTAssertFalse(cell8.contains("兩種讀法是同一個瞬間時（時差是 0"))
        let gate549 = try XCTUnwrap(DocSections.section(of: rules, heading: "## Release gate：沒有時區的系列經修改場次的 id 做 span `future` 刪除被拒絕（#549）"))
        XCTAssertFalse(gate549.contains("在時差為 0 的 Mac 上（不在夏令時間切換時）兩種讀法相同"))
        let zh = try String(contentsOf: root.appendingPathComponent("README_zh-TW.md"), encoding: .utf8)
        let zhDelete = try XCTUnwrap(DocSections.line(of: zh, startingWith: "- `delete_event` 的 span `future`："))
        XCTAssertFalse(zhDelete.contains("兩種讀法是同一個瞬間時（時差是 0"))
    }
}
