import XCTest
@testable import CheICalMCP

/// #660: every surface that describes the undo of an occurrence's own delete says where it is refused
/// (verify round 1: the start a whole number of days from the slot, no plain occurrence of the series
/// there, the batch entry keeping the members not yet undone). Each phrase occurs exactly once in its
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

    /// Verify round 2 (row 4): which surface says what. A closed table: every surface states the refusal
    /// and its conditions once; the batch-entry clause is in the surfaces that describe a batch undo (the
    /// `undo` and `delete_events_batch` descriptions, the manifest's `undo` summary, both READMEs, the
    /// CHANGELOG and the release-gate rules), not in the `delete_event` or `move_events_batch` description,
    /// which describe no batch; the withdrawn wording is absent from every surface.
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
        "(its `/RID=` is its true slot)",
        "names that start and says to look at the calendar there",
        "the text names the start, says the check cannot decide",
        "the text names that start, says the check cannot decide and to look",
        "the undo is refused instead and writes nothing, #660) and then removes the copy",
        "started a whole number of days from its original slot, and no plain occurrence",
        "紀錄裡只留下這一個成員", "場次請自己重新建立", "訊息寫出那個開始時間、說明檢查無法判斷",
        "（在同一天內移動的場次不在拒絕的條件裡）",
    ]

    // spec-example: undo-history-discard / #660 the texts say the undo is refused where the check cannot decide
    func testTheTextsSayWhereTheUndoIsRefused() throws {
        let tools = CheICalMCPServer.defineTools()
        func description(_ name: String) -> String { tools.first { $0.name == name }?.description ?? "" }
        let rule = "which keeps its original slot in its identifier (#660): when the deleted occurrence had been edited on its own, started a whole number of days from that slot at the same wall-clock time, and no plain occurrence of its series (under the recorded name, one an undo recreated from it, or one a rename of this server gave it) starts where it started, the undo is refused instead"
        let ownDelete = [rule, "An occurrence moved by whole days on its own reads the same and is refused too.",
                         "the answer names that start and the slot the identifier records, says to look at the calendar at that start before creating anything"]
        let surfaces: [Surface] = [
            Surface(label: "undo", text: description("undo"), refusal: ownDelete,
                    batchEntry: ["A batch undo that fails part-way keeps only the items not yet restored."]),
            Surface(label: "delete_event", text: description("delete_event"), refusal: ownDelete, batchEntry: []),
            Surface(label: "delete_events_batch", text: description("delete_events_batch"),
                    refusal: ["except (#660) where that occurrence had been edited on its own (a row of its own identifier beside its series' identifier), started a whole number of days from that slot at the same wall-clock time, and no plain occurrence of its series starts where it started: the check cannot tell whether it is back, so that member's undo is refused, writing nothing"],
                    batchEntry: ["the members undone before it stay undone, and the entry keeps the members not yet undone, this one included."]),
            Surface(label: "move_events_batch", text: description("move_events_batch"),
                    refusal: ["When that occurrence had been edited on its own, started a whole number of days from its original slot at the same wall-clock time, and no plain occurrence of its series starts where it started, the undo cannot tell whether it is back (#660): it is refused instead, nothing is written, the copy is not looked up, and the entry is kept; the answer names the start and the original slot."],
                    batchEntry: []),
            Surface(label: "manifest", text: try text("mcpb/manifest.json"),
                    refusal: ["except (#660) an occurrence edited on its own that started a whole number of days from that slot where no plain occurrence of the series starts"],
                    batchEntry: ["a batch undo that fails part-way keeps only the items not yet restored"]),
            Surface(label: "README.md", text: try text("README.md"),
                    refusal: ["**When the check cannot tell (#660):**",
                              "had been edited on its own, started a whole number of days from its recorded slot at the same wall-clock time, and no plain occurrence of its series (under any of those names) starts where it started, the undo is refused",
                              "the text names the start and the slot the identifier records",
                              "An occurrence moved by whole days on its own reads the same and is refused too, though its slot may truly be back",
                              "when that occurrence started a whole number of days from its original slot at the same wall-clock time and no plain occurrence of the series starts where it started, the undo is refused instead: nothing is written and the copy is not looked up, #660)",
                              "For one moved within its day whose whole series was moved afterwards, that answer may be false",
                              "One whose start another plain occurrence of the series holds (not the deleted one, but one moved there) is answered as before too"],
                    batchEntry: ["the entry keeps the members not yet undone, this one included."]),
            Surface(label: "README_zh-TW.md", text: try text("README_zh-TW.md"),
                    refusal: ["**檢查無法判斷時（#660）：**",
                              "刪掉的場次是單獨修改過的、它的開始與紀錄的時段相差整數天且時刻相同，而且系列（不論上述哪個名字）沒有一般場次在它開始的時間開始時，復原會被拒絕",
                              "訊息寫出那個開始時間與識別碼記錄的時段",
                              "若系列（或復原從它重建的系列，依 identifier 比對，#321）在原本的日曆已經佔著那個場次原本的時段",
                              "其中被搬走的場次是單獨修改過的、開始與原本的時段相差整數天且時刻相同，而系列沒有一般場次在它開始的時間開始時，undo 無法判斷它是否已回來，會拒絕、什麼都不寫，也不去找副本（#660）。",
                              "在同一天內移動、之後整個系列又被搬移的場次，照舊的回答可能是錯的",
                              "開始的時間上有系列的另一個一般場次（不是刪掉的那一場，而是被移過去的）時，也照舊回答"],
                    batchEntry: ["紀錄保留所有還沒復原的成員，包括這一個。"]),
            Surface(label: "CHANGELOG.md", text: try text("CHANGELOG.md"),
                    refusal: ["(#660, the maintainer's decision 2026-12-09; narrowed and widened in verify round 1; texts and stated limits in verify round 2, decision 2026-12-10)",
                              "its start is a whole number of days from its recorded slot at the same wall-clock time (in its zone; the host's for a record without one), and no plain occurrence of its series, under any of those names, starts where it started",
                              "the text names that start and the slot the identifier records",
                              "**Not told apart, so refused:** an occurrence moved by whole days on its own",
                              "an occurrence moved within its day on its own whose whole series was then moved by one period",
                              "a record whose start another plain occurrence of the series holds, not the deleted one"],
                    batchEntry: ["the entry keeps the members not yet undone, this one included; the batch text says the refused member failed before anything of it was written"]),
            Surface(label: "rules", text: try text(".claude/rules/mcp-binary-version-testing.md"),
                    refusal: ["**拒絕的條件**（封閉列舉，三條都成立才拒絕",
                              "它的開始與識別碼記錄的時段相差整數天、時刻相同",
                              "**每一次 `list_events`（session 或 `--cli`）都帶 `calendar_name`，只列拋棄式日曆 A 或 B**",
                              "整個系列刪除夾在中間（verify r1 的 Variant A）",
                              "已列出的限制（verify r2，維護者 2026-12-10 的決定；量測，不擋 tag）",
                              "以自己的 id 和系列一起刪掉的場次（`delete_events_batch`，`recreateDeletedEvent` 那條路）",
                              "**回報到 #660 的內容**（公開 issue）：只寫每一步的判定"],
                    batchEntry: ["紀錄保留所有還沒復原的成員，包括這一個。"]),
        ]
        XCTAssertEqual(surfaces.map(\.label), ["undo", "delete_event", "delete_events_batch", "move_events_batch", "manifest",
                                               "README.md", "README_zh-TW.md", "CHANGELOG.md", "rules"])
        for surface in surfaces {
            assertOnce(surface.refusal + surface.batchEntry, in: surface.label, surface.text)
            assertAbsent(Self.withdrawn, in: surface.label, surface.text)
        }
    }
}
