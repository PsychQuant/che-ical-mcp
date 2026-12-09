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

    // spec-example: undo-history-discard / #660 the texts say the undo is refused where the check cannot decide
    func testTheTextsSayWhereTheUndoIsRefused() throws {
        let tools = CheICalMCPServer.defineTools()
        func description(_ name: String) -> String { tools.first { $0.name == name }?.description ?? "" }
        let rule = "which keeps its original slot in its identifier (#660): when the deleted occurrence had been edited on its own, started a whole number of days from that slot at the same wall-clock time, and no plain occurrence of its series (under the recorded name, one an undo recreated from it, or one a rename of this server gave it) starts where it started, the undo is refused instead"
        for name in ["undo", "delete_event"] {
            assertOnce([rule, "An occurrence moved by whole days on its own reads the same and is refused too."], in: name, description(name))
            assertAbsent(["did not start at that slot, and only the recorded series itself"], in: name, description(name))
        }
        assertOnce(["the undo cannot tell whether it is back (#660): it is refused instead, nothing is written, the copy is not looked up, and the entry is kept."],
                   in: "move_events_batch", description("move_events_batch"))
        assertOnce(["except (#660) an occurrence edited on its own that started a whole number of days from that slot where no plain occurrence of the series starts"],
                   in: "manifest", try text("mcpb/manifest.json"))

        let readme = try text("README.md")
        assertOnce(["**When the check cannot tell (#660):**",
                    "the undo is refused: nothing is written, the entry is kept, and the text names the start",
                    "An occurrence moved by whole days on its own reads the same and is refused too, though its slot may truly be back",
                    "the entry keeps the members not yet undone, this one included.",
                    "the undo is refused instead and writes nothing, #660) and then removes the copy"], in: "README.md", readme)
        assertAbsent(["the entry keeps only this member", "only this member is left in the entry",
                      "A store that recreates a series under the removed identifier is refused the same way"], in: "README.md", readme)

        let zh = try text("README_zh-TW.md")
        assertOnce(["**檢查無法判斷時（#660）：**", "紀錄保留所有還沒復原的成員，包括這一個。",
                    "undo 無法判斷它是否已回來，會拒絕、什麼都不寫，也不去找副本（#660）。"], in: "README_zh-TW.md", zh)
        assertAbsent(["紀錄裡只留下這一個成員", "場次請自己重新建立"], in: "README_zh-TW.md", zh)

        let changelog = try text("CHANGELOG.md")
        assertOnce(["(#660, the maintainer's decision 2026-12-09; narrowed and widened in verify round 1)",
                    "the entry keeps the members not yet undone, this one included; the batch text says the refused member failed before anything of it was written",
                    "**Not told apart, so refused:** an occurrence moved by whole days on its own"], in: "CHANGELOG.md", changelog)
        assertAbsent(["the entry keeps only this member"], in: "CHANGELOG.md", changelog)

        let rules = try text(".claude/rules/mcp-binary-version-testing.md")
        assertOnce(["**每一次 `list_events`（session 或 `--cli`）都帶 `calendar_name`，只列拋棄式日曆 A 或 B**",
                    "3. 整個系列刪除夾在中間（verify r1 的 Variant A）",
                    "**回報到 #660 的內容**（公開 issue）：只寫每一步的判定"], in: "rules", rules)
    }
}
