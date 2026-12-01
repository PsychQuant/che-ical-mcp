import XCTest

/// #591 (PR #589 verify): the #573 release gate names the call of step 3 that shows the failure (the
/// third, with another excluded date; the second repeats the first and is expected to be skipped),
/// and the first call failing outright with the rollback text. Pinned once each.
final class OccurrenceLookupGateDocsTests: XCTestCase {
    private func rules() throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(".claude/rules/mcp-binary-version-testing.md"), encoding: .utf8)
    }

    func testTheGateNamesTheThirdCallAndTheRolledBackFirstCall() throws {
        let text = try rules()
        for phrase in ["或第 3 步第三次呼叫（排除日為第三場）回 `skipped`",
                       "第二次呼叫參數相同，回 `skipped` 是預期的",
                       "第 3 步的第一次呼叫也可能整個失敗，回「excluded_occurrence_dates: no occurrence exists on <日期>. The new series was rolled back」"] {
            XCTAssertEqual(text.components(separatedBy: phrase).count - 1, 1, phrase)
        }
        XCTAssertNil(text.range(of: "或第 3 步第二次回 `skipped`"))
    }

    /// The rollback text the gate quotes is the one the server writes.
    func testTheQuotedRollbackTextIsTheServers() throws {
        let manager = try SourcePins.source("EventKit/EventKitManager.swift")
        XCTAssertEqual(manager.components(separatedBy: #""excluded_occurrence_dates: no occurrence exists on \(date). The new series was rolled back"#).count - 1, 1)
    }
}
