import XCTest

/// #580: the changes listed in `changes`, each found by its name under `openspec/changes/archive` (the
/// archive date is not fixed). For each one, every requirement of its archived delta stands in the
/// canonical spec with the same text (ADDED and MODIFIED alike), the change directory is gone, the
/// archived metadata carries no e-mail, and a task that was open stays open in the archived `tasks.md`
/// (the maintainer's decision: nothing is marked done by archiving). Later changes in the list modify
/// requirements of earlier ones (#621 / #622 two of `setup-window-gui`; #625 one more of it and one of
/// #621's; #658 and its fix rounds the series-rename requirement of #537, then of each earlier #658 change;
/// #674 the grant-and-data requirement of #597, and its fix rounds the snapshot requirement of #674):
/// each such requirement is compared with the latest delta that modifies it (`supersededLater`).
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
        // #621 / #622: archived after `setup-window-gui` and modifies two of its requirements.
        ("idd-621-setup-window-fallback-and-texts", ["setup-permission-flow"], nil),
        // #625: archived after both and modifies the two `--setup` requirements that quote the opening lines.
        ("idd-625-noninteractive-lines", ["setup-permission-flow"], nil),
        // #658: modifies #537's requirement (the move back, an Example for a rename noted again); its fix
        // rounds modify it again (the read that asks for the refresh and when, the move-back item by its
        // property and when a noted return is covered).
        ("idd-537-series-rename-guard", ["undo-history-discard"], nil),
        ("idd-658-series-rename-guard-texts", ["undo-history-discard"], nil),
        ("idd-658-fix1", ["undo-history-discard"], nil),
        ("idd-658-fix2", ["undo-history-discard"], nil),
        ("idd-658-fix3", ["undo-history-discard"], nil),
        // #674: modifies #597's requirement (a sixth config key, the files of a source snapshot as data).
        ("idd-597-archive-event-grants", ["event-source-archiving"], nil),
        ("idd-674-source-snapshots", ["event-source-archiving"], "- [ ] 2.1 "),
        // #674 verify round 1: modifies the snapshot requirement of idd-674-source-snapshots.
        ("idd-674-fix1", ["event-source-archiving"], nil),
        // #674 second run: modifies the snapshot requirement again (write order, raw per reading).
        ("idd-674-fix2", ["event-source-archiving"], nil),
        ("idd-674-fix3", ["event-source-archiving"], nil),
        ("idd-674-fix4", ["event-source-archiving"], nil),
        ("idd-674-fix5", ["event-source-archiving"], nil),
    ]

    /// The requirements of an archived change that a later change in `changes` modifies. The archive
    /// keeps the text that was decided then; the canonical spec is compared with the later delta.
    static let supersededLater: [String: Set<String>] = [
        "setup-window-gui": [
            "### Requirement: Interactive --setup presents TCC dialogs from a foreground app context",
            "### Requirement: The window grants access directly and surfaces the authorization target binary",
            "### Requirement: Non-interactive --setup reports status without blocking on a dialog",
        ],
        "idd-621-setup-window-fallback-and-texts": [
            "### Requirement: Interactive --setup presents TCC dialogs from a foreground app context",
        ],
        "idd-537-series-rename-guard": [
            "### Requirement: The occurrence slot check follows a series this server renamed",
        ],
        "idd-658-series-rename-guard-texts": [
            "### Requirement: The occurrence slot check follows a series this server renamed",
        ],
        "idd-658-fix1": [
            "### Requirement: The occurrence slot check follows a series this server renamed",
        ],
        "idd-658-fix2": [
            "### Requirement: The occurrence slot check follows a series this server renamed",
        ],
        "idd-597-archive-event-grants": [
            "### Requirement: The skill pre-approves no unscoped shell or file write, and treats what it reads as data",
        ],
        "idd-674-source-snapshots": [
            "### Requirement: The archived source is kept as a snapshot in the project folder",
        ],
        "idd-674-fix1": [
            "### Requirement: The archived source is kept as a snapshot in the project folder",
        ],
        "idd-674-fix2": [
            "### Requirement: The archived source is kept as a snapshot in the project folder",
        ],
        "idd-674-fix3": [
            "### Requirement: The archived source is kept as a snapshot in the project folder",
        ],
        "idd-674-fix4": [
            "### Requirement: The archived source is kept as a snapshot in the project folder",
        ],
    ]

    /// The archive directory of `change`: exactly one `openspec/changes/archive/<YYYY-MM-DD>-<change>`
    /// (the date is the day it was archived, which the list does not fix).
    static func archived(_ change: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let names = try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("openspec/changes/archive").path)
        let matches = names.filter { name in
            name.count == 11 + change.count && name.hasSuffix("-\(change)")
                && name.prefix(10).range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil
        }
        guard matches.count == 1 else {
            throw NSError(domain: "ArchivedChangesDocsTests", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "\(change): \(matches.count) archive directories"])
        }
        return "openspec/changes/archive/\(matches[0])"
    }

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

    /// Every requirement of every archived delta stands in the canonical spec with the same text, unless
    /// a later change in `changes` modifies it; then the later delta is the one compared (#621). Which
    /// requirements a later change supersedes is pinned, so a dropped requirement cannot pass as one.
    func testEveryDeltaRequirementStandsInTheCanonicalSpecWithTheSameText() throws {
        var superseded: [String: Set<String>] = [:]
        for (index, change) in Self.changes.enumerated() {
            for capability in change.capabilities {
                let delta = Self.requirementBlocks(try read("\(try Self.archived(change.name))/specs/\(capability)/spec.md"))
                let canonicalText = try read("openspec/specs/\(capability)/spec.md")
                let canonical = Self.requirementBlocks(canonicalText)
                XCTAssertFalse(delta.isEmpty, "\(change.name)/\(capability): no requirement in the delta")
                let later = try Self.changes[(index + 1)...].filter { $0.capabilities.contains(capability) }.map { later in
                    Set(Self.requirementBlocks(try read("\(try Self.archived(later.name))/specs/\(capability)/spec.md")).keys)
                }.reduce(into: Set<String>()) { $0.formUnion($1) }
                for (heading, body) in delta {
                    XCTAssertEqual(canonicalText.components(separatedBy: heading + "\n").count - 1, 1,
                                   "\(change.name)/\(capability): \(heading) must occur once in the canonical spec")
                    if later.contains(heading) {
                        superseded[change.name, default: []].insert(heading)
                        continue
                    }
                    XCTAssertEqual(canonical[heading], body, "\(change.name)/\(capability): \(heading) differs from the delta")
                }
            }
        }
        XCTAssertEqual(superseded, Self.supersededLater, "the requirements a later archived change modifies")
    }

    func testTheChangeDirectoriesAreGoneAndTheMetadataCarriesNoEmail() throws {
        for change in Self.changes {
            XCTAssertFalse(try exists("openspec/changes/\(change.name)"), "\(change.name) is still an active change")
            XCTAssertFalse(try read("\(try Self.archived(change.name))/.openspec.yaml").contains("@"), "\(change.name): e-mail in the archived metadata")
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

    /// PR #619 round 2, rewritten for #621 / #622: the interactive `--setup` requirement binds builds with
    /// AppKit and SwiftUI, and states that a build without them does not compile; the headless fallback
    /// (never built, blocked forever as coded) and its three "intended outcome" scenarios are gone. The
    /// settings control is per row. Each phrase occurs once in the canonical spec (the delta check above
    /// keeps the latest archived delta equal).
    func testTheSetupFallbackIsNotWrittenAsRequiredBehaviour() throws {
        let spec = try read("openspec/specs/setup-permission-flow/spec.md")
        let once = [
            "On such a build the binary SHALL NOT issue the interactive requests from a bare CLI async context",
            "on a build without them the source SHALL NOT compile, because the setup window's entry point is a compile-time error there",
            "#### Scenario: A build without AppKit or SwiftUI does not compile",
            "#### Scenario: The interactive run's opening lines describe the window",
            "in an error state, whose text has passed through control-character sanitization, until the next re-check",
            "SHALL re-read the statuses when the request returns normally.",
            "the window SHALL provide in that entity's row a control that opens that entity's own System Settings privacy pane",
            "#### Scenario: A denied entity's row opens its own settings pane",
            "- **WHEN** `--setup` runs in a non-interactive session and an entity already has full access",
            "When `--setup` runs in an interactive session on a build with AppKit and SwiftUI, the foreground app SHALL present a window",
            "- **WHEN** a user runs `<binary> --setup` interactively on a build with AppKit and SwiftUI",
        ]
        for phrase in once {
            XCTAssertEqual(spec.components(separatedBy: phrase).count - 1, 1, phrase)
        }
        XCTAssertNil(spec.range(of: "intended outcome"))
        XCTAssertNil(spec.range(of: "headless fallback"))
        XCTAssertNil(spec.range(of: "Until #621 is resolved"))
        XCTAssertNil(spec.range(of: "the window currently opens the Calendars pane"))
        XCTAssertNil(spec.range(of: "SHALL fall back"))
        XCTAssertNil(spec.range(of: "or in the headless fallback"))
    }

    func testAnOpenTaskStaysOpenInTheArchivedTasks() throws {
        for change in Self.changes {
            guard let open = change.openTask else { continue }
            let tasks = try read("\(try Self.archived(change.name))/tasks.md")
            let lines = tasks.components(separatedBy: "\n")
            let number = open.dropFirst(6)   // "5.3 " after "- [ ] " or "- [~] "
            XCTAssertEqual(lines.filter { $0.hasPrefix(open) }.count, 1, "\(change.name): \(open) must stay open")
            XCTAssertEqual(lines.filter { $0.hasPrefix("- [x] \(number)") }.count, 0, "\(change.name): task \(number) was ticked")
        }
    }
}
