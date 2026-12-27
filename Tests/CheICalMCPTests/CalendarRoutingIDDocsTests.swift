import XCTest

/// #605: a routing rule can name its calendar by id. The rule is text the model follows, so what it has to say is checked in the text.
final class CalendarRoutingIDDocsTests: XCTestCase {
    private func rule() throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent("plugin/rules/calendar-routing.md"), encoding: .utf8)
    }

    // spectra-scenario: calendar-routing / The rule file covers a calendar id / what the rule file says of the id
    func testTheRuleFileSaysWhatTheIDIs() throws {
        let rule = try rule()
        for sentence in ["calendar_id: \"<id>\"", "`calendar` stays required beside it"] {
            XCTAssertEqual(rule.components(separatedBy: sentence).count - 1, 1, sentence)
        }
    }

    // spectra-scenario: calendar-routing / The rule file covers a missing or doubled calendar / what the rule file says of the lookup
    func testTheRuleFileSaysHowTheCalendarIsFound() throws {
        let rule = try rule()
        for sentence in ["with `type: \"event\"`", "a reminder list is not a destination", "a rule without one is not compared by account",
                         "When the rule has a `calendar_id`, take the entry with that `id`", "or it does not match, say so and ask: do not fall back to the name",
                         "Then create the event with that `calendar_id` and, beside it, the rule's `calendar` as `calendar_name` and its `source`, when it has one, as `calendar_source`",
                         "any other error is reported as the error it is",
                         "If more than one entry is left, ask which one, and say that a `calendar_id` in the rule settles it", "**Never create a calendar for routing**"] {
            XCTAssertEqual(rule.components(separatedBy: sentence).count - 1, 1, sentence)
        }
    }
}
