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
                        "where the occurrence holding the slot can be told only by the new UID, since a renamed UID counts only in the calendar the rename was noted in (B). Those records find the series as before, so they can still get the second event."],
                       in: "CHANGELOG.md")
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
                        "所有系列合計最多 512 筆不同的改名，依第一次記下的順序淘汰"],
                       in: ".claude/rules/mcp-binary-version-testing.md")
    }
}
