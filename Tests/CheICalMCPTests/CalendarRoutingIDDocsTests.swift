import XCTest

/// #605: a routing rule can name its calendar by id. The rule is text the model follows, so its sentences are pinned.
final class CalendarRoutingIDDocsTests: XCTestCase {
    func testTheRoutingContractTakesAnID() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let rule = try String(contentsOf: root.appendingPathComponent("plugin/rules/calendar-routing.md"), encoding: .utf8)
        for sentence in ["calendar_id: \"<id>\"", "`calendar` stays required beside it",
                         "When the rule has a `calendar_id`, take the entry with that `id`",
                         "do not fall back to the name", "with `type: \"event\"`", "a rule without one is not compared by account", "If more than one entry is left, ask which one",
                         "create the event with that `calendar_id`"] {
            XCTAssertEqual(rule.components(separatedBy: sentence).count - 1, 1, sentence)
        }
    }
}
