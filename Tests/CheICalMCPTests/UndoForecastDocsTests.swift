import Foundation
import XCTest
@testable import CheICalMCP

/// #539, #541: the documents say how every undo reads an occurrence edited while its series had no time zone
/// (as an instant, `main`'s), what a whole-series delete forecasts, and what `clear_timezone` leaves. Each
/// phrase occurs exactly once in its document (a `contains()` pin survives a restatement that drifted, the
/// repo's docs-pin rule). PR #558 fix round 5 removed rulings F and J, so no document describes them (this file
/// was `SlotReadingsDocsTests`, named after the type that went with them).
final class UndoForecastDocsTests: XCTestCase {
    private func repoFile(_ relative: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(relative), encoding: .utf8)
    }

    private func assertOnce(_ phrases: [String], in relative: String, file: StaticString = #filePath, line: UInt = #line) throws {
        let text = try repoFile(relative)
        for phrase in phrases {
            XCTAssertEqual(text.components(separatedBy: phrase).count - 1, 1, "\(relative): \(phrase)", file: file, line: line)
        }
    }

    private func assertNone(_ phrases: [String], in relative: String, file: StaticString = #filePath, line: UInt = #line) throws {
        let text = try repoFile(relative)
        for phrase in phrases {
            XCTAssertFalse(text.contains(phrase), "\(relative): \(phrase)", file: file, line: line)
        }
    }

    /// The claims of the rulings fix round 5 removed (F's refusal, J's reading of the series' zone), and of the
    /// forecast's old wording (Q9), in every document that held them.
    private let retired = ["since this server cannot tell which reading is the slot",
                           "only an occurrence not edited on its own is at the time the same digits name",
                           "read on the series (through the part of the occurrence's identifier before `/RID=`",
                           "never worse than `main`", "seldom matches", "its edits lost",
                           "every occurrence edited on its own comes back without its edit"]

    func testTheReadmesSayHowTheUndoReadsAnOccurrenceEditedWithoutATimeZone() throws {
        try assertOnce(["**A series with no time zone (#539, not fixed):**",
                        "The whole-series delete undo and the #321 slot check in the undo of an occurrence delete or a split move's source read timed RIDs as instants and all-day RIDs by local day, as before #539.",
                        "**These are `main`'s own; #539 stays open for them.**",
                        "PR #558 changed these undos in five rounds, and each verify round found a shape in which its version did worse than before, so they are as they were;"], in: "README.md")
        try assertOnce(["**沒有時區的系列（#539，沒有修好）：**",
                        "非全天場次的 RID 讀成時刻，全天場次依本地日期讀取。",
                        "**這些是 `main` 本身的行為；#539 保持 open 給它們。**",
                        "PR #558 前後五輪改過這些 undo，"], in: "README_zh-TW.md")
        try assertNone(retired + ["a matrix test shows that leaving", "its slot is removed with the occurrence",
                                  "the undo is refused, nothing is written and the entry is kept, since"], in: "README.md")
        try assertNone(["分不出哪一種讀法才是那個場次", "它的場次連同場次本身被移除"], in: "README_zh-TW.md")
    }

    func testTheReadmesSayWhatClearTimezoneLeaves() throws {
        try assertOnce(["clears the event's zone (#541)", "Floating calendar times express local wall-clock time",
                        "It reads a timed RID as an instant and an all-day RID by its local day.",
                        "A stale slot can also differ at UTC after a move."], in: "README.md")
        try assertOnce(["會清除事件的時區（#541）", "浮動的日曆時間表示當地鐘面時間",
                        "#503 拒絕了那次整個系列的時區寫入",
                        "系列移動後留下的舊時段在 UTC 也可能對不上。"], in: "README_zh-TW.md")
        try assertOnce(["The nonzero offset affects the timed RID’s wall-clock-as-instant reading",
                        "An all-day RID is read by its local day.",
                        "A stale RID after a series move can be off-slot even at UTC."], in: "CHANGELOG.md")
    }

    func testTheReleaseGateListsTheCellsAndWhatWasNotMeasured() throws {
        try assertOnce(["## Release gate：整個系列刪除的預告（#539）", "**#539 維持開啟。**",
                        "1. **E1**：", "2. **E2**：", "3. **E3**：", "4. **E4**（對照）：", "5. **B1**：", "6. **B2**：",
                        "7. **E5**（對照）：", "每格只啟動該 binary 的一個獨立 stdio 程序",
                        "確認第 3 場自己的 id 與篩選列出的 id 相同", "**Verify-fix (round 7)**",
                        "複查只查詢本次建立的拋棄式行事曆名稱",
                        "依 ID 刪除本次建立的日曆",
                        "版本打 tag 前的結果記在 #539",
                        "E3 的 UTC 結果由固定時差的單元測試檢查",
                        "15,696 格中有 2,324 格兩邊都未執行 undo"], in: ".claude/rules/mcp-binary-version-testing.md")
        try assertNone(["19ab96dd", "11:02:47 與 11:03:52"], in: ".claude/rules/mcp-binary-version-testing.md")
    }

    /// #560 (strategy W, the maintainer's decision of 2026-12-08): the colliding record is written back as a one-off with
    /// its edit, under the premise checks of its start, or the undo is refused; the delete says which; the release gate is
    /// written and not yet run.
    func testTheDocumentsSayTheCollidingRecordIsWrittenBackOrRefused() throws {
        try assertOnce(["**An edited occurrence recorded at the first slot (#560):**",
                        "Now, the undo writes that occurrence back as every other edited occurrence comes back: as a separate one-off event at its start, with its edit, no longer part of the series",
                        "The count of occurrences deleted on their own leaves out one of those slots, as the slot the edited occurrence is taken to have left.",
                        "the undo checks the start instead: it must lie inside the windows, and, for a record read through a stand-in, within a second of one of the slots the record does not account for",
                        "an occurrence recorded outside the windows is written back only when its recorded slot is at least one second earlier than the series' first slot (the start of the recreated series), that first slot is inside the windows, the record was not read through a stand-in and is applied (it matches the recreated series), and it starts at a slot which the record leaves unaccounted for and no other recorded occurrence has taken (#665); any other is left to the rule.",
                        "The same record can also come from a second occurrence edited, not deleted, whose stale `/RID=` fell before the windows (#665)",
                        "That is when no slot is unaccounted for (the occurrence's own slot cannot be among them), when the edited occurrence starts outside the windows",
                        "Followed, at any interval unless stated: a daily rule with no weekdays or days of the month; a weekly rule with no days of the month on the first occurrence's weekday alone, or on several weekdays that include it at an interval of 1;",
                        "a monthly rule on a day after the 28th (also one with no days given whose first occurrence is on the 29th to 31st)",
                        "(whether a delete through a stand-in removes occurrences before it is not measured, #662)",
                        "In a `delete_events_batch` undo such a member refuses the whole batch before any calendar is read or any of its events restored, `restore_available` included",
                        "`undo_history` lists such an entry as one whose undo will be refused",
                        "lacks a recorded slot, leaves no slot unaccounted for or fails the checks of the edited occurrence's start against its own slots, the recreated series is deleted again",
                        "the note is still listed under `rules_alone_on_undo`, a name from #539",
                        "That is the trade-off: in the refused cases the earlier undo wrote something, and in some of them the calendar as before",
                        "The decision is checked once more after the write, against the recreated series",
                        "A dry run gives the note only for a row whose preview capture ran",
                        "weekly series and other stores follow by the same arithmetic and are not measured",
                        "a slot exactly at a window end is left out and the projection goes on",
                        "for a series that repeats every day that is every such end date (one any later would have given another occurrence), and for a weekly series it is those two days only."], in: "README.md")
        try assertNone(["**A first slot claimed twice (#560):**", "Every slot the recreated rule gives comes back, which is not the calendar as it was before the delete",
                        "a weekly rule with weekdays and a monthly rule with days of the month are followed", "the one it starts at, or else the only one",
                        "only that record yields", "comes back as a plain occurrence at its own slot"], in: "README.md")
        // Strategy W: no yield wording is left on any surface that says what the undo does now.
        for document in ["README.md", "CHANGELOG.md", "mcpb/manifest.json"] {
            try assertNone(["only that record yields", "only it yields", "as a plain occurrence at its own slot", "back plain at its own slot",
                            "restores it plain", "a default pending the maintainer's confirmation", "the branch's earlier version",
                            "idd/560-yield-02d48bcb", "the measurement is #673", "#662, #673", "it is one of them, and all are removed",
                            "whichever it was"], in: document)
        }
        try assertNone(["這筆紀錄讓步", "以沒改過的場次回到自己的時段", "維護者確認前的預設", "這個分支先前的版本", "（#662、#673）",
                        "它是其中之一，而這些時段都會移除"], in: "README_zh-TW.md")
        try assertOnce(["**記在第一個時段的單獨修改場次（#560）：**", "現在，undo 把那個場次照其他改過的場次一樣寫回",
                        "單獨刪除的場次數會扣掉其中一個時段，當作那個場次離開的時段", "無法照原樣還原時拒絕：什麼都不寫、紀錄保留", "沒有量過（#662）",
                        "整批在讀任何日曆、還原任何事件之前就被拒絕", "紀錄裡只有那個場次的開始時間，沒有它離開的時段，所以 undo 改查開始時間", "會處理的（除了註明的以外，間隔不限）：沒有星期幾或日期的每日規則", "也包括沒給日期、第一場在 29 到 31 日的每月規則", "沒有涵蓋（#665）；記在視窗外的場次，只有在它記錄的時段比系列第一個時段（重建的系列開始的時間）至少早一秒、那個第一個時段在視窗內、紀錄不是經替代場次讀到的、也確實套用（與重建的系列相符），而且它開始於紀錄沒有說明、也沒有被另一筆記錄的場次取用的時段時才會寫回（#665）；其他的留給規則。", "剛好落在視窗結束的時段不列入、推算繼續"], in: "README_zh-TW.md")
        try assertOnce(["**The undo of a whole-series delete whose record has an edited occurrence at the series' first slot brings that occurrence back, or is refused** (#560)",
                        "In `FloatingSeriesUndoMatrixTests` 600 cells collide, listed cell by cell with their decision",
                        "leaves out one slot among them, as the slot the edited occurrence is taken to have left; the answer says so",
                        "a record whose plain first occurrence was deleted or edited on its own (#665)",
                        "360 are written back (all read through the series object; the calendar after the undo is the calendar before the delete in every one",
                        "now says that the series was recreated from its first remaining occurrence"], in: "CHANGELOG.md")
        try assertOnce(["## Release gate：整串移動一個週期之後的整個系列刪除 undo（#560）", "**尚未執行。** #560（策略 W，維護者 2026-12-08 的決定）",
                        "`list_events` 沒有 occurrence date", "結果與預期不同時，不歸給單一原因",
                        "不帶 `recurrence` 時 #509 預期會拒絕，這個形狀沒有試過",
                        "3. **每日 +24 小時、經 stand-in、以結束日結束**（沒有量過）", "5. **清理**（每次都做，前面任何一步停下也做）", "**每一步用自己的拋棄式 iCloud 日曆**",
                        "**`undo` 被拒絕時**，這一步的最後一個動作是 `undo` 帶那筆紀錄的 `discard_id` 移除它", "**公開回報（#560 是公開 repo）只寫三樣**",
                        "4. **每日 +24 小時、經 stand-in、以次數結束**（沒有量過）", "`the edited occurrence comes back as a separate one-off event at its start, with its edit`",
                        "其他日曆的名稱、ID 與帳號不顯示、不記下", "逐筆比對每一筆的 `(start_date, title)` 與 `--cli` 的讀回相同", "**量測期間沒有別的寫入者**",
                        "**每次 `undo` 或 `discard_id` 之前**，緊接著（中間不做別的呼叫）", "1b. **同第 1 步，另有一個場次被單獨刪除**（沒有量過）", "再用 `--cli` 的 `delete_calendar` 依 ID 刪掉每一步的拋棄式日曆"],
                       in: ".claude/rules/mcp-binary-version-testing.md")
        try assertOnce(["#### Scenario: A plain and an edited occurrence recorded at the first slot", "One exception (#560, decided 2026-12-07; strategy W, the maintainer's decision of 2026-12-08):",
                        "Known limits, stated as conditions on the record, read from the code (the restore counts the unaccounted slots less one; a kept slot is never among them",
                        "(5) where the edited occurrence at the first slot starts outside the windows",
                        "#### Scenario: A colliding record that cannot be restored as it stands is refused",
                        "#### Scenario: A colliding record read through a stand-in with an edit before the stand-in is refused",
                        "#### Scenario: A count-ended series read through a stand-in is refused",
                        "#### Scenario: The delete forecasts what the undo does with a collision",
                        "#### Scenario: A colliding record the recreated series does not match (#560)",
                        "The advance note and the undo's answer of one record SHALL agree on every route.",
                        "which the record cannot tell apart from such an edit (#665)", "##### Example: the rules-alone answer names a stand-in"],
                       in: "openspec/specs/undo-history-discard/spec.md")
        try assertNone(["SHALL count as not matching the recreated series: the undo SHALL apply none of the recorded exceptions",
                        "the slot not identified", "path (a), or any other record", "idd/560-yield-02d48bcb", "a default pending the maintainer's confirmation",
                        "where the occurrence's own delete leaves a second slot missing it is refused",
                        "#### Scenario: The delete forecasts a first slot claimed twice"], in: "openspec/specs/undo-history-discard/spec.md")
        try assertOnce(["including the note on an edited occurrence recorded at the series' first slot (#560)",
                        "the #560 note is decided from the record as the undo decides it"], in: "Sources/CheICalMCP/Server.swift")
        try assertOnce(["it also gives a note with no count saying what the undo will do, decided from the record before anything is written",
                        "saying whether the undo writes that occurrence back as a one-off with its edit or is refused",
                        "a record holding a plain and an edited occurrence at the series' first slot brings that edited occurrence back as a separate one-off event at its start, with its edit"],
                       in: "mcpb/manifest.json")
    }

    /// #560: the new text in the `delete_event` and `undo` descriptions, which the release gate's behaviour probe reads,
    /// occurs once in each.
    /// Verify r8 rows 1 and 3, r9 rows 1-3, r10 rows 1-4: the known limits are stated once on each surface as conditions on
    /// the record (their causes as examples), with what #673 would lift and what it would not (#665), and with the answer
    /// described as giving the count and saying it can be off; the withdrawn wording is gone from every surface that held
    /// it.
    func testTheKnownLimitsOfThePremiseChecksAreStated() throws {
        let english = ["Known limits, stated as conditions on the record, read from the code and not measured.",
                       "(a) the count is one too low for each recorded edited occurrence, the written-back one included, whose own slot is not a slot of the recreated series inside the windows (for example an edit moved it across a window's edge",
                       "one too high for each further edited occurrence recorded at a slot that another record names and no plain occurrence holds",
                       "one too high for each edited occurrence whose own slot is inside the windows but which the record leaves out (one moved more than a year outside them, which the capture never lists; one whose stale `/RID=` lies outside them is recorded apart and written back at its start with its edit only when it starts inside them at a slot the record leaves unaccounted for, #665)",
                       "so what this change adds is the count it gives for that occurrence",
                       "(b) such an occurrence whose own slot the recreated series has outside the windows comes back beside a plain occurrence at that slot that was not there before the delete",
                       "(c) the checks refuse even where nothing falls under (a) or (b)",
                       // Verify r11 (the maintainer's decision): one statement of cause and one pointer, no forecast.
                       "These limits exist because the record holds each edited occurrence's start, not the slot it left; recording that slot is tracked in #673.",
                       "The answer gives the count and says it can be off by one or more"]
        // #690: the README lists the conditions once and points to them; the released changelog entry stays as it was.
        let released = "only when it starts inside them at a slot the record leaves unaccounted for, #665)"
        try assertOnce(english.map { $0.replacingOccurrences(of: released, with: "only under the conditions listed further below, #665)") }, in: "README.md")
        try assertOnce(["and where all the conditions listed further below hold (the case of one that was only retitled) the undo writes it back"], in: "README.md")
        try assertOnce(["會另外記下，只在後面列出的條件都成立時寫回，#665）", "後面列出的條件都成立時（只改過標題的情況），undo 在它開始的時間把它寫回"], in: "README_zh-TW.md")
        try assertOnce(english, in: "CHANGELOG.md")
        try assertOnce(["已知限制，寫成可以對照紀錄檢查的條件", "(a) 每有一個記錄下來的改過場次（寫回的那個也算）", "(c) 即使沒有任何場次落在 (a) 或 (b)，檢查仍會拒絕",
                        "每多一筆改過場次記錄在另一筆紀錄也記的、而且沒有沒改過場次佔著的時段上",
                        "這些限制來自紀錄只有每個改過場次的開始時間，沒有它離開的時段；記錄那個時段的工作由 #673 追蹤。", "回答會給出計數，並說它可能差一個或更多"], in: "README_zh-TW.md")
        try assertOnce(["Known limits, stated as conditions on the record, read from the code (the restore counts the unaccounted slots less one; a kept slot is never among them, and a slot two records name counts once) and not measured",
                        "(c) the checks of (5) refuse even where nothing falls under (a) or (b)",
                        "These limits exist because the record holds each edited occurrence's start, not the slot it left; recording that slot is tracked in #673.",
                        "The answer names no direction for the written-back occurrence and lists no cases"],
                       in: "openspec/specs/undo-history-discard/spec.md")
        try assertOnce(["Known limits: the undo's count of occurrences deleted on their own",
                        "these limits exist because the record holds each edited occurrence's start, not the slot it left; recording that slot is tracked in #673;",
                        "the undo's answer gives the count and says it can be off, #560.",
                        "(known limits of that check are in this package's long description, #673)"], in: "mcpb/manifest.json")
        try assertOnce(["已知限制寫成可以對照紀錄檢查的條件", "這些限制來自紀錄只有每個改過場次的開始時間，沒有它離開的時段；記錄那個時段的工作由 #673 追蹤。",
                        "只看這一步需要的最上面那筆，其他紀錄的說明（可能是使用者真實行事曆的標題）不讀進紀錄、不抄下、不回報"],
                       in: ".claude/rules/mcp-binary-version-testing.md")
        let declared = CheICalMCPServer.defineTools()
        for name in ["delete_event", "undo"] {
            let description = declared.first { $0.name == name }?.description ?? ""
            for phrase in ["so these are known limits, stated as conditions on the record: (a) that count is one too low for each recorded edited occurrence, the written-back one included",
                           "one too high for each further one recorded at a slot that another record names and no plain occurrence holds",
                           "These limits exist because the record holds each edited occurrence's start, not the slot it left; recording that slot is tracked in #673.",
                           // Verify r11 row 2: the #665 occurrence is listed and left out of the record.
                           "but which was left out of the record (one moved more than a year outside it, which is never listed; one whose stale /RID= lies outside the window is recorded apart and written back at its start with its edit only when it starts inside the window at a slot the record leaves unaccounted for, #665)",
                           "The answer gives that count and says it can be off by one or more",
                           // Verify r9 row 5: the batch sentence follows the refusals made before writing, and the
                           // refusal after the write says what a batch does with it.
                           "In a batch, a member refused by any of these checks refuses the whole batch before any calendar is read or anything written, restore_available included. Otherwise the edited occurrence comes back",
                           "in a batch, the members undone before it stay restored and the answer is the partial batch undo, which carries that refusal."] {
                XCTAssertEqual(description.components(separatedBy: phrase).count - 1, 1, "\(name): \(phrase)")
            }
            XCTAssertFalse(description.contains("In a batch, such a member refuses the whole batch"), name)
        }
        // The withdrawn wording (verify r8, r9, r10): a list of shapes in place of the conditions, a #673 that lifts
        // everything, the answer said not to state the count, a promise of the whole calendar where nothing is under (a).
        let withdrawn = ["a second stale record that names", "two shapes are refused where a write-back would have been right",
                         "two shapes the checks refuse where a write-back would have been right", "two refused shapes would have come back right",
                         "Also not told apart", "the slot it had left is not counted as deleted on its own", "另一筆舊紀錄指向", "另外分不出的",
                         "經 stand-in 的一串舊紀錄、以及被修改到比第一場早一天以上的場次", "(c) 有兩種形狀被拒絕",
                         "provided that slot is one of them", "provided it is one of them",
                         "the earlier undo restored the calendar as before in 90 of the stand-in cells", "在它拒絕的替代場次格中有 90 格",
                         "does not state the count as fact", "does not state that count as fact", "不把計數當成事實陳述", "不把這個數目當成事實陳述",
                         "each would be lifted by recording", "#673 would lift them", "each lifted once each occurrence's own slot",
                         "Where nothing falls under (a), every one of those slots is removed", "Where nothing falls under (a), the calendar",
                         "沒有任何場次落在 (a) 時", "another record already names", "另一筆紀錄已記的時段",
                         "as the slot it is taken to have left; the record holds its start", "would lift all of these but the #665 term",
                         "it would not lift the term for an occurrence the record leaves out (#665)", "不在紀錄裡的場次那一項（#665）解除不了"]
        for document in ["README.md", "README_zh-TW.md", "CHANGELOG.md", "openspec/specs/undo-history-discard/spec.md", "mcpb/manifest.json",
                         ".claude/rules/mcp-binary-version-testing.md", "Sources/CheICalMCP/Server.swift", "Sources/CheICalMCP/EventKit/DeleteUndo.swift"] {
            try assertNone(withdrawn, in: document)
        }
        // Verify r10 row 7: CollisionYield.swift's own withdrawn header wording (rounds 8 and 9), which it did hold.
        try assertNone(["a second stale record naming C's own slot", "Not told apart", "Known limits (verify r8; #673 would lift them",
                        "rest on one premise", "Where nothing falls under (a)", "the compiler holds that condition"],
                       in: "Sources/CheICalMCP/EventKit/CollisionYield.swift")
        // Verify r11 (the maintainer's decision, rows 1-3, 5, 8): the forecast of what #673 would or would not lift, and the
        // round-10 answer wordings, per document, each phrase one that document held at 119dc8ca.
        let forecast: [(document: String, phrases: [String])] = [
            ("README.md", ["would let the undo", "would not lift", "beside the written-back one"]),
            ("CHANGELOG.md", ["would let the undo", "would not lift", "beside the written-back one"]),
            ("README_zh-TW.md", ["解除不了"]),
            (".claude/rules/mcp-binary-version-testing.md", ["解除不了"]),
            ("openspec/specs/undo-history-discard/spec.md", ["would let the capture", "to be lifted by #673", "would not lift", "there beside it", "one of them can come back beside"]),
            ("mcpb/manifest.json", ["would let the undo", "would not by itself"]),
            ("Sources/CheICalMCP/Server.swift", ["would let the undo", "would not lift", "was not listed (for example one whose stale", "beside the written-back one"]),
            ("Sources/CheICalMCP/EventKit/CollisionYield.swift", ["would let the capture", "would not lift"]),
            ("Sources/CheICalMCP/EventKit/DeleteUndo.swift", ["there beside it", "one of them can come back beside"]),
            ("Tests/CheICalMCPTests/ZonedSeriesUndoOnMainTests.swift", ["is the way out", "The answer does not state the count as fact"]),
        ]
        for (document, phrases) in forecast {
            try assertNone(phrases, in: document)
        }
    }

    func testTheDeleteAndUndoDescriptionsSayTheCollidingRecordIsWrittenBackOrRefused() {
        let declared = CheICalMCPServer.defineTools()
        let record = "the edited occurrence comes back as a separate one-off event at its start, with its edit, no longer part of the series, as every other edited occurrence does"
        for name in ["delete_event", "undo"] {
            let description = declared.first { $0.name == name }?.description ?? ""
            XCTAssertEqual(description.components(separatedBy: record).count - 1, 1, name)
            XCTAssertEqual(description.components(separatedBy: "the undo is refused with nothing written and the entry kept, and discard_id gives it up").count - 1, 1, name)
        }
        let delete = declared.first { $0.name == "delete_event" }?.description ?? ""
        XCTAssertEqual(delete.components(separatedBy: "saying what the undo will do (#560)").count - 1, 1)
    }

    func testTheDocumentsSayWhenTheDeleteForecastsTheRulesAlone() throws {
        try assertOnce(["**The forecast at the delete (#539):**", "the same recurrence time zone at undo",
                        "an offset change or an ambiguous window or rule-end boundary",
                        "The store may list different slots at undo.", "more than 20,000 expanded slots",
                        "A delete without the note can still come back from its rules alone.",
                        "returned date-range rows that inherit its answer", "16 extra store listings per call",
                        "**Verify-fix (round 7)**"], in: "README.md")
        try assertOnce(["**刪除時的預告（#539）：**", "時差變動，或視窗及規則截止日的邊界無法判定",
                        "儲存服務實際列出的時段可能不同",
                        "即使沒有預告，undo 仍可能只依規則重建系列。",
                        "同系列已有成功前列", "16 次額外的儲存服務列舉", "**Verify-fix (round 7)**"], in: "README_zh-TW.md")
        try assertOnce(["timed RIDs as instants, all-day RIDs by local day",
                        "A delete without the note can still come back from its rules alone.",
                        "The 2,324 failed resolutions run neither undo.", "For the other 13,372 cells",
                        "**Verify-fix (round 7)**", "**#539 is not fixed:**",
                        "the #539 plan’s step 4, mutant 10 and device cells MB and R1",
                        "the #539 plan’s step 5 and mutant 11"], in: "CHANGELOG.md")
        try assertNone(retired, in: "CHANGELOG.md")
        try assertNone(retired, in: "README.md")
        try assertOnce(["An edited occurrence's recorded slot is read as an instant, and a whole-series delete forecasts its undo",
                        "as an instant; an all-day one as its local day", "A delete without the note can still come back from its rules alone.",
                        "both edits are captured using the slots as recorded", "after a successful earlier row of the same series",
                        "16 additional store listings per call", "The store may list different slots at undo.",
                        "its captured edit has a slot absent from the eligible model"],
                       in: "openspec/specs/undo-history-discard/spec.md")
    }
}
