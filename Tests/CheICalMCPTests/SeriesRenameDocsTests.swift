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
                        // #669: the mark is cleared when the refresh is asked for; a missed read marks the store stale and reads again.
                        "the read of the recorded calendar just before the check asks for a refresh only when a call of this server marked the store stale since a refresh was last asked for, as a write does and as some failed writes and some reads do, the mark being cleared when the refresh is asked for and not when it finishes; when that read missed the calendar, it marks the store stale and reads again, and that read asks for a refresh; the refresh runs in the background, so a series another app moved may still read as before;",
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
                        "since a renamed UID counts only in the calendar the rename was noted in (B), or one whose UID alone changed, since a rename is noted only for a new event identifier (a return to A under a new event identifier through one of these writes notes a rename in A, which is covered while that rename is still kept, not dropped at the cap, the walk from the record's own event identifier reaches it, and, at the check, the renamed series is found in A and reads back with that UID; through another app it notes nothing). Those records find the series as before, so they can still get the second event.",
                        // #658: the premises that define the two misses, and the second one named by its property.
                        "a record that ties its occurrence to the series by the iCalendar UID alone (an occurrence edited on its own that a store gave an unrelated identifier),",
                        "and a series in the occurrence's calendar A under a UID no rename noted in A, where the occurrence holding the slot can be told only by that UID: one back from calendar B under the UID a rename noted in B, by any path that keeps it (the undo of the move to B is the path read from the code; another move of this server or a move in another app that keeps it is the same),"],
                       in: "CHANGELOG.md")
        // #658 fix rounds: the earlier wordings of the move back and of the refresh, looked for in the #537
        // entry only, from its title through its last sentence.
        let entry = try section(of: "CHANGELOG.md", from: "- **Undoing an occurrence delete no longer writes a second event after a move renamed its series** (#537)",
                                to: ["Redo is not involved: no event redo writes."])
        for old in ["without another change", "which kept those identifiers (a move back that gives the series new identifiers",
                    "the listing asks for a refresh", "asks for a refresh only when this server wrote since the last one",
                    "notes a rename in A and is covered;", "asks for a refresh only when this server wrote or attempted a write",
                    "and the walk from the record's own event identifier reaches it;",
                    // #669: the earlier freshness wording.
                    "since the last refresh", "and once more when that read missed the calendar"] {
            XCTAssertFalse(entry.contains(old), "#658, #669: \(old)")
        }
    }

    /// The text of `relative` from the one occurrence of `start` up to the earliest of `ends` after it. One of
    /// `ends` must follow `start`: a marker that never matches fails here instead of widening the scope to
    /// the rest of the document unnoticed.
    private func section(of relative: String, from start: String, to ends: [String], file: StaticString = #filePath,
                         line: UInt = #line) throws -> String {
        let body = try text(relative)
        XCTAssertEqual(body.components(separatedBy: start).count - 1, 1, "\(relative): \(start)", file: file, line: line)
        guard let lower = body.range(of: start) else { return "" }
        let rest = body[lower.upperBound...]
        guard let stop = ends.compactMap({ rest.range(of: $0)?.lowerBound }).min() else {
            XCTFail("\(relative): no end marker \(ends) after \(start)", file: file, line: line)
            return ""
        }
        let slice = String(rest[..<stop])
        XCTAssertFalse(slice.isEmpty, "\(relative): empty slice after \(start)", file: file, line: line)
        return slice
    }

    /// #658: the rename requirement of the canonical spec (`ArchivedChangesDocsTests` compares it with the
    /// archived delta of the latest change that modifies it, #669's since #658's last fix round): the cap, the step that asks for the
    /// refresh and when the mark is cleared (#669), and the two misses with their premises.
    func testTheSpecSaysTheCapTheRefreshAndTheTwoMisses() throws {
        try assertOnce(["it SHALL keep at most 512 distinct renames, of all series together, dropping the one noted first when another comes (a rename noted again keeps its first place; a chain of renames through a dropped one is cut there);",
                        "(the read of the recorded calendar just before the check asks for a refresh only when a call of this server marked the store stale since a refresh was last asked for, as a write does and as some failed writes and some reads do, the mark being cleared when the refresh is asked for and not when it finishes; when that read missed the calendar, it marks the store stale and reads again, and that read asks for a refresh; the refresh runs in the background, so a change another app made may not be seen yet)",
                        "a record that ties its occurrence to the series by the external identifier alone, whether the rename came before or after the whole-series delete and its undo, since the walk starts at the record's own event identifier and follows event identifiers only;",
                        "and a series in the occurrence's calendar A under an external identifier no rename noted in A, where the occurrence holding the slot can be told only by that external identifier: one back from calendar B under the external identifier a rename noted in B, by any path that keeps it (the undo of the move to B is the path read from the code; another move of this server or a move in another app that keeps it is the same), since that identifier counts only in B, or one whose external identifier alone changed, since a rename is noted only for a new event identifier (a return to A under a new event identifier through one of the writes above notes a rename in A, which is covered while that rename is still kept, not dropped at the cap, the walk from the record's own event identifier reaches it, and, at the check, the renamed series is found in A and reads back with that external identifier; through another app it notes nothing).",
                        "##### Example: A rename noted again keeps its first place"],
                       in: "openspec/specs/undo-history-discard/spec.md")
        // The requirement block as `ArchivedChangesDocsTests` cuts it (up to the next requirement, section
        // header, separator or trace comment; this requirement is the last one, so to the end of the file).
        let spec = try text("openspec/specs/undo-history-discard/spec.md")
        let requirement = ArchivedChangesDocsTests.requirementBlocks(spec)["### Requirement: The occurrence slot check follows a series this server renamed"] ?? ""
        XCTAssertFalse(requirement.isEmpty)
        // #669: the slice runs from the requirement's first sentence to its last Example, so the negatives below
        // are checked over the whole requirement (a slice cut short by a stray header or separator fails here).
        XCTAssertTrue(requirement.hasPrefix("When one of the writes that move undo records under the requirement \"Records follow an identifier this server's calendar change gave\" gives a series a new identifier"),
                      "the rename requirement does not start with its first sentence")
        XCTAssertTrue(requirement.hasSuffix("the production store maps each renamed name through `idsForCheck(listedIn:)` with the listing calendar's identifier"),
                      "the rename requirement does not reach its last Example")
        for old in ["without another change", "which kept those identifiers (a move back that gives the series new identifiers", "(the listing asks for a refresh",
                    "asks for a refresh only when this server wrote since the last one,", "notes a rename in A and is covered;",
                    "asks for a refresh only when this server wrote or attempted a write", "and the walk from the record's own event identifier reaches it;",
                    // #669: the earlier freshness wording.
                    "since the last refresh", "and once more when that read missed the calendar"] {
            XCTAssertFalse(requirement.contains(old), "#658, #669: \(old)")
        }
    }

    /// #658 fix rounds: the superseded deltas keep the text decided then; `ArchivedChangesDocsTests`
    /// compares the canonical requirement with the latest delta only, so each is pinned by some of its own
    /// phrases (not its whole text: an edit elsewhere in a superseded delta is not caught here).
    func testTheSupersededDeltasKeepTheirText() throws {
        try assertOnce(["### Requirement: The occurrence slot check follows a series this server renamed",
                        "(the listing asks for a refresh only after this server wrote, and the refresh runs in the background, so a change another app made may not be seen yet)",
                        "and a series moved to calendar B under new identifiers and moved back by the undo without another change, where the occurrence holding the slot can be told only by the new external identifier, since that identifier counts only in B.",
                        "it SHALL keep at most 512 distinct renames, of all series together, dropping the one noted first when another comes (a rename noted again keeps its first place; a chain of renames through a dropped one is cut there);",
                        "a record that ties its occurrence to the series by the external identifier alone, whether the rename came before or after the whole-series delete and its undo, since the walk starts at the record's own event identifier and follows event identifiers only;"],
                       in: "\(try ArchivedChangesDocsTests.archived("idd-537-series-rename-guard"))/specs/undo-history-discard/spec.md")
        try assertOnce(["### Requirement: The occurrence slot check follows a series this server renamed",
                        "and moved back to A by the undo of that move, which kept those identifiers (a move back that gives the series new identifiers notes a rename in A, and that case is covered),",
                        "##### Example: A rename noted again keeps its first place"],
                       in: "\(try ArchivedChangesDocsTests.archived("idd-658-series-rename-guard-texts"))/specs/undo-history-discard/spec.md")
        try assertOnce(["### Requirement: The occurrence slot check follows a series this server renamed",
                        "(the read of the recorded calendar just before the check asks for a refresh only when this server wrote since the last one, or once more when that read missed the calendar;",
                        "(a return to A under a new event identifier through one of the writes above notes a rename in A and is covered; through another app it notes nothing)."],
                       in: "\(try ArchivedChangesDocsTests.archived("idd-658-fix1"))/specs/undo-history-discard/spec.md")
        try assertOnce(["### Requirement: The occurrence slot check follows a series this server renamed",
                        "asks for a refresh only when this server wrote or attempted a write since the last refresh, or one of its reads marked the store stale,",
                        "which is covered while that rename is still kept, not dropped at the cap, and the walk from the record's own event identifier reaches it;"],
                       in: "\(try ArchivedChangesDocsTests.archived("idd-658-fix2"))/specs/undo-history-discard/spec.md")
        // #669: the last #658 fix round's delta, superseded by #669's.
        try assertOnce(["### Requirement: The occurrence slot check follows a series this server renamed",
                        "(the read of the recorded calendar just before the check asks for a refresh only when a call of this server marked the store stale since the last refresh, as a write does and as some failed writes and some reads do, and once more when that read missed the calendar;",
                        "and, at the check, the renamed series is found in A and reads back with that external identifier; through another app it notes nothing)."],
                       in: "\(try ArchivedChangesDocsTests.archived("idd-658-fix3"))/specs/undo-history-discard/spec.md")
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
                        // #658 fix rounds: which read asks for the refresh and when, and the stale-read run: its own
                        // calendars, the flag cleared before the move, the precondition, the stops and both results.
                        "刷新通常是 undo 讀記錄的行事曆時（就在檢查之前）要求的：",
                        // #669: the mark is cleared when the refresh is asked for; a missed read marks the store stale and reads again.
                        "只在本 server 的呼叫於上次要求刷新之後把 store 標成過時時才要求（寫入會標記，有些失敗的寫入與讀取也會；這個標記在要求刷新時就清掉，不是在刷新跑完時）；",
                        "那次讀取沒找到行事曆時，先把 store 標成過時再讀一次，這次讀取就會要求刷新。刷新在背景\n執行，列出 holder 與查 `storedEvent` 都不等它。",
                        "**列出 holder 的舊狀態（另做一輪，不需要 Google 帳號）**：這一輪不用 GA、GB，也不接在上面的步驟之後。",
                        "`main` 的重建紀錄以 event identifier 對上，所以只量列出 holder；查 `storedEvent` 會不會讀到舊狀態，這一輪量不到，維持沒有量過。",
                        "這一輪在搬移之前用掉本 server 寫入留下的刷新要求（第 c 步），再看 undo 列出 holder 時讀到什麼。",
                        "第 c 步要求的刷新在背景執行，何時跑完這一輪看不到；undo 時有沒有再要求刷新，這一輪也看不到（讀行事曆沒找到時，不論標記原本如何，都會先標成過時再讀一次，那次讀取會要求刷新）。",
                        "下面的結果都是從程式推的，沒有量過。",
                        "b. session：先 `list_events`，`calendar_name` 為 GC，範圍含約五年前要刪的那一天，`fields` 同第 c 步：要讀到 T 的場次；讀不到就停下，",
                        // #669: both delete calls named by identifier and occurrence_date.
                        "要刪的那一天記為 D。再用這次讀到的 T 的系列識別碼（`list_events` 對沒被單獨修改過的場次顯示的那一個）加 `occurrence_date` D\n   呼叫 `delete_event` span `this`，刪掉 D 的場次 → 用同一個識別碼呼叫 `delete_event` span `all`：兩次都要回刪除成功，",
                        "兩次都要回刪除成功，\n   任一次失敗就停下，不呼叫 `undo`，這一輪不算數",
                        "`undo_history`：最上面要是 T 的整個系列刪除，不是就停下，不呼叫 `undo`，這一輪不算數",
                        "f. session：`undo`，在本機記下回應與從第 d 步到這一步經過的時間。",
                        "這次讀取用掉第 b 步 undo 寫入後留下的刷新要求；從這裡到第 f 步，session 只呼叫第 e、f 步寫的兩個工具。",
                        "等至少 60 秒再做第 d 步，讓這次要求的刷新有時間在搬移之前跑完（是否跑完，這一輪看不到）。",
                        "d. 使用者本人在 Mac 前做，不可用 AppleScript 或其他腳本代替：在行事曆 App 跳到 T 的第一場（約六年前）那一天，在那一場把行事曆改成 GD，",
                        // #669: step e decides when the app does not ask, and the split is marked as inferred.
                        "行事曆 App 沒有問要套用到哪些場次就改了時，在本機記下這件事，照樣做第 e 步：搬移有沒有把整個系列搬到 GD，由第 e 步的讀取決定，",
                        "從較晚的場次改，推得會把系列切成兩段（沒有量過），D 那一場就會留在 GC，第 e 步過不了。",
                        "e. `--cli`（新的 process）的 `list_events` 兩次，`calendar_name` 各為 GC、GD，範圍與 `fields` 同第 c 步：GC 沒有標題 T 的事件，\n   GD 有標題 T、`is_recurring` 為 true 的事件。不是這樣就停下，這一輪不算數。",
                        "session 的 `list_events` 讀的是同一個 store，可能一樣是舊的，不能拿來判定，所以前提與讀回都用 `--cli`。",
                        "最上面要是第 b 步那筆單一場次刪除；不是就停下，不呼叫 `undo`，這一輪不算數。",
                        "h. session：`list_events`，同第 c 步。它在 undo 之後才讀，只看得出 session 那時的 store，不改變上面的判定。",
                        "- 舊狀態：第 f 步回應的 `message` 以「Undone: the deleted occurrence of 'T' is already restored by its series, so nothing was written」開頭，",
                        "第 g 步 GC 沒有標題 T 的事件、GD 仍有標題 T、`is_recurring` 為 true 的事件。",
                        "GC 裡沒有別的系列，所以這個組合表示 undo 列出 GC 的 holder 時，讀到的是搬走之前的狀態；當時有沒有要求刷新這一輪看不到，\n  所以它不表示沒有要求。",
                        "第 h 步若仍在 GC 讀到 T 的場次，表示 session 的 store 到那時仍是舊的；讀不到則只表示那時已看到搬移。",
                        "- 一次性事件：第 f 步回應的 `message` 以「Undone: restored the deleted occurrence of 'T' as a one-off event」開頭，第 g 步 GC 有一個標題 T、",
                        "沒有 `is_recurring` 這個鍵的事件（一次性事件的輸出不帶這個鍵）",
                        "和「列出時已看到搬移」相符，但不是證明，所以這個結果只記下來，不解讀。",
                        // #669: the run's reporting rule in two closed formats, and the check before GC and GD are deleted.
                        "回報只照這一條，格式只有下面兩種，不得依性質相似類推第三種；",
                        "兩種都不貼回應原文，也不貼 `list_events` 的任何一列、identifier、來源名稱或行事曆名稱；細節記在本機，私下交給維護者；經過的時間只記在本機。",
                        "- (A) 走到第 f 步，而且第 a 到 e 步都符合預期：寫進 #537 的只有標題 T、判定的結果（舊狀態或一次性事件；第 f、g 步不合這兩種時寫「其他結果」），",
                        "以及第 f 步回應的 `message` 是上面兩種開頭中的哪一種（或「其他回應」）。",
                        "- (B) 在第 a 到 e 步中的第 X 步停下（不符預期，或該步寫的停下條件成立）：寫進 #537 的只有標題 T（T 還沒建時不寫）與「第 X 步不符預期」。",
                        "第 f 步之前停下的一輪沒有回應可以歸類。",
                        // #669 verify round 1: fresh calendars per run, and the clean-up decided by `require_empty` over the
                        // whole calendar; the list read only finds T's ids and has no `truncated` key when complete.
                        "a. 用 `--cli` 的 `create_calendar` 在預設來源建兩個拋棄式日曆 GC、GD，名稱都含 `#537`，而且每一輪用沒用過的名稱（例如加上當天日期與序號）。",
                        "`{\"action\": \"skipped\", \"reason\": \"duplicate\", …}` 和那個日曆的 id，這時停下，這一輪不算數。",
                        "結束時收拾第 a 步回 `created` 的日曆（這一輪停在哪一步都照做；回 `skipped` 的同名日曆不是這一輪建的，不碰）：",
                        "回應沒有 `truncated` 這個鍵（只有列被截掉時才帶 `truncated: true`，這時 `event_count` 大於 `events` 的列數）。有這個鍵時停下，不刪，記在本機，私下交給維護者。",
                        "3. 用 `--cli` 對每一個這樣的日曆呼叫一次 `delete_calendar`，`id` 是第 a 步的 `created` 回應給的那一個，帶 `require_empty: true`：它在現在前後約 200 年內找事件，空的日曆（找不到任何事件）通過並被刪掉。",
                        "require_empty is set and it holds at least」開頭，表示裡面還有事件；",
                        "`require_empty` 再刪，記在本機，私下交給維護者；這個日曆照留下的處理，見本節最後一段。",
                        // #669 verify round 2: step 3 matches the `--cli` answer's `message`, and says what to do on any other error.
                        "被拒絕時（回應的 `message` 以「Refusing to delete the calendar:",
                        "以及回應是其他錯誤時\n   （`--cli` 的錯誤回應是 `{\"error\":true,\"message\":\"…\"}`，`message` 是別的文字，例如沒有權限的說明）或沒有回應時，都不要再刪，也不要拿掉",
                        // #669: what the main sequence may put into the public issue (verify round 1: both builds, the
                        // true/false observations, and refusals by check, not by message).
                        "搬移或搬回被拒絕時，記下訊息（寫進 #537 的只照本節最後一段），這一步不算數。",
                        "結果記在 #537：每個形狀只寫標題、判定的結果（用 #537 的 binary 與 #537 之前的 binary 在第 4 步各寫了幾個事件、「兩版都判為已佔」，或「這一形狀不算數」）、\n兩版第 4 步的回應各是不是「already restored by its series」，以及第 3、5、6 步記下的 `id_changed`（true 或 false）與第 3、6 步搬回的回應有沒有 `(new ID: …)`（有或沒有）；\n這些是真假值與計數，不是 identifier。第 3、5、6 步記下的拒絕訊息不貼原文，只寫是哪一步、哪一個形狀，以及是哪一個檢查拒絕的（它的 issue 號，例如 #503、#506、#511）。",
                        "`list_events` 的列、identifier、來源名稱與行事曆名稱都不寫進 #537，細節記在本機。",
                        "結束後照〈裝置檢查的拋棄式日曆與清單〉一節刪掉與查核（GA、GB 與另一個帳號的那個由使用者刪）。GC、GD 只照「列出 holder 的舊狀態」那一輪的收尾規則刪，"],
                       in: ".claude/rules/mcp-binary-version-testing.md")
        let gate = try section(of: ".claude/rules/mcp-binary-version-testing.md",
                               from: "## Release gate：搬移讓系列換了 identifier 之後，單一場次刪除的復原仍認得它（#537）",
                               to: ["那裡留下的日曆不再刪，查核時照那一節屬於 (a)。"])
        for old in ["本 server 若仍把它讀成在 GA", "列出 holder 時只在本 server 寫過之後才要求刷新", "「undo 之前沒有要求刷新」",
                    "所以不要求刷新，列出 holder 也不要求", "其他回應或讀回記下來回報到 #537", "做在第 a 步記下的同一個來源",
                    "本 server 上次刷新之後寫過或試著寫過",
                    // #669: the replaced freshness wording, step b, step d, the results and the reporting rule.
                    "於上次刷新之後", "不論如何再要求一次", "不論旗標都會再要求一次",
                    "再 `delete_event` span `this` 刪掉約五年前的一個場次", "從較晚的場次改會把系列切成兩段",
                    "第 f 步回應以「", "回報只照這一條：", "結束後依 id 刪掉 GC、GD。",
                    // #669 verify round 1: the replaced clean-up check, step d's stop and the redaction rule.
                    "回應的 `truncated` 要是 false", "範圍從 T 的第一場那一天到當天，", "只有標題 T 的事件時，依 id 刪掉",
                    "行事曆 App 沒有問要套用到哪些場次就改了時，停下", "先拿掉其中的 identifier", "記下訊息回報到 #537",
                    // #669 verify round 2: step 3's refusal read as the start of the whole answer.
                    "被拒絕時（回應以「Refusing"] {
            XCTAssertFalse(gate.contains(old), "#658, #669: \(old)")
        }
    }
}
