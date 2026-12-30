import XCTest

/// #682: the READMEs say that the move the #532 move row gives was measured in a timed series with no time zone, where
/// #666 had them say that it was not. The entry of #666 in the CHANGELOG stays as it was released. Each phrase occurs
/// exactly once in its document.
final class MoveRowMeasuredDocsTests: XCTestCase {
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

    func testTheReadmesSayTheMoveWasMeasured() throws {
        try assertOnce(["and this refusal was not run there. The move works the same in a timed series with no time zone: an occurrence edited in place, one moved to a later or an earlier day and one not edited each moved alone, at the time it had, and the other occurrences stayed (measured on iCloud between two calendars of one account, #682). The other rows of the call go on."],
                       in: "README.md")
        try assertOnce(["這個拒絕訊息沒有在那裡跑過。這個搬移在沒有時區的非全天系列上也一樣：原地修改的場次、移到較晚或較早一天的場次、沒修改過的場次，各自單獨搬走、時間不變，其他場次都留著（在 iCloud 上、同一個帳號的兩個日曆之間量過，#682）。同一次呼叫的其他列照常執行。"],
                       in: "README_zh-TW.md")
    }

    func testTheChangelogHasTheEntry() throws {
        try assertOnce(["- **The #532 move row in a timed series with no time zone says that its move was not measured** (#666, wording only): ",
                        "now ends, before `Nothing was moved.`, with `In a timed series with no time zone, this move was not measured for an occurrence whose /RID= reads two ways.`"],
                       in: "CHANGELOG.md")
    }
}
