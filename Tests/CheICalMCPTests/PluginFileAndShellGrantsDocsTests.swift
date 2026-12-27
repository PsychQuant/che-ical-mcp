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

    /// Every skill, and every command of any depth: a command in a folder below is loaded too.
    private func files() throws -> [String] {
        try ["plugin/skills", "plugin/commands"].flatMap { folder in
            try FileManager.default.subpathsOfDirectory(atPath: root().appendingPathComponent(folder).path)
                .filter { folder == "plugin/skills" ? $0.hasSuffix("/SKILL.md") : $0.hasSuffix(".md") }.map { "\(folder)/\($0)" }
        }
    }

    /// The entries of a file's `allowed-tools` for `Read`, `Write`, `Edit` and `Bash`. Read as text, not as YAML: nil
    /// when a top-level line of the frontmatter is not a plain `key:`, or the list is not lines `  - <entry>` under one
    /// plain `allowed-tools:`.
    private static func entries(in text: String) -> [String]? {
        let front = Array(text.components(separatedBy: "\n").dropFirst().prefix { $0 != "---" })
        guard front.allSatisfy({ $0.hasPrefix(" ") || $0.range(of: "^[A-Za-z-]+:( |$)", options: .regularExpression) != nil }) else { return nil }
        let keys = front.indices.filter { front[$0].contains("allowed-tools") }
        guard !keys.isEmpty else { return [] }
        guard keys.count == 1, front[keys[0]] == "allowed-tools:" else { return nil }
        let block = front[(keys[0] + 1)...].prefix { $0.hasPrefix(" ") }
        guard block.allSatisfy({ $0.range(of: "^  - [A-Za-z]", options: .regularExpression) != nil }) else { return nil }
        return block.map { String($0.dropFirst(4)) }.filter { $0.range(of: "^(Read|Write|Edit|Bash)([^A-Za-z]|$)", options: .regularExpression) != nil }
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
            let commands = try XCTUnwrap(Self.entries(in: text)).filter { $0.hasPrefix("Bash(") }.map { String($0.dropFirst(5).dropLast()) }
            XCTAssertEqual(commands.count, 2, path)
            for command in commands {
                XCTAssertEqual(lines.filter { $0 == command }.count, 1, "\(path): \(command)")
            }
        }
    }

    /// A list written another way is reported, not skipped.
    func testAListWrittenAnotherWayIsReported() {
        for front in ["allowed-tools: Read", "allowed-tools: [Bash]", "allowed-tools: # files\n  - Read", "\"allowed-tools\":\n  - Read",
                      "allowed-tools:\n- Read", "allowed-tools:\n  - 'Read'", "allowed-tools:\n  - Read(x)\nallowed-tools:\n  - Bash",
                      #""allowed\u002Dtools": ["Read"]"#, "? allowed-tools\n: [Bash]"] {
            XCTAssertNil(Self.entries(in: "---\n\(front)\n---\n"), front)
        }
        XCTAssertEqual(Self.entries(in: "---\nname: x\nallowed-tools:\n  - mcp__a__b\n  - AskUserQuestion\n  - Read\nmodel: y\n---\n"), ["Read"])
        XCTAssertEqual(Self.entries(in: "---\nname: x\n---\nallowed-tools: Bash"), [])
    }
}
