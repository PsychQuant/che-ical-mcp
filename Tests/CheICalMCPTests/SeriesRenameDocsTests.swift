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
        try assertOnce(["(or the series an undo recreated from it, also under a new identifier that this server's move or its undo, or an `update_event` calendar change of the whole series not made through the stand-in of a series whose first occurrence was deleted, gave that series, #537; an occurrence known only by its UID is not always recognized after such a change, see the CHANGELOG)"],
                       in: "README.md")
        try assertOnce(["（或復原從它重建的系列；本伺服器的搬移或搬移的復原、或以 `update_event` 替整個系列改行事曆（不含經第一場被刪系列的替身做的），讓該系列換了新的 identifier 時，也以新的 identifier 認得它，#537；只能靠 UID 認出的場次，在這類改名之後不一定認得出，見 CHANGELOG）"],
                       in: "README_zh-TW.md")
    }

    func testTheChangelogSaysWhatWasNotMeasuredAndNotCovered() throws {
        try assertOnce(["**Undoing an occurrence delete no longer writes a second event after a move renamed its series** (#537)",
                        "Those are found from the recorded series' own event identifier by event identifier only, along renames and along recreations, never through a shared UID; only names reached through at least one rename are added.",
                        "and by its external identifier only in the calendar the rename was noted in and only while the renamed series is still there and reads back with that UID",
                        "the listing asks for a refresh only after this server wrote, and that refresh runs in the background, so a series another app moved may still read as before;",
                        "(measured for a one-off event within a Google account, where both changed, #435;",
                        "and a whole-series calendar change made through the stand-in of a series whose first occurrence was deleted: neither moves a record nor notes a rename;",
                        "The check never compares fewer names than before this change, so a slot it read as held stays held.",
                        "The table keeps at most 512 distinct renames, of all series together, and drops the one noted first when another comes (a rename noted again keeps its first place, so it can be dropped although it just happened again);",
                        "a chain of renames that ran through a dropped one is cut there;",
                        "The undo of an `update_event` calendar change runs on one-off events only and notes nothing.",
                        "Not covered: `update_event` with span `future` from the first occurrence and `calendar_name`, which within a Google account renamed the whole series (#551),",
                        "Not measured: whether a whole-series move within a Google account renames the series, and the sequence on any store",
                        "a series moved to another calendar and left there, since the check lists only the occurrence's recorded calendar (#653);",
                        "whether the rename came before or after the whole-series delete and its undo, since the walk starts at the record's own event identifier and follows event identifiers only;",
                        "where the occurrence holding the slot can be told only by the new UID, since a renamed UID counts only in the calendar the rename was noted in (B). Those records find the series as before, so they can still get the second event.",
                        // #658: the premises that define the two misses, and what "moved back" means.
                        "a record that ties its occurrence to the series by the iCalendar UID alone (an occurrence edited on its own that a store gave an unrelated identifier),",
                        "and a series moved to calendar B under new identifiers and moved back to A by the undo of that move, which kept those identifiers (a move back that gives the series new identifiers notes a rename in A, and that case is covered),"],
                       in: "CHANGELOG.md")
        XCTAssertFalse(try text("CHANGELOG.md").contains("without another change"), "#658: the move back is defined by its identifiers")
    }

    /// #658: the rename requirement of the canonical spec (this change's archived delta is compared with it
    /// by `ArchivedChangesDocsTests`): the cap, the refresh as it runs and the two misses with their premises.
    func testTheSpecSaysTheCapTheRefreshAndTheTwoMisses() throws {
        try assertOnce(["it SHALL keep at most 512 distinct renames, of all series together, dropping the one noted first when another comes (a rename noted again keeps its first place; a chain of renames through a dropped one is cut there);",
                        "(the listing asks for a refresh only after this server wrote, and the refresh runs in the background, so a change another app made may not be seen yet)",
                        "a record that ties its occurrence to the series by the external identifier alone, whether the rename came before or after the whole-series delete and its undo, since the walk starts at the record's own event identifier and follows event identifiers only;",
                        "and a series moved to calendar B under new identifiers and moved back to A by the undo of that move, which kept those identifiers (a move back that gives the series new identifiers notes a rename in A, and that case is covered), where the occurrence holding the slot can be told only by the new external identifier, since that identifier counts only in B.",
                        "##### Example: A rename noted again keeps its first place"],
                       in: "openspec/specs/undo-history-discard/spec.md")
        XCTAssertFalse(try text("openspec/specs/undo-history-discard/spec.md").contains("without another change"),
                       "#658: the move back is defined by its identifiers")
    }

    func testTheReleaseGateSaysItDoesNotBlockATag() throws {
        try assertOnce(["## Release gate：搬移讓系列換了 identifier 之後，單一場次刪除的復原仍認得它（#537）",
                        "整串搬移在 Google 帳號內會不會讓系列換 identifier\n沒有量過（#435 只量過一次性事件），這串步驟在任何 store 上都沒有跑過",
                        "這一節不擋 tag：",
                        "所以\n不能只看 event identifier 推論 `main` 寫不寫。",
                        "先 `undo` 兩次，每次都以循環事件更新的訊息拒絕並\n   丟棄該筆",
                        "整串搬到另一個帳號會先被 #503/#506 拒絕（不是 #511）",
                        "改用有結束、全長約四年半的每週系列",
                        "記成「兩版都判為已佔」回報到 #537",
                        "在視窗起點之前約 120 天",
                        "（假設的情況，例如 event identifier 換了、UID 沒換；",
                        "所以外部程式（行事曆 App、同步）搬走系列之後，檢查讀到的可能是舊狀態。",
                        "所有系列合計最多 512 筆不同的改名，依第一次記下的順序淘汰",
                        // #658: the phrases round 5 added, and the stale-read variant as its own run.
                        "#435 在 Google 帳號內對一次性事件量到的是兩者都換",
                        "同一筆再記一次不會移到最後",
                        "列出 holder 時只在本 server 寫過之後才要求刷新，而且刷新在背景\n執行；查 `storedEvent` 也不刷新。",
                        "**列出 holder 的舊狀態（另做一輪）**：這一輪不接在上面的第 4 步之後，因為第 4 步會用掉第 2 步那筆紀錄。",
                        "不是這樣就停下，這一輪不算數。再做第 4 步，記下回應。判定看回應的文字，再用 `--cli` 的 `list_events`（只列 GA，",
                        "session 的 `list_events` 讀的是同一個 store，可能一樣是舊的，不能拿來判定。",
                        "下面兩種結果是從程式推的，沒有量過：",
                        "`--cli` 讀回那天 GA 有一個沒有 `is_recurring` 欄位的事件（一次性事件；",
                        "所以查 `storedEvent` 會不會讀到舊狀態，這一輪量不到，維持沒有量過。"],
                       in: ".claude/rules/mcp-binary-version-testing.md")
        XCTAssertFalse(try text(".claude/rules/mcp-binary-version-testing.md").contains("本 server 若仍把它讀成在 GA"),
                       "#658: no response shows where the server reads the series")
    }
}
