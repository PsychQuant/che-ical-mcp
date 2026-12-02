import XCTest

/// #580: the eight changes archived on 2026-12-02. For each one, every requirement of its archived delta
/// stands in the canonical spec with the same text (ADDED and MODIFIED alike), the change directory is
/// gone, the archived metadata carries no e-mail, and a task that was open stays open in the archived
/// `tasks.md` (the maintainer's decision: nothing is marked done by archiving).
final class ArchivedChangesDocsTests: XCTestCase {

    private func repoRoot() throws -> URL {
        var dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        for _ in 0..<6 {
            if FileManager.default.fileExists(atPath: dir.appendingPathComponent("Package.swift").path) { return dir }
            dir.deleteLastPathComponent()
        }
        throw XCTSkip("package root not found")
    }

    private func read(_ path: String) throws -> String {
        try String(contentsOf: try repoRoot().appendingPathComponent(path), encoding: .utf8)
    }

    private func exists(_ path: String) throws -> Bool {
        FileManager.default.fileExists(atPath: try repoRoot().appendingPathComponent(path).path)
    }

    /// (change, its capabilities, the task line that was open when it was archived; nil when none was).
    static let changes: [(name: String, capabilities: [String], openTask: String?)] = [
        ("add-conference-module", ["conference-module", "event-source-archiving"], nil),
        ("reminder-recurrence-results", ["reminder-recurrence-results"], nil),
        ("setup-window-gui", ["setup-permission-flow"], "- [~] 5.1 "),
        ("add-calendar-routing", ["calendar-routing", "event-source-archiving"], "- [ ] 5.3 "),
        ("add-conference-recommend-layer", ["conference-recommend-layer"], "- [ ] 3.2 "),
        ("add-itinerary-calendar-check", ["itinerary-calendar-check"], "- [ ] 1.2 "),
        ("add-quota-reminders", ["quota-reminders"], "- [ ] 3.2 "),
        ("separate-reminder-write-store", ["reminder-write-store"], "- [ ] 4.6 "),
    ]

    static func archived(_ change: String) -> String { "openspec/changes/archive/2026-12-02-\(change)" }

    /// Requirement blocks keyed by heading: from a `### Requirement:` line up to the next requirement,
    /// section header, `---` separator or trace comment, with surrounding blank lines trimmed.
    static func requirementBlocks(_ text: String) -> [String: String] {
        var blocks: [String: String] = [:]
        var heading: String?
        var body: [String] = []
        func close() {
            if let h = heading { blocks[h] = body.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines) }
            heading = nil
            body = []
        }
        for line in text.components(separatedBy: "\n") {
            if line.hasPrefix("### Requirement:") {
                close()
                heading = line
            } else if line.hasPrefix("## ") || line == "---" || line.hasPrefix("<!-- @trace") {
                close()
            } else if heading != nil {
                body.append(line)
            }
        }
        close()
        return blocks
    }

    func testEveryDeltaRequirementStandsInTheCanonicalSpecWithTheSameText() throws {
        for change in Self.changes {
            for capability in change.capabilities {
                let delta = Self.requirementBlocks(try read("\(Self.archived(change.name))/specs/\(capability)/spec.md"))
                let canonicalText = try read("openspec/specs/\(capability)/spec.md")
                let canonical = Self.requirementBlocks(canonicalText)
                XCTAssertFalse(delta.isEmpty, "\(change.name)/\(capability): no requirement in the delta")
                for (heading, body) in delta {
                    XCTAssertEqual(canonicalText.components(separatedBy: heading + "\n").count - 1, 1,
                                   "\(change.name)/\(capability): \(heading) must occur once in the canonical spec")
                    XCTAssertEqual(canonical[heading], body, "\(change.name)/\(capability): \(heading) differs from the delta")
                }
            }
        }
    }

    func testTheChangeDirectoriesAreGoneAndTheMetadataCarriesNoEmail() throws {
        for change in Self.changes {
            XCTAssertFalse(try exists("openspec/changes/\(change.name)"), "\(change.name) is still an active change")
            XCTAssertFalse(try read("\(Self.archived(change.name))/.openspec.yaml").contains("@"), "\(change.name): e-mail in the archived metadata")
        }
    }

    /// The plugin's rules, skills and changelog cite openspec files by path; after an archive every cited
    /// path must still exist, and the conference contract names the archived design, not a bare `design.md`.
    func testEveryOpenspecPathThePluginCitesExists() throws {
        let root = try repoRoot()
        let plugin = root.appendingPathComponent("plugin")
        guard let walker = FileManager.default.enumerator(at: plugin, includingPropertiesForKeys: nil) else {
            return XCTFail("plugin directory not readable")
        }
        let pattern = try NSRegularExpression(pattern: "openspec/[A-Za-z0-9_./-]+")
        var cited = 0
        for case let url as URL in walker where url.pathExtension == "md" {
            let text = try String(contentsOf: url, encoding: .utf8)
            for match in pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                var path = String(text[Range(match.range, in: text)!])
                while path.hasSuffix(".") { path.removeLast() }
                cited += 1
                XCTAssertTrue(try exists(path), "\(url.lastPathComponent) cites \(path), which does not exist")
            }
        }
        XCTAssertGreaterThan(cited, 0)
        XCTAssertFalse(try read("plugin/rules/modules/conference.md").contains("; `design.md`)"), "conference.md names a bare design.md")
    }

    /// PR #619 round 2: the interactive `--setup` requirement binds only builds with AppKit and SwiftUI, and
    /// the headless fallback (never built, blocks forever as coded, #621) is recorded as intent, not as a
    /// SHALL. Each phrase occurs once in the canonical spec (the delta check above keeps the archive equal).
    func testTheSetupFallbackIsNotWrittenAsRequiredBehaviour() throws {
        let spec = try read("openspec/specs/setup-permission-flow/spec.md")
        let once = [
            "On such a build the binary SHALL NOT issue the interactive requests from a bare CLI async context",
            "Until #621 is resolved this requirement states no behaviour for it",
            "in an error state, whose text has passed through control-character sanitization, until the next re-check",
            "SHALL re-read the statuses when the request returns normally.",
            "to open a System Settings privacy pane (the fallback path after a denial, where the request API no longer re-prompts); the window currently opens the Calendars pane.",
            "- **WHEN** `--setup` runs in a non-interactive session and an entity already has full access",
            "When `--setup` runs in an interactive session on a build with AppKit and SwiftUI, the foreground app SHALL present a window",
            "- **WHEN** a user runs `<binary> --setup` interactively on a build with AppKit and SwiftUI",
        ]
        for phrase in once {
            XCTAssertEqual(spec.components(separatedBy: phrase).count - 1, 1, phrase)
        }
        XCTAssertEqual(spec.components(separatedBy: "(intended outcome, not met; #621)").count - 1, 3)
        XCTAssertNil(spec.range(of: "SHALL fall back"))
        XCTAssertNil(spec.range(of: "or in the headless fallback"))
    }

    func testAnOpenTaskStaysOpenInTheArchivedTasks() throws {
        for change in Self.changes {
            guard let open = change.openTask else { continue }
            let tasks = try read("\(Self.archived(change.name))/tasks.md")
            let lines = tasks.components(separatedBy: "\n")
            let number = open.dropFirst(6)   // "5.3 " after "- [ ] " or "- [~] "
            XCTAssertEqual(lines.filter { $0.hasPrefix(open) }.count, 1, "\(change.name): \(open) must stay open")
            XCTAssertEqual(lines.filter { $0.hasPrefix("- [x] \(number)") }.count, 0, "\(change.name): task \(number) was ticked")
        }
    }
}
