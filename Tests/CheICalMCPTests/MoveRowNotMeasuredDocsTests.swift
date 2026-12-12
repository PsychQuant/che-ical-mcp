import XCTest

/// #666: the READMEs and the CHANGELOG say that the #532 move row of a timed series with no time zone
/// adds that the move it gives was not measured for an occurrence whose `/RID=` reads two ways, as the
/// update refusal of such a series says of the same move (#652). Each phrase occurs exactly once in
/// its document. The `move_events_batch` description is pinned in `ManifestParityTests`.
final class MoveRowNotMeasuredDocsTests: XCTestCase {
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

    func testTheReadmesSayTheMoveRowAddsTheCaveat() throws {
        try assertOnce(["and this refusal was not run there. In a timed series with no time zone, the refusal adds that this move was not measured for an occurrence whose `/RID=` reads two ways (#666), as the update refusal says of the same move. The other rows of the call go on."],
                       in: "README.md")
        try assertOnce(["這個拒絕訊息沒有在那裡跑過。沒有時區的非全天系列，訊息還會說這個搬移在 `/RID=` 讀成兩種的場次上沒有量過（#666），與更新的拒絕訊息對同一個搬移的說法一致。同一次呼叫的其他列照常執行。"],
                       in: "README_zh-TW.md")
    }

    func testTheChangelogHasTheEntry() throws {
        try assertOnce(["- **The #532 move row in a timed series with no time zone says that its move was not measured** (#666, wording only): ",
                        "now ends, before `Nothing was moved.`, with `In a timed series with no time zone, this move was not measured for an occurrence whose /RID= reads two ways.`"],
                       in: "CHANGELOG.md")
    }
}
