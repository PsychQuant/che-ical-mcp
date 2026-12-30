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

    private func manifestSummary(of tool: String) throws -> String {
        let manifest = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(try text("mcpb/manifest.json").utf8)) as? [String: Any])
        let tools = try XCTUnwrap(manifest["tools"] as? [[String: Any]])
        return try XCTUnwrap(tools.first { $0["name"] as? String == tool }?["description"] as? String, tool)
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
        "a retried undo is refused again",
        "a retried undo after the occurrence was created by hand", "is its slot come back",
        "the series not moved after that", "whose series was not moved after that", "also once the occurrence was created by hand",
        "the slot the identifier records", "is the deleted one back", "is a different occurrence",
        "This happens with no series move as well", "with no series move at all",
        "(a row of its own identifier beside its series' identifier)", "So a `delete_events_batch` of an occurrence moved on its own beside its series",
        "不要再建立", "再 undo 會再次被拒絕", "就是它的時段回來了", "單獨修改過的場次是另一場", "就是刪掉的那一場回來了",
        "系列沒有搬移也會這樣", "系列依規則回來之後",
        // Round 5: the closed 'only where' list of the batch case, the accepted cost as two worded shapes,
        // the copy imperative.
        "only where the series' recreation did not keep", "ordinarily written back", "runs occurrences' own rows first",
        "只有系列重建時沒有讓那個時段維持刪除", "通常會寫回",
        "within its day or by days", "which was then edited again", "The accepted cost, two shapes", "**The accepted cost**, two shapes",
        "原地修改過、時段由系列依規則帶回來之後又被改過的場次", "接受的代價有兩種", "接受的代價（封閉列舉，兩種）",
        "so keep it rather than creating the occurrence again", "請保留它，不要另外重建場次",
        // Round 6: the batch property that presupposed a series' member and read as covering it, and an
        // example stated without its condition.
        "Each member is decided when its turn comes", "each member is decided when its turn comes", "每個成員輪到時才判定",
        "after the series' member was undone", "the member of an occurrence moved on its own is refused where",
    ]

    private static let batchClauses = ["the entry keeps the members not yet undone", "keeps only the items not yet restored",
                                       "紀錄保留所有還沒復原的成員", "In a delete_events_batch undo, an occurrence's member",
                                       "when its turn comes", "after its series' member was undone", "is not held then", "both conditions hold",
                                       "every member it still holds", "gives up that whole entry", "the held answer as before when that slot"]

    private static func sentencesOnBatches(of text: String) -> [String] {
        text.replacingOccurrences(of: #"(?<=[.;]) "#, with: "\n", options: .regularExpression).components(separatedBy: "\n")
            .filter { $0.range(of: #"(?i)batch|\bmembers?\b"#, options: .regularExpression) != nil }
    }

    private static let batchSentences: [String: [String]] = [
        "delete_event": ["In a batch, a member refused by any of these checks refuses the whole batch before any calendar is read or anything written, restore_available included.",
                         "in a batch, the members undone before it stay restored and the answer is the partial batch undo, which carries that refusal.",
                         "if that delete fails too, the error says so and the entry (in a batch, that member) is dropped."],
        "move_events_batch": [],
    ]

    private static let openEntry = "- **The answer for an edited occurrence whose slot its series already holds no longer calls it a duplicate** (#690), since what holds the slot now does not carry the edit, and no longer says that the series was restored, since it may never have been deleted. Two corrections of #660 and #665 below: in a batch, an occurrence that had not been edited on its own gets the held answer whenever its slot is held; and of two occurrences recorded outside the checked windows that start at one instant, the one written is the first in the record's order that meets the conditions, not simply the first. The texts on the undo of deleted occurrences are corrected in several places (#690, #700, #753): among them, the bundle's `undo` text says that a series that was only moved is covered too"

    /// The released entry of #660 on the accepted cost and the batch case, as one passage.
    private static let releasedCost = "**The accepted cost**: such a record is refused also where its slot really came back and the held answer was right (this follows from the rule kept by the decision of 2026-12-10, comment 7573437633; the examples were accepted by comments 7573910288 and 7575190858); for example an occurrence moved on its own whose slot the series brought back, or an occurrence whose slot the series brought back from its rules alone and whose occurrence at that slot was then edited again. Nothing is written. In plain words, for `delete_events_batch`: an occurrence's member is decided by the same rule when its turn comes, after its series' member was undone when the batch has one; it is written back when its recorded slot is not held then, refused when that slot is held and the two conditions hold (the entry is kept with every member not yet undone, and `discard_id` gives up that whole entry), and given the held answer as before when that slot is held and an occurrence that follows the rule starts at its start. For example, with no series move the series' record normally has that occurrence's slot as deleted on its own (rows of identifiers with `/RID=` run before the series' row), so it is written back as on `main`; where the series came back from its rules alone holding that slot, the member of an occurrence moved on its own may be refused where `main` answered held (it is, unless an occurrence that follows the rule starts at its start); after a whole-series move the record may name a stale slot that the recreated series holds, and the member is refused where `main` answered held without writing."

    // spec-example: undo-history-discard / #660 the texts say the undo is refused where the check cannot decide
    func testTheTextsSayWhereTheUndoIsRefused() throws {
        let tools = CheICalMCPServer.defineTools()
        func description(_ name: String) -> String { tools.first { $0.name == name }?.description ?? "" }
        let rule = "whose identifier may still record its original slot (#660), as measured once on iCloud: when the deleted occurrence had been edited on its own and no occurrence that follows the series' rule (a plain one, under the recorded name, one an undo recreated from it, or one a rename of this server gave it) starts where it started, the undo is refused instead"
        let ownDelete = [rule,
                         "the answer names that start and the slot the record names, says the check cannot decide, says to look at both places, and says to give the entry up with discard_id before recreating the occurrence by hand.",
                         "The accepted cost: such a record is refused also where its slot really came back and the held answer was right",
                         "an occurrence moved on its own whose slot the series brought back" , "whose slot the series brought back from its rules alone and whose occurrence at that slot was then edited again"]
        let surfaces: [Surface] = [
            Surface(label: "undo", text: description("undo"), refusal: ownDelete,
                    batchEntry: ["A batch undo that fails part-way keeps only the items not yet restored.",
                                 "In a delete_events_batch undo, an occurrence's member is decided by the same rule when its turn comes, after its series' member was undone when the batch has one",
                                 "written back when its recorded slot is not held then; refused when that slot is held and both conditions hold",
                                 "discard_id gives up that whole entry", "the held answer as before when that slot is held and either an occurrence that follows the rule starts at its start or the occurrence had not been edited on its own"]),
            Surface(label: "delete_event", text: description("delete_event"), refusal: ownDelete, batchEntry: []),
            Surface(label: "delete_events_batch", text: description("delete_events_batch"),
                    refusal: ["except (#660) where that occurrence had been edited on its own and no occurrence that follows the series' rule starts where it started (also where the series was never deleted and still holds that slot): the check cannot tell whether it is back, so that member's undo is refused, writing nothing"],
                    batchEntry: ["the members undone before it stay undone, and the entry keeps the members not yet undone, this one included;",
                                 "An occurrence's member is decided by the same rule when its turn comes, after its series' member was undone when the batch has one",
                                 "written back when its recorded slot is not held then; refused as above when that slot is held and both conditions hold; the held answer as before when that slot is held and either an occurrence that follows the rule starts at its start or the occurrence had not been edited on its own",
                                 "discard_id gives up that entry with every member it still holds",
                                 "after a whole-series move the record may name a stale slot that the recreated series holds, and it is refused although its real slot stayed deleted"]),
            Surface(label: "move_events_batch", text: description("move_events_batch"),
                    refusal: ["When that occurrence had been edited on its own and no occurrence that follows the series' rule starts where it started, the undo cannot tell whether it is back (#660): it is refused instead, nothing is written, the copy is not looked up, and the entry is kept; the answer names the start and the original slot."],
                    batchEntry: []),
            Surface(label: "manifest", text: try manifestSummary(of: "undo"),
                    refusal: ["the undo of the delete of an occurrence edited on its own is refused (#660), nothing written, entry kept, when its series holds the slot its record names and no occurrence that follows the series' rule starts at its start (a move of the whole series can leave that slot stale, also when the series was never deleted)"],
                    batchEntry: ["a batch undo that fails part-way keeps only the items not yet restored"]),
            Surface(label: "README.md", text: try text("README.md"),
                    refusal: ["**When the check cannot tell (#660):**",
                              "where the deleted occurrence had been edited on its own and no occurrence that follows the series' rule (a plain one, under any of those names) starts where it started, the undo is refused",
                              "The text names the start and the slot the record names",
                              "to recreate the occurrence by hand, give the entry up with `discard_id` first, then create it",
                              "The accepted cost: such a record is refused also where its slot really came back and the earlier answer was right; for example an occurrence moved on its own whose slot the series brought back, or an occurrence whose slot the series brought back from its rules alone and whose occurrence at that slot was then edited again.",
                              "a record without an origin (written back with a note that the slot was not checked)",
                              "Not refused, answered as before: a plain occurrence of the series at the deleted one's start",
                              "or one on a store whose occurrences moved on their own carry no `/RID=`",
                              "when that occurrence was edited on its own and no occurrence that follows the series' rule starts where it started, the undo is refused instead: nothing is written and the copy is not looked up, #660)"],
                    batchEntry: ["the entry keeps the members not yet undone, this one included.",
                                 "An occurrence's member is decided by the same rule when its turn comes, after its series' member was undone when the batch has one",
                                 "it is written back when its recorded slot is not held then; refused when that slot is held and the two conditions hold",
                                 "`discard_id` then gives up the kept entry with every member it still holds", "and given the held answer as before when that slot is held and either an occurrence that follows the rule starts at its start or the occurrence had not been edited on its own",
                                 "after a whole-series move the record may name a stale slot that the recreated series holds, and the member is refused although its real slot stayed deleted"]),
            Surface(label: "README_zh-TW.md", text: try text("README_zh-TW.md"),
                    refusal: ["**檢查無法判斷時（#660）：**",
                              "刪掉的場次是單獨修改過的，而且系列（不論上述哪個名字）沒有依規則的場次（一般場次）在它開始的時間開始時，復原會被拒絕",
                              "訊息寫出那個開始時間與紀錄裡的時段",
                              "要手動重建，先用 `discard_id` 放棄這筆紀錄，再建立",
                              "接受的代價：", "時段其實已經回來、以前回答已在是對的紀錄，也會被拒絕", "被單獨移動過、時段已由系列帶回來的場次", "時段由系列依規則帶回來、而佔著那個時段的場次之後又被改過的場次", "不會被拒絕、照舊回答的：", "沒有來源資訊的紀錄",
                              "或在單獨移動的場次不帶 `/RID=` 的來源上",
                              "若系列（或復原從它重建的系列，依 identifier 比對，#321）在原本的日曆已經佔著那個場次原本的時段",
                              "其中被搬走的場次是單獨修改過的，而系列沒有依規則的場次在它開始的時間開始時，undo 無法判斷它是否已回來，會拒絕、什麼都不寫，也不去找副本（#660）。"],
                    batchEntry: ["紀錄保留所有還沒復原的成員，包括這一個。", "場次的成員輪到時才用同一條規則判定（批次裡有系列的成員時，那時它已經復原）", "紀錄的時段沒被佔著就寫回；時段被佔著而兩個條件都成立就拒絕", "時段被佔著，而它開始的時間有依規則的場次，或它不是單獨修改過的（這兩種都要時段被佔著），就照舊回答已在", "`discard_id` 會放棄保留下來的整筆紀錄，連同它還留著的每個成員",
                                 "整個系列搬移之後，紀錄可能指著已過時、由重建的系列佔著的時段，那個成員會被拒絕，雖然它真正的時段維持刪除"]),
            Surface(label: "CHANGELOG.md", text: try text("CHANGELOG.md"),
                    refusal: ["(#660, the maintainer's decision 2026-12-09; the rule narrowed and widened in verify round 1, its day-grid condition removed after verify round 3, the text simplified after verify round 4, decisions 2026-12-10)",
                              "`undo` now refuses when the record is of an occurrence edited on its own and no occurrence that follows the series' rule (a plain one, without `/RID=`), under any of those names, starts where it started",
                              "the text names that start and the slot the record names",
                              Self.releasedCost,
                              "says to give the entry up with `discard_id` before recreating the occurrence by hand",
                              "a record without an origin (written back with a note that the slot was not checked)",
                              "**Not refused (answered as before), a closed list:**"],
                    batchEntry: ["the entry keeps the members not yet undone, this one included; the batch text says the refused member failed before anything of it was written",
                                 "In plain words, for `delete_events_batch`: an occurrence's member is decided by the same rule when its turn comes, after its series' member was undone when the batch has one",
                                 "it is written back when its recorded slot is not held then, refused when that slot is held and the two conditions hold",
                                 "`discard_id` gives up that whole entry", "and given the held answer as before when that slot is held and an occurrence that follows the rule starts at its start",
                                 "in a batch, an occurrence that had not been edited on its own gets the held answer whenever its slot is held;",
                                 "may be refused where `main` answered held (it is, unless an occurrence that follows the rule starts at its start)"]),
            Surface(label: "rules", text: try text(".claude/rules/mcp-binary-version-testing.md"),
                    refusal: ["**拒絕的條件**（封閉列舉，兩條都成立才拒絕",
                              "系列（記錄的名字、復原從它重建的、或本伺服器的改名給它的）沒有依規則的場次（識別碼不帶 `/RID=` 的一般場次）在它開始的時間開始",
                              "接受的代價：", "時段其實已經回來、以前回答已在是對的紀錄，也會被拒絕", "被單獨移動過、時段已由系列帶回來的場次", "時段由系列依規則帶回來、而佔著那個時段的場次之後又被改過的場次",
                              "要手動重建，先 `discard_id` 再建立",
                              "**每一次 `list_events`（session 或 `--cli`）都帶 `calendar_name`，只列拋棄式日曆 A 或 B**",
                              "整個系列刪除夾在中間（verify r1 的 Variant A）",
                              "同一天內的移動與整個系列的搬移（verify r3，兩種順序都要拒絕）",
                              "以自己的 id 和系列一起刪掉的場次（`delete_events_batch`，`recreateDeletedEvent` 那條路）",
                              "**回報到 #660 與 #679 的內容**（公開 issue）：只寫每一步的判定"],
                    batchEntry: ["紀錄保留所有還沒復原的成員，包括這一個。", "場次的成員輪到時才用同一條規則判定（批次裡有系列的成員時，那時它已經復原）", "紀錄的時段沒被佔著就寫回；時段被佔著而兩個條件都成立就拒絕", "時段被佔著，而它開始的時間有依規則的場次，或它不是單獨修改過的（這兩種都要時段被佔著），就照舊回答已在", "`discard_id` 會放棄保留下來的整筆紀錄，連同它還留著的每個成員"]),
        ]
        XCTAssertEqual(surfaces.map(\.label), ["undo", "delete_event", "delete_events_batch", "move_events_batch", "manifest",
                                               "README.md", "README_zh-TW.md", "CHANGELOG.md", "rules"])
        // The refusal stands once in the whole manifest, and the open entry of the changelog is the one below, so neither a
        // copy under another tool nor a sentence added to the entry goes unseen.
        XCTAssertEqual(try text("mcpb/manifest.json").components(separatedBy: "is refused (#660), nothing written, entry kept").count - 1, 1)
        XCTAssertTrue(try text("CHANGELOG.md").components(separatedBy: "\n").contains(Self.openEntry))
        for surface in surfaces {
            assertOnce(surface.refusal + surface.batchEntry, in: surface.label, surface.text)
            assertAbsent(Self.withdrawn, in: surface.label, surface.text)
            // #690: the two descriptions of one occurrence say of a batch exactly this, about other checks; anything else that
            // speaks of a batch, whatever its words, is found.
            if let expected = Self.batchSentences[surface.label] {
                assertAbsent(Self.batchClauses, in: surface.label, surface.text)
                XCTAssertEqual(Self.sentencesOnBatches(of: surface.text), expected, surface.label)
                for added in ["For delete_events_batch, restore the occurrence if its recorded slot is free.", "For a batch undo, a free original time lets the occurrence be recreated.",
                              "A member whose time is free comes back."] {
                    XCTAssertEqual(Self.sentencesOnBatches(of: surface.text + " " + added).count, expected.count + 1, added)
                }
            }
        }
    }
}
