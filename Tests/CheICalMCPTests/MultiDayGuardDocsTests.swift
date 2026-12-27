import XCTest
@testable import CheICalMCP

/// #743: where the multi-day guard is registered, and what the skill, `/quick-event` and the README say about
/// all-day events. A sentence is pinned only where it occurs once, so removing it fails a test.
final class MultiDayGuardDocsTests: XCTestCase {
    private func read(_ relative: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(relative), encoding: .utf8)
    }

    private func assertOnce(_ sentence: String, in text: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(text.components(separatedBy: sentence).count - 1, 1, sentence, file: file, line: line)
    }

    func testTheHookIsRegisteredForTheThreeToolsUnderBothServerNames() throws {
        let object = try JSONSerialization.jsonObject(with: Data(try read("plugin/hooks/hooks.json").utf8)) as? [String: Any]
        let groups = try XCTUnwrap((object?["hooks"] as? [String: Any])?["PreToolUse"] as? [[String: Any]])
        let mine = groups.filter { "\($0)".contains("multi-day-guard.sh") }
        XCTAssertEqual(mine.count, 1)
        let hook = try XCTUnwrap((mine.first?["hooks"] as? [[String: Any]])?.first)
        XCTAssertEqual(hook["command"] as? String, #""${CLAUDE_PLUGIN_ROOT}"/hooks/multi-day-guard.sh"#)
        XCTAssertLessThanOrEqual(try XCTUnwrap(hook["timeout"] as? Int), 10)
        let names = try XCTUnwrap(mine.first?["matcher"] as? String).split(separator: "|").map(String.init)
        XCTAssertEqual(Set(names), Set(["mcp__che-ical-mcp__", "mcp__plugin_che-ical-mcp_ical__"].flatMap { server in
            ["create_event", "create_events_batch", "update_event"].map { server + $0 }
        }))
    }

    func testTheScriptIsExecutableAndCallsTheOption() throws {
        let script = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("plugin/hooks/multi-day-guard.sh")
        XCTAssertTrue(FileManager.default.isExecutableFile(atPath: script.path))
        assertOnce("\"$bin\" \(MultiDayGuard.option) 2>/dev/null", in: try read("plugin/hooks/multi-day-guard.sh"))
        assertOnce(MultiDayGuard.option, in: AppVersion.helpMessage)
    }

    // spectra-scenario: multi-day-period-guard / Claude reads the skill before it creates a period / the rule in both documents
    func testTheRuleInBothDocuments() throws {
        let skill = try read("plugin/skills/calendar-management/SKILL.md")
        for sentence in [
            "for a date with a clock time (an all-day event takes dates only, see below)",
            "**A period of days without clock times is an all-day event**",
            #"create_event(title, calendar_name, all_day: true, start_time: "2026-10-26", end_time: "2026-10-31")   ← Monday 10-26 to Friday 10-30"#,
            "`end_time` is the day after the last day.",
            "(a night shift, a red-eye flight) stays timed.",
            // a refused call
            "**When the hook refuses a call** (#743, Claude Code only)",
            "Send the all-day form it gives, after checking that its dates are the days the user meant.",
            "Several separate sessions are one event for each, or a recurring event when they repeat.",
            "Only when the refusal offers it, for an event that does not cover whole days, does the same call pass when it is sent again unchanged in the same session within a day; use that when the event runs without a break and the user gave its times.",
            "Do not change the times to get past the hook.",
            // events that are already there
            "1. list_events(calendar_name, start_date, end_date)  → rows with is_all_day false that touch more than one day, whatever their length",
            "2. Show the user each row: title, start and end now, and the first and last day it would have; change nothing until the user agrees",
            "3. update_event(event_id, all_day: true, start_time: first day, end_time: day after the last day)  → one call per agreed row",
            "4. list_events(...) again → is_all_day true and the right days",
            "Leave out events that really run from one clock time to another (a night shift, a red-eye flight), and repeating events (one call changes every occurrence of a series): tell the user about those instead.",
        ] { assertOnce(sentence, in: skill) }
        XCTAssertFalse(skill.contains("Several sessions on several days are several events"), "a recurring series is one event")

        let command = try read("plugin/commands/quick-event.md")
        assertOnce("A period of days without clock times is an all-day event: `all_day: true`, date-only values, `end_time` the day after the last day", in: command)
        assertOnce("For an event with clock times, always use the local timezone (e.g., +08:00 for Taiwan); an all-day event takes dates only, with no offset and no `timezone`.", in: command)
        assertOnce(#"→ Create: all_day=true, start_time="2026-10-26", end_time="2026-10-31""#, in: command)
    }

    func testTheReadmeSaysWhatPassesAndWhatItNeeds() throws {
        let readme = try read("plugin/README.md")
        assertOnce("A period is refused every time; any other event of 24 hours or longer is refused once, and when that refusal offers it, the same call passes if it is sent again in that session within a day (when the refusal cannot be recorded, the first call passes).", in: readme)
        assertOnce("It needs a `~/bin/CheICalMCP` that knows `--check-event-input`; with an older one nothing is refused (#743)", in: readme)
    }
}
