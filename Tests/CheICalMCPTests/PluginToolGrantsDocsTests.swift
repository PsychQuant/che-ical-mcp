import XCTest
@testable import CheICalMCP

/// #633: the calendar tools a skill or command of the plugin pre-approves, under the name the tool has when the
/// user registered the server and under the one it has when the plugin brings it.
final class PluginToolGrantsDocsTests: XCTestCase {
    private static let own = "mcp__che-ical-mcp__"
    private static let plugin = "mcp__plugin_che-ical-mcp_ical__"

    private static let reads = ["list_calendars", "list_events", "list_events_quick", "search_events", "check_conflicts", "find_duplicate_events",
                                "list_reminders", "search_reminders", "list_reminder_tags"]
    private static let creates = ["create_calendar", "create_event", "create_events_batch", "create_reminder", "create_reminders_batch"]
    /// Tools that change what exists and are pre-approved for plugin users too: the maintainer's decision on #597, and
    /// the updates `quota sync` applies without asking (`quota-reminders`).
    private static let changesAllowed = ["plugin/skills/archive-event/SKILL.md": ["update_event"], "plugin/skills/quota/SKILL.md": ["update_reminder"]]

    /// Every file of the plugin that lists a tool of the server: under both names, and under the user's own name only.
    private static let lists: [String: (both: [String], ownOnly: [String])] = [
        "plugin/skills/archive-event/SKILL.md": (["list_calendars", "list_events", "search_events", "create_event", "update_event", "check_conflicts", "list_reminders"], []),
        "plugin/skills/calendar-management/SKILL.md": (["list_calendars", "create_calendar", "list_events", "create_event", "list_reminders", "create_reminder", "search_events", "list_events_quick", "create_events_batch", "check_conflicts", "find_duplicate_events"], ["delete_calendar", "update_event", "delete_event", "update_reminder", "complete_reminder", "delete_reminder", "copy_event", "move_events_batch", "delete_events_batch"]),
        "plugin/skills/quota/SKILL.md": (["list_calendars", "create_calendar", "list_reminders", "search_reminders", "create_reminder", "update_reminder"], []),
        "plugin/commands/quick-event.md": (["list_calendars", "check_conflicts", "create_event", "search_events", "list_events"], []),
        "plugin/commands/remind.md": (["list_calendars", "create_reminder"], []),
        "plugin/commands/today.md": (["list_events_quick", "list_reminders"], []),
        "plugin/commands/week.md": (["list_events_quick", "list_reminders"], []),
        "plugin/skills/event-modules/SKILL.md": (["list_calendars", "list_events", "search_events"], []),
        "plugin/skills/itinerary-check/SKILL.md": (["list_calendars", "list_events", "search_events"], [])
    ]

    private func root() -> URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    }

    /// The entries of `allowed-tools` in the frontmatter of `path`.
    private func entries(_ path: String) throws -> [String] {
        let lines = try String(contentsOf: root().appendingPathComponent(path), encoding: .utf8).components(separatedBy: "\n")
        XCTAssertEqual(lines.first, "---", path)
        let front = lines.dropFirst().prefix { $0 != "---" }
        guard let start = front.firstIndex(of: "allowed-tools:") else { return [] }
        let entries = front[(start + 1)...].prefix { $0.hasPrefix("  - ") }.map { String($0.dropFirst(4)) }
        // Read as text, not as YAML: a tool of the server stands plainly on a line of its own, and nowhere else in the frontmatter.
        let named = front.filter { $0.contains("mcp__") }.count
        XCTAssertEqual(entries.filter { $0.range(of: "^mcp__[A-Za-z0-9_-]+$", options: .regularExpression) != nil }.count, named, path)
        return entries
    }

    private func files() throws -> [String] {
        let manager = FileManager.default
        let skills = try manager.contentsOfDirectory(atPath: root().appendingPathComponent("plugin/skills").path).map { "plugin/skills/\($0)/SKILL.md" }
        let commands = try manager.contentsOfDirectory(atPath: root().appendingPathComponent("plugin/commands").path).filter { $0.hasSuffix(".md") }.map { "plugin/commands/\($0)" }
        return (skills + commands).filter { manager.fileExists(atPath: root().appendingPathComponent($0).path) }
    }

    // spectra-scenario: plugin-tool-grants / A plugin user runs a skill or a command / the tools of every file
    func testEveryFileListsTheToolsUnderTheNamesTheyHave() throws {
        var seen: Set<String> = []
        for path in try files() {
            let tools = try entries(path).filter { $0.hasPrefix("mcp__") }
            guard !tools.isEmpty else { continue }
            seen.insert(path)
            let list = try XCTUnwrap(Self.lists[path], "\(path) lists tools of the server and is not in the table")
            XCTAssertEqual(tools.sorted(), (list.both.flatMap { [Self.own + $0, Self.plugin + $0] } + list.ownOnly.map { Self.own + $0 }).sorted(), path)
        }
        XCTAssertEqual(seen, Set(Self.lists.keys))
    }

    /// The table follows the rule: a read or a create under both names, any other tool asks unless it is allowed by name.
    func testTheTableFollowsTheRule() {
        let all = Set(CheICalMCPServer.defineTools().map(\.name))
        XCTAssertTrue(all.isSuperset(of: Self.reads + Self.creates))
        for (path, list) in Self.lists {
            for tool in list.both {
                XCTAssertTrue((Self.reads + Self.creates + (Self.changesAllowed[path] ?? [])).contains(tool), "\(path): \(tool)")
            }
            for tool in list.ownOnly {
                XCTAssertTrue(all.contains(tool), "\(path): \(tool) is not a tool of the server")
                XCTAssertFalse((Self.reads + Self.creates).contains(tool), "\(path): \(tool)")
            }
        }
    }
}
