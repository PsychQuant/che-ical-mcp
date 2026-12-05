import XCTest

/// #591 (PR #582 verify round 3): the two device measurements left by that verify are rows of the
/// #544 release gate, so they are kept after the issue is closed. Each phrase is pinned once, and the
/// tests the rows cite exist.
final class ExclusionRetryGateDocsTests: XCTestCase {
    private static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    private func read(_ path: String) throws -> String {
        try String(contentsOf: Self.root.appendingPathComponent(path), encoding: .utf8)
    }

    func testTheGateCarriesTheTwoRowsLeftByTheVerify() throws {
        let text = try read(".claude/rules/mcp-binary-version-testing.md")
        for phrase in ["重做下面十三列（第 5 列已移除）",
                       "形狀 O（第 13 列，#591，沒量過）：同標題、每週一 10:00、共三場的舊系列，用 span `this` 刪掉第一場，再用 span `this` 只改第二場的 `notes`。",
                       "讀到被原地修改的第二場時，第一個時段等於請求的開始時間，會回 `skipped`，`id` 是舊系列的識別碼",
                       "形狀 D 在 +08:00 以外的主機（第 14 列，#591，沒量過）",
                       "只在 `--cli` 的 process 帶 `TZ=` 不算",
                       "14. 兩個時區各自：第 10 列的重試回 `skipped`，`id` 是系列的識別碼；第 11 列回衝突",
                       "第 13、14 列是 PR #582 verify 第三輪留下的兩項（#591），還沒做過"] {
            XCTAssertEqual(text.components(separatedBy: phrase).count - 1, 1, phrase)
        }
        XCTAssertNil(text.range(of: "重做下面十一列"))
    }

    /// The rows name the pure tests that cover the server's side of each shape.
    func testTheCitedTestsExist() throws {
        let tests = try read("Tests/CheICalMCPTests/ExclusionRetryTargetTests.swift")
        for name in ["testALaterOccurrenceEditedInPlaceIsNotChecked", "testAnAllDayFirstOccurrenceIsReadOnTheHostDay"] {
            XCTAssertEqual(tests.components(separatedBy: "func \(name)()").count - 1, 1, name)
        }
    }
}
