import XCTest
@testable import CheICalMCP

/// #660: every surface that describes the undo of an occurrence's own delete says that it is refused
/// where the slot check cannot decide. Each phrase occurs exactly once in its document (a `contains()`
/// pin survives a restatement that drifted).
final class StaleSlotDocsTests: XCTestCase {
    private func assertOnce(_ phrases: [String], in relative: String, file: StaticString = #filePath, line: UInt = #line) throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let text = try String(contentsOf: root.appendingPathComponent(relative), encoding: .utf8)
        for phrase in phrases {
            XCTAssertEqual(text.components(separatedBy: phrase).count - 1, 1, "\(relative): \(phrase)", file: file, line: line)
        }
    }

    // spec-example: undo-history-discard / #660 the texts say the undo is refused where the check cannot decide
    func testTheDocumentsSayTheUndoIsRefused() throws {
        try assertOnce(["**When the check cannot tell (#660):**",
                        "the undo is now refused: nothing is written, the entry is kept, and the text says the check cannot decide",
                        "A split move's copy is not looked up then.",
                        "A store that recreates a series under the removed identifier is refused the same way"], in: "README.md")
        try assertOnce(["**檢查無法判斷時（#660）：**",
                        "復原會被拒絕：什麼都不寫、保留這筆紀錄，訊息說明檢查無法判斷",
                        "這時不會去找 split 搬移留下的副本。"], in: "README_zh-TW.md")
        try assertOnce(["**BREAKING (behavior) — the undo of an edited occurrence's own delete is refused where the slot check cannot decide** (#660",
                        "All-day and floating records rest on the same comparison of the recorded start with the recorded slot and have no cell of their own."],
                       in: "CHANGELOG.md")
        try assertOnce(["## Release gate：整個系列搬移之後，單獨修改過的場次自己刪除的復原（#660）"], in: ".claude/rules/mcp-binary-version-testing.md")
    }

    func testTheUndoAndDeleteDescriptionsSayIt() {
        let phrase = "which keeps its original slot in its identifier (#660): when the deleted occurrence had been edited on its own, did not start at that slot, and only the recorded series itself (none an undo recreated from it) has an occurrence there, the undo is refused instead, writing nothing and keeping the entry"
        for name in ["undo", "delete_event"] {
            let description = CheICalMCPServer.defineTools().first { $0.name == name }?.description ?? ""
            XCTAssertEqual(description.components(separatedBy: phrase).count - 1, 1, name)
        }
    }
}
