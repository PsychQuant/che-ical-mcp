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

    /// #560: a record that claims the series' first slot twice is restored from the rules alone, and the delete
    /// forecasts it; the release gate is written and not yet run.
    func testTheDocumentsSayAFirstSlotClaimedTwiceRestoresFromTheRulesAlone() throws {
        try assertOnce(["**A first slot claimed twice (#560):**",
                        "but it lost the edited occurrence itself: its record points at the first slot",
                        "A dry run gives the note only for a row whose preview capture ran",
                        "whether a delete through a stand-in removes occurrences before the stand-in is not measured (#662)",
                        "weekly series and other stores follow by the same arithmetic and are not measured",
                        "Every slot the recreated rule gives comes back, which is not the calendar as it was before the delete",
                        "A delete that went through a stand-in gives the note too, decided the same way from its record; a dry run does not, because its capture does not run through a stand-in.",
                        "a slot exactly at a window end is left out and the projection goes on",
                        "What was measured, on iCloud and on the code before this change, was a daily series of ten occurrences with an end date",
                        "for a series that repeats every day that is every such end date (one any later would have given another occurrence), and for a weekly series it is those two days only.",
                        "A record read through a stand-in also keeps it when a rule of the series ends by count (an open rule beside it included)",
                        "A series recreated through a stand-in starts at its first remaining occurrence, so occurrences before that one stay deleted; the undo's answer says so."], in: "README.md")
        try assertOnce(["**第一個時段被記了兩次（#560）：**", "這個預告直接從紀錄判斷，不經上面的規則推算",
                        "因為經替代場次的刪除會不會移除替代場次之前的場次沒有量過（#662）", "這次沒有涵蓋（#665）",
                        "在系列有一條規則以次數結束時也是（旁邊另有沒有結束的規則也算）", "剛好落在視窗結束的時段不列入、推算繼續", "經替代場次（stand-in）的刪除也會給這個 note，同樣從紀錄判斷"], in: "README_zh-TW.md")
        try assertOnce(["**The undo of a whole-series delete whose record claims the series' first slot twice restores from the rules alone** (#560)",
                        "In `FloatingSeriesUndoMatrixTests` 360 cells change, listed cell by cell, all read through the series object",
                        "the matrix's checks reject the calendar it left", "or the edited occurrence starts before the series' start (#662)",
                        "a record whose plain first occurrence was deleted or edited on its own (#665)"], in: "CHANGELOG.md")
        try assertOnce(["## Release gate：整串移動一個週期之後的整個系列刪除 undo（#560）", "**尚未執行。** #560 讓",
                        "`list_events` 沒有 occurrence date", "結果與預期不同時，不歸給單一原因",
                        "不帶 `recurrence` 時 #509 預期會拒絕，這個形狀沒有試過", "**每次 `undo` 之前**",
                        "3. **每日 +24 小時、經 stand-in、以結束日結束**（沒有量過）", "5. **清理**（每次都做，前面任何一步停下也做）", "**每一步用自己的拋棄式 iCloud 日曆**", "**`undo` 被拒絕時**，這一步的最後一個動作是 `undo` 帶那筆紀錄的 `discard_id` 移除它", "**公開回報（#560 是公開 repo）只寫三樣**", "4. **每日 +24 小時、經 stand-in、以次數結束**（沒有量過）", "`whose series has a rule that ends by count`"],
                       in: ".claude/rules/mcp-binary-version-testing.md")
        try assertOnce(["#### Scenario: A plain and an edited occurrence recorded at the first slot", "One exception (#560):",
                        "#### Scenario: A record read through a stand-in with an edit before the stand-in keeps the earlier path",
                        "#### Scenario: The delete forecasts a first slot claimed twice",
                        "##### Example: the delete forecasts a first slot claimed twice", "which the record cannot tell apart from such an edit (#665)",
                        "#### Scenario: A count-ended series read through a stand-in keeps the earlier path",
                        "A record read through a stand-in SHALL meet the exception only when no rule of the series ends by count",
                        "##### Example: the rules-alone answer names a stand-in", "##### Example: a delete through a stand-in forecasts a first slot claimed twice"],
                       in: "openspec/specs/undo-history-discard/spec.md")
        try assertOnce(["including the first slot claimed twice (#560)"], in: "Sources/CheICalMCP/Server.swift")
        try assertOnce(["a record that claims the series' first slot twice can give the note with no count, decided from the record (through a stand-in too) and in a dry run only where its preview capture ran, never through a stand-in, #560",
                        "unless read through a stand-in of a series with a rule that ends by count or with the edited one starting before the series' start, #662)",
                        "if the recreated series starts at the recorded start, the undo then applies none of the recorded exceptions when it restores from the rules alone, #560."],
                       in: "mcpb/manifest.json")
    }

    /// #560 (verify r1 row 13): the new text in the `delete_event` and `undo` descriptions, which the release gate's
    /// behaviour probe reads, occurs once in each.
    func testTheDeleteAndUndoDescriptionsSayAFirstSlotClaimedTwice() {
        let declared = CheICalMCPServer.defineTools()
        let record = "such a record includes one holding a plain and an edited occurrence at the series' first slot, #560, except one read through a stand-in whose series has a rule that ends by count or whose edited occurrence starts before the series' start, which keeps the earlier path, #662"
        for name in ["delete_event", "undo"] {
            let description = declared.first { $0.name == name }?.description ?? ""
            XCTAssertEqual(description.components(separatedBy: record).count - 1, 1, name)
        }
        let delete = declared.first { $0.name == "delete_event" }?.description ?? ""
        XCTAssertEqual(delete.components(separatedBy: "the undo judges it with the recreated series' start").count - 1, 1)
        // #560 fix round 4: the release gate's behaviour probe reads this phrase, new in this round.
        XCTAssertEqual(delete.components(separatedBy: "whose series has a rule that ends by count").count - 1, 1)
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
