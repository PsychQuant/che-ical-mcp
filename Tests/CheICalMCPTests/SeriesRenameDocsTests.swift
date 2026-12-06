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
                        "the read of the recorded calendar just before the check asks for a refresh only when this server wrote since the last one, or once more when that read missed the calendar, and that refresh runs in the background, so a series another app moved may still read as before;",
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
                        "since a renamed UID counts only in the calendar the rename was noted in (B), or one whose UID alone changed, since a rename is noted only for a new event identifier (a return to A under a new event identifier through one of these writes notes a rename in A and is covered; through another app it notes nothing). Those records find the series as before, so they can still get the second event.",
                        // #658: the premises that define the two misses, and the second one named by its property.
                        "a record that ties its occurrence to the series by the iCalendar UID alone (an occurrence edited on its own that a store gave an unrelated identifier),",
                        "and a series in the occurrence's calendar A under a UID no rename noted in A, where the occurrence holding the slot can be told only by that UID: one back from calendar B under the UID a rename noted in B, by any path that keeps it (the undo of the move to B is the path read from the code; another move of this server or a move in another app that keeps it is the same),"],
                       in: "CHANGELOG.md")
        // #658 fix round 1: the earlier wordings of the move back, looked for in the #537 entry only.
        let entry = try section(of: "CHANGELOG.md", from: "- **Undoing an occurrence delete no longer writes a second event after a move renamed its series** (#537)", to: "\n")
        for old in ["without another change", "which kept those identifiers (a move back that gives the series new identifiers"] {
            XCTAssertFalse(entry.contains(old), "#658: \(old)")
        }
    }

    /// The text of `relative` from the one occurrence of `start` up to the first `end` after it (or the end).
    private func section(of relative: String, from start: String, to end: String) throws -> String {
        let body = try text(relative)
        XCTAssertEqual(body.components(separatedBy: start).count - 1, 1, "\(relative): \(start)")
        guard let lower = body.range(of: start) else { return "" }
        let rest = body[lower.upperBound...]
        return String(rest[..<(rest.range(of: end)?.lowerBound ?? rest.endIndex)])
    }

    /// #658: the rename requirement of the canonical spec (`ArchivedChangesDocsTests` compares it with the
    /// archived delta of `idd-658-fix1`): the cap, the step that asks for the refresh and the two misses with
    /// their premises.
    func testTheSpecSaysTheCapTheRefreshAndTheTwoMisses() throws {
        try assertOnce(["it SHALL keep at most 512 distinct renames, of all series together, dropping the one noted first when another comes (a rename noted again keeps its first place; a chain of renames through a dropped one is cut there);",
                        "(the read of the recorded calendar just before the check asks for a refresh only when this server wrote since the last one, or once more when that read missed the calendar; the refresh runs in the background, so a change another app made may not be seen yet)",
                        "a record that ties its occurrence to the series by the external identifier alone, whether the rename came before or after the whole-series delete and its undo, since the walk starts at the record's own event identifier and follows event identifiers only;",
                        "and a series in the occurrence's calendar A under an external identifier no rename noted in A, where the occurrence holding the slot can be told only by that external identifier: one back from calendar B under the external identifier a rename noted in B, by any path that keeps it (the undo of the move to B is the path read from the code; another move of this server or a move in another app that keeps it is the same), since that identifier counts only in B, or one whose external identifier alone changed, since a rename is noted only for a new event identifier (a return to A under a new event identifier through one of the writes above notes a rename in A and is covered; through another app it notes nothing).",
                        "##### Example: A rename noted again keeps its first place"],
                       in: "openspec/specs/undo-history-discard/spec.md")
        let requirement = try section(of: "openspec/specs/undo-history-discard/spec.md",
                                      from: "### Requirement: The occurrence slot check follows a series this server renamed", to: "\n---")
        for old in ["without another change", "which kept those identifiers (a move back that gives the series new identifiers", "(the listing asks for a refresh"] {
            XCTAssertFalse(requirement.contains(old), "#658: \(old)")
        }
    }

    /// #658 fix round 1: the superseded deltas keep the text decided then; `ArchivedChangesDocsTests`
    /// compares the canonical requirement with the latest delta only, so each is pinned by its own phrases.
    func testTheSupersededDeltasKeepTheirText() throws {
        try assertOnce(["### Requirement: The occurrence slot check follows a series this server renamed",
                        "(the listing asks for a refresh only after this server wrote, and the refresh runs in the background, so a change another app made may not be seen yet)",
                        "and a series moved to calendar B under new identifiers and moved back by the undo without another change,"],
                       in: "\(try ArchivedChangesDocsTests.archived("idd-537-series-rename-guard"))/specs/undo-history-discard/spec.md")
        try assertOnce(["### Requirement: The occurrence slot check follows a series this server renamed",
                        "and moved back to A by the undo of that move, which kept those identifiers (a move back that gives the series new identifiers notes a rename in A, and that case is covered),",
                        "##### Example: A rename noted again keeps its first place"],
                       in: "\(try ArchivedChangesDocsTests.archived("idd-658-series-rename-guard-texts"))/specs/undo-history-discard/spec.md")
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
                        // #658 fix round 1: the step that asks for the refresh, and the stale-read run: its own
                        // calendars, the flag fixed before the undo, the precondition and both results.
                        "刷新是 undo 讀記錄的行事曆時（就在檢查之前）要求的，只在本 server\n上次刷新之後寫過、或那次讀取沒找到行事曆時才要求；刷新在背景\n執行，列出 holder 與查 `storedEvent` 都不等它。",
                        "**列出 holder 的舊狀態（另做一輪，不需要 Google 帳號）**：這一輪不用 GA、GB，也不接在上面的步驟之後。",
                        "所以只量列出 holder，而且只量「undo 之前沒有要求刷新」這條路；本 server 剛寫入、undo 讀\n行事曆時才要求刷新的那條路，以及查 `storedEvent` 會不會讀到舊狀態，這一輪都量不到，維持沒有量過。",
                        "下面的結果都是從程式推的，沒有量過。",
                        "這次讀取用掉第 b 步 undo 寫入後留下的刷新要求；從這裡到第 f 步，session 只呼叫第 e、f 步寫的兩個工具。",
                        "GD 有標題 T、`is_recurring` 為 true 的事件。不是這樣就停下，這一輪不算數。",
                        "f. session：`undo`，記下回應與從第 d 步到這一步經過的時間。undo 讀 GC 時旗標已被第 c 步用掉，所以不要求刷新，列出 holder 也不要求。",
                        "- 舊狀態：第 f 步回應是「is already restored by its series, so nothing was written」，第 g 步 GC 沒有標題 T 的事件、GD 仍有標題 T、\n  `is_recurring` 為 true 的事件。GC 裡沒有別的系列，所以這個組合表示 undo 列出 GC 的 holder 時，讀到的是搬走之前的狀態；回報到 #537。",
                        "第 g 步 GC 有一個標題 T、`is_recurring`\n  不是 true 的事件（一次性事件的輸出沒有這個欄位）",
                        "這只表示列出 GC 時沒有找到對得上的 holder：和「列出時已看到\n  搬移」相符，但不是證明。",
                        "這個結果只在 #321 第 4 步在同一來源回過「already restored by its series」時解讀",
                        "寫進 #537 的只有：第 f 步回應去掉 `new ID: …` 括號的部分、標題 T、GC 與 GD 各有幾個標題 T 的事件"],
                       in: ".claude/rules/mcp-binary-version-testing.md")
        XCTAssertFalse(try text(".claude/rules/mcp-binary-version-testing.md").contains("本 server 若仍把它讀成在 GA"),
                       "#658: no response shows where the server reads the series")
    }
}
