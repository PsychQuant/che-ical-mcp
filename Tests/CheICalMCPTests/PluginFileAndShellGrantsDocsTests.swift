import XCTest

/// #634: what the skills and commands of the plugin pre-approve for `Read`, `Write`, `Edit` and `Bash` is scoped to
/// what each of them reads or runs.
final class PluginFileAndShellGrantsDocsTests: XCTestCase {
    private static let pluginFiles = "Read(~/.claude/plugins/cache/*/che-ical-mcp/**)"
    private static let codeInstall = #""$HOME/bin/CheICalMCP" --print-tcc-path"#
    private static let desktopInstall = #""$HOME/Library/Application Support/Claude/Claude Extensions/local.mcpb.che-cheng.che-ical-mcp/server/CheICalMCP" --print-tcc-path"#
    private static let finder = #"Bash(bash "${CLAUDE_PLUGIN_ROOT}"/bin/find-ical-config.sh *)"#

    private static let table: [String: [String]] = [
        "plugin/skills/archive-event/SKILL.md": [pluginFiles, "Read(~/.claude/.ical/config.yaml)", finder],
        "plugin/skills/event-modules/SKILL.md": [finder],
        "plugin/skills/itinerary-check/SKILL.md": [finder, #"Bash(bash "${CLAUDE_PLUGIN_ROOT}"/bin/itinerary-changed.sh *)"#],
        "plugin/skills/quota/SKILL.md": ["Read(~/.claude/.ical/quotas.yaml)", "Bash(${CLAUDE_PLUGIN_ROOT}/bin/find-ical-config.sh *)",
                                         "Bash(${CLAUDE_PLUGIN_ROOT}/bin/quota-dates.sh *)", "Bash(${CLAUDE_PLUGIN_ROOT}/bin/quota-plan.sh *)"],
        "plugin/skills/troubleshoot-tcc/SKILL.md": [pluginFiles, "Bash(\(codeInstall))", "Bash(\(desktopInstall))"],
        "plugin/commands/check-tcc.md": ["Bash(\(codeInstall))", "Bash(\(desktopInstall))"]
    ]

    private func root() -> URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    }

    private func files() throws -> [String] {
        let manager = FileManager.default
        let skills = try manager.contentsOfDirectory(atPath: root().appendingPathComponent("plugin/skills").path).map { "plugin/skills/\($0)/SKILL.md" }
        let commands = try manager.contentsOfDirectory(atPath: root().appendingPathComponent("plugin/commands").path).filter { $0.hasSuffix(".md") }.map { "plugin/commands/\($0)" }
        return (skills + commands).filter { manager.fileExists(atPath: root().appendingPathComponent($0).path) }
    }

    /// The entries of a file's `allowed-tools` that are no tool of an MCP server. Nil when the list is not the plain
    /// form this test reads: one `allowed-tools:` line, then lines `  - <entry>` up to the next key.
    private static func entries(in text: String) -> [String]? {
        let front = Array(text.components(separatedBy: "\n").dropFirst().prefix { $0 != "---" })
        let keys = front.indices.filter { front[$0].contains("allowed-tools") }
        guard !keys.isEmpty else { return [] }
        guard keys.count == 1, front[keys[0]] == "allowed-tools:" else { return nil }
        let block = front[(keys[0] + 1)...].prefix { $0.range(of: "^[A-Za-z]", options: .regularExpression) == nil }
        guard block.allSatisfy({ $0.range(of: "^  - [A-Za-z]", options: .regularExpression) != nil }) else { return nil }
        return block.map { String($0.dropFirst(4)) }.filter { !$0.hasPrefix("mcp__") }
    }

    // spectra-scenario: plugin-file-and-shell-grants / A skill or command meets something it does not list / the file and shell entries of every file
    func testEveryFileListsItsScopedEntries() throws {
        var seen: [String: [String]] = [:]
        for path in try files() {
            let text = try String(contentsOf: root().appendingPathComponent(path), encoding: .utf8)
            XCTAssertTrue(text.hasPrefix("---\n"), path)
            let entries = try XCTUnwrap(Self.entries(in: text), "\(path) lists its tools in a form this test does not read")
            if !entries.isEmpty { seen[path] = entries.sorted() }
            for entry in entries {
                XCTAssertNotNil(entry.range(of: #"^(Read|Write|Edit|Bash)\((?!\*\)).+\)$"#, options: .regularExpression), "\(path): `\(entry)` has no scope")
            }
        }
        XCTAssertEqual(seen, Self.table.mapValues { $0.sorted() })
    }

    // spectra-scenario: plugin-file-and-shell-grants / A skill or command meets something it does not list / the bodies spell the commands as the entries do
    func testTheBodiesSpellTheCommandsAsTheEntriesDo() throws {
        for path in ["plugin/skills/troubleshoot-tcc/SKILL.md", "plugin/commands/check-tcc.md"] {
            let text = try String(contentsOf: root().appendingPathComponent(path), encoding: .utf8)
            let body = text.components(separatedBy: "\n---\n").dropFirst().joined(separator: "\n")
            let lines = body.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
            for command in [Self.codeInstall, Self.desktopInstall] {
                XCTAssertEqual(lines.filter { $0 == command }.count, 1, "\(path): \(command)")
            }
        }
    }

    /// A list written another way is reported, not skipped.
    func testAListWrittenAnotherWayIsReported() {
        for front in ["allowed-tools: Read", "allowed-tools: [Bash]", "allowed-tools: # files\n  - Read", "\"allowed-tools\":\n  - Read",
                      "allowed-tools:\n- Read", "allowed-tools:\n  - 'Read'", "allowed-tools:\n  - Read(x)\nallowed-tools:\n  - Bash"] {
            XCTAssertNil(Self.entries(in: "---\n\(front)\n---\n"), front)
        }
        XCTAssertEqual(Self.entries(in: "---\nname: x\nallowed-tools:\n  - mcp__a__b\n  - Read\nmodel: y\n---\n"), ["Read"])
        XCTAssertEqual(Self.entries(in: "---\nname: x\n---\nallowed-tools: Bash"), [])
    }
}
