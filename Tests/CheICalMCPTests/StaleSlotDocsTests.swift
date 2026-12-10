import XCTest
@testable import CheICalMCP

/// #660: every surface that describes the undo of an occurrence's own delete says where it is refused
/// (since the decisions of 2026-12-10: an occurrence edited on its own, no occurrence that follows the
/// series' rule at its start; the batch entry keeping the members not yet undone). Each phrase occurs exactly once in its
/// document (a `contains()` pin survives a restatement that drifted); the withdrawn wording is gone.
final class StaleSlotDocsTests: XCTestCase {
    private func text(_ relative: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(relative), encoding: .utf8)
    }

    private func assertOnce(_ phrases: [String], in label: String, _ text: String, file: StaticString = #filePath, line: UInt = #line) {
        for phrase in phrases {
            XCTAssertEqual(text.components(separatedBy: phrase).count - 1, 1, "\(label): \(phrase)", file: file, line: line)
        }
    }

    private func assertAbsent(_ phrases: [String], in label: String, _ text: String, file: StaticString = #filePath, line: UInt = #line) {
        for phrase in phrases { XCTAssertFalse(text.contains(phrase), "\(label): \(phrase)", file: file, line: line) }
    }

    /// Verify round 2 (row 4), rewritten for round 3: which surface says what. A closed table: every surface
    /// states the refusal and its two conditions once; the batch-entry clause is in the surfaces that describe
    /// a batch undo (the `undo` and `delete_events_batch` descriptions, the manifest's `undo` summary, both
    /// READMEs, the CHANGELOG and the release-gate rules) and absent from the `delete_event` and
    /// `move_events_batch` descriptions, which describe no batch undo (round 3, row 3); the withdrawn
    /// wording, condition 2's day grid and round 2's stated limits included, is absent from every surface.
    private struct Surface {
        let label: String
        let text: String
        let refusal: [String]
        let batchEntry: [String]
    }

    private static let withdrawn = [
        "did not start at that slot, and only the recorded series itself",
        "the entry keeps only this member", "only this member is left in the entry",
        "A store that recreates a series under the removed identifier is refused the same way",
        "names that start and says to look at the calendar there",
        "the text names the start, says the check cannot decide",
        "the text names that start, says the check cannot decide and to look",
        "the undo is refused instead and writes nothing, #660) and then removes the copy",
        // Round 3: condition 2 and the limits it left.
        "whole number of days", "same wall-clock time", "by whole days", "true slot unless", "stated limit",
        "keeps its original slot in its identifier",
        "紀錄裡只留下這一個成員", "場次請自己重新建立", "訊息寫出那個開始時間、說明檢查無法判斷",
        "（在同一天內移動的場次不在拒絕的條件裡）", "整數天", "時刻相同", "已列出的限制",
        // Round 4 (decision 7575190858): the case-by-case advice, the create-then-give-up order, the
        // batch statement wider than the code, the slot said to come from the identifier.
        "nothing should be created again", "is it, back", "a retried undo is refused again",
        "a retried undo after the occurrence was created by hand", "is its slot come back", "is its rule slot come back",
        "the series not moved after that", "whose series was not moved after that", "also once the occurrence was created by hand",
        "the slot the identifier records", "is the deleted one back", "is a different occurrence",
        "This happens with no series move as well", "with no series move at all",
        "(a row of its own identifier beside its series' identifier)", "So a `delete_events_batch` of an occurrence moved on its own beside its series",
        "不要再建立", "再 undo 會再次被拒絕", "就是它的時段回來了", "單獨修改過的場次是另一場", "就是刪掉的那一場回來了",
        "系列沒有搬移也會這樣", "系列依規則回來之後",
    ]

    private static let batchClauses = ["the entry keeps the members not yet undone", "keeps only the items not yet restored",
                                       "紀錄保留所有還沒復原的成員", "In a delete_events_batch undo of such an occurrence"]

    // spec-example: undo-history-discard / #660 the texts say the undo is refused where the check cannot decide
    func testTheTextsSayWhereTheUndoIsRefused() throws {
        let tools = CheICalMCPServer.defineTools()
        func description(_ name: String) -> String { tools.first { $0.name == name }?.description ?? "" }
        let rule = "whose identifier may still record its original slot (#660), as measured once on iCloud: when the deleted occurrence had been edited on its own and no occurrence that follows the series' rule (a plain one, under the recorded name, one an undo recreated from it, or one a rename of this server gave it) starts where it started, the undo is refused instead"
        let ownDelete = [rule,
                         "the answer names that start and the slot the record names, says the check cannot decide, says to look at both places, and says to give the entry up with discard_id before recreating the occurrence by hand.",
                         "The accepted cost: an occurrence moved on its own whose slot the series really brought back, and an occurrence edited in place whose slot the series brought back from its rules alone and which was then edited again, are refused too"]
        let surfaces: [Surface] = [
            Surface(label: "undo", text: description("undo"), refusal: ownDelete,
                    batchEntry: ["A batch undo that fails part-way keeps only the items not yet restored.",
                                 "In a delete_events_batch undo of such an occurrence deleted by its own identifier beside its series, the occurrence's row ran first, so the series recorded its slot as deleted and the occurrence is written back; the undo stops at that member (refused, kept in the entry, given up with discard_id) only where the series' recreation did not keep the slot deleted"]),
            Surface(label: "delete_event", text: description("delete_event"), refusal: ownDelete, batchEntry: []),
            Surface(label: "delete_events_batch", text: description("delete_events_batch"),
                    refusal: ["except (#660) where that occurrence had been edited on its own and no occurrence that follows the series' rule starts where it started (also where the series was never deleted and still holds that slot): the check cannot tell whether it is back, so that member's undo is refused, writing nothing"],
                    batchEntry: ["the members undone before it stay undone, and the entry keeps the members not yet undone, this one included.",
                                 "An occurrence deleted by its own identifier beside its series is ordinarily written back: span all runs occurrences' own rows first, so the series' row records its slot as deleted and the series' undo keeps it deleted"]),
            Surface(label: "move_events_batch", text: description("move_events_batch"),
                    refusal: ["When that occurrence had been edited on its own and no occurrence that follows the series' rule starts where it started, the undo cannot tell whether it is back (#660): it is refused instead, nothing is written, the copy is not looked up, and the entry is kept; the answer names the start and the original slot."],
                    batchEntry: []),
            Surface(label: "manifest", text: try text("mcpb/manifest.json"),
                    refusal: ["except (#660) an occurrence edited on its own where no occurrence that follows the series' rule starts at its start (a whole-series move can leave its slot stale), whose undo is refused, nothing written, entry kept"],
                    batchEntry: ["a batch undo that fails part-way keeps only the items not yet restored"]),
            Surface(label: "README.md", text: try text("README.md"),
                    refusal: ["**When the check cannot tell (#660):**",
                              "where the deleted occurrence had been edited on its own and no occurrence that follows the series' rule (a plain one, under any of those names) starts where it started, the undo is refused",
                              "The text names the start and the slot the record names",
                              "to recreate the occurrence by hand, give the entry up with `discard_id` first, then create it",
                              "The accepted cost, two shapes:",
                              "Not refused, answered as before: a plain occurrence of the series at the deleted one's start",
                              "or one on a store whose occurrences moved on their own carry no `/RID=`",
                              "when that occurrence was edited on its own and no occurrence that follows the series' rule starts where it started, the undo is refused instead: nothing is written and the copy is not looked up, #660)"],
                    batchEntry: ["the entry keeps the members not yet undone, this one included.",
                                 "An occurrence deleted by its own id beside its series is ordinarily written back"]),
            Surface(label: "README_zh-TW.md", text: try text("README_zh-TW.md"),
                    refusal: ["**檢查無法判斷時（#660）：**",
                              "刪掉的場次是單獨修改過的，而且系列（不論上述哪個名字）沒有依規則的場次（一般場次）在它開始的時間開始時，復原會被拒絕",
                              "訊息寫出那個開始時間與紀錄裡的時段",
                              "要手動重建，先用 `discard_id` 放棄這筆紀錄，再建立",
                              "接受的代價有兩種：", "不會被拒絕、照舊回答的：",
                              "或在單獨移動的場次不帶 `/RID=` 的來源上",
                              "若系列（或復原從它重建的系列，依 identifier 比對，#321）在原本的日曆已經佔著那個場次原本的時段",
                              "其中被搬走的場次是單獨修改過的，而系列沒有依規則的場次在它開始的時間開始時，undo 無法判斷它是否已回來，會拒絕、什麼都不寫，也不去找副本（#660）。"],
                    batchEntry: ["紀錄保留所有還沒復原的成員，包括這一個。", "以自己的 id 和系列一起刪掉的場次通常會寫回"]),
            Surface(label: "CHANGELOG.md", text: try text("CHANGELOG.md"),
                    refusal: ["(#660, the maintainer's decision 2026-12-09; the rule narrowed and widened in verify round 1, its day-grid condition removed after verify round 3, the text simplified after verify round 4, decisions 2026-12-10)",
                              "`undo` now refuses when the record is of an occurrence edited on its own and no occurrence that follows the series' rule (a plain one, without `/RID=`), under any of those names, starts where it started",
                              "the text names that start and the slot the record names",
                              "**The accepted cost**, two shapes",
                              "**Not refused (answered as before), a closed list:**"],
                    batchEntry: ["the entry keeps the members not yet undone, this one included; the batch text says the refused member failed before anything of it was written",
                                 "In plain words, for `delete_events_batch`: an occurrence deleted by its own identifier beside its series is ordinarily written back as before"]),
            Surface(label: "rules", text: try text(".claude/rules/mcp-binary-version-testing.md"),
                    refusal: ["**拒絕的條件**（封閉列舉，兩條都成立才拒絕",
                              "系列（記錄的名字、復原從它重建的、或本伺服器的改名給它的）沒有依規則的場次（識別碼不帶 `/RID=` 的一般場次）在它開始的時間開始",
                              "接受的代價（封閉列舉，兩種）：",
                              "要手動重建，先 `discard_id` 再建立",
                              "**每一次 `list_events`（session 或 `--cli`）都帶 `calendar_name`，只列拋棄式日曆 A 或 B**",
                              "整個系列刪除夾在中間（verify r1 的 Variant A）",
                              "同一天內的移動與整個系列的搬移（verify r3，兩種順序都要拒絕）",
                              "以自己的 id 和系列一起刪掉的場次（`delete_events_batch`，`recreateDeletedEvent` 那條路）",
                              "**回報到 #660 與 #679 的內容**（公開 issue）：只寫每一步的判定"],
                    batchEntry: ["紀錄保留所有還沒復原的成員，包括這一個。", "以自己的 id 和系列一起刪掉的場次通常會寫回"]),
        ]
        XCTAssertEqual(surfaces.map(\.label), ["undo", "delete_event", "delete_events_batch", "move_events_batch", "manifest",
                                               "README.md", "README_zh-TW.md", "CHANGELOG.md", "rules"])
        for surface in surfaces {
            assertOnce(surface.refusal + surface.batchEntry, in: surface.label, surface.text)
            assertAbsent(Self.withdrawn, in: surface.label, surface.text)
            if surface.batchEntry.isEmpty { assertAbsent(Self.batchClauses, in: surface.label, surface.text) }
        }
    }
}
