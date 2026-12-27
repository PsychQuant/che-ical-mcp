import XCTest

/// #580: the changes listed in `changes`, each found by its name under `openspec/changes/archive` (the
/// archive date is not fixed). For each one, every requirement of its archived delta stands in the
/// canonical spec with the same text (ADDED and MODIFIED alike), the change directory is gone, the
/// archived metadata carries no e-mail, and a task that was open stays open in the archived `tasks.md`
/// (the maintainer's decision: nothing is marked done by archiving). Later changes in the list modify
/// requirements of earlier ones (#621 / #622 two of `setup-window-gui`; #625 one more of it and one of
/// #621's; #658 and its fix rounds the series-rename requirement of #537, then of each earlier #658 change;
/// #667's fix round two requirements of `edited-occurrence-addressing` that #667 modified;
/// #669 that of #658's last fix round; #660's fix rounds its stale-slot requirement, each replacing the
/// one before;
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
        // #674 fix round 6: the snapshot requirement again (pending identity per item, skipped per kind, the gitignore check).
        ("idd-674-fix6", ["event-source-archiving"], nil),
        // #674 fix round 7: the snapshot requirement again (git's own answer for raw, masked short name, module verdicts).
        ("idd-674-fix7", ["event-source-archiving"], nil),
        // #674 fix round 8: symbolic links on the raw path and the .gitignore, the report on the raw source.
        ("idd-674-fix8", ["event-source-archiving"], nil),
        // #674 fix round 9: the symbolic-link check before any raw file, inside a git work tree or not.
        ("idd-674-fix9", ["event-source-archiving"], nil),
        // #674 fix round 10: when raw is empty, and the raw-source notice on the first reading that writes it.
        ("idd-674-fix10", ["event-source-archiving"], nil),
        // #667: modifies two requirements of `edited-occurrence-addressing`; its fix round modifies both again.
        ("idd-667-floating-refusal-texts-low-findings", ["edited-occurrence-addressing"], nil),
        ("idd-667-fix1", ["edited-occurrence-addressing"], nil),
        // #669: modifies the series-rename requirement again (the stale mark is cleared when the refresh is
        // asked for; a missed read marks the store stale and reads again).
        ("idd-669-series-rename-guard-low-findings-left-by", ["undo-history-discard"], nil),
        // #666: modifies two other requirements of `edited-occurrence-addressing` (the move row, and the
        // Example "Floating series by start only"), neither of the two #667 modified.
        ("idd-666-move-row-not-measured", ["edited-occurrence-addressing"], nil),
        // #560 (verify r9): the latest change to the #560 requirement; the twelve earlier #560 changes are not listed
        // (verify r9 row 9, left as it is), so none of them needs a `supersededLater` entry. Its task 3.1 (the full
        // suites) was open at the archive and is ticked only after the suites ran, not by archiving.
        ("idd-560-limits-as-conditions", ["undo-history-discard"], nil),
        // #560 (verify r10): modifies the same requirement again (the answer names no direction; #673's scope).
        ("idd-560-answer-off-by-one", ["undo-history-discard"], nil),
        // #560 (verify r11, the maintainer's decision): modifies it again (the #673 forecast removed).
        ("idd-560-drop-673-forecast", ["undo-history-discard"], nil),
        // #660: adds one requirement (the refusal where the slot check cannot decide).
        ("idd-660-stale-slot-undo-refusal", ["undo-history-discard"], nil),
        // #660 verify round 1: replaces that requirement.
        ("idd-660-fix1", ["undo-history-discard"], "- [ ] 3.1 "),
        // #660 verify round 2: replaces that requirement again (the text, the stated limits, the docs table).
        ("idd-660-fix2", ["undo-history-discard"], nil),
        // #660 verify round 3: replaces it once more (condition 2 removed, the maintainer's decision 2026-12-10).
        ("idd-660-fix3", ["undo-history-discard"], nil),
        // #660: the accepted cost in its concrete form (the maintainer's decision 2026-12-10, comment 7573910288).
        ("idd-660-fix3b", ["undo-history-discard"], nil),
        // #660 verify round 4: the refusal's text simplified (the maintainer's decision 2026-12-10, comment 7575190858).
        ("idd-660-fix4", ["undo-history-discard"], nil),
        // #660 verify round 5: the batch case and the accepted cost stated by their properties.
        ("idd-660-fix5", ["undo-history-discard"], nil),
        // #660 verify round 6: pins and the batch property's wording.
        ("idd-660-fix6", ["undo-history-discard"], nil),
        // #659: modifies the #560 requirement again (the count leaves out the slot a stale record at a later plain
        // slot left, when the occurrence starts at it).
        ("idd-659-stale-record-count", ["undo-history-discard"], nil),
        // #665 (a): modifies the same requirement again (an edited occurrence recorded outside the windows that starts
        // inside them is kept apart and written back).
        ("idd-665-stray-records", ["undo-history-discard"], nil),
        // #672: a new capability (one source for grant-attribution guidance, its rows checked against the code).
        ("idd-672-grant-guidance-single-source", ["grant-guidance-single-source"], nil),
        // #671: the binary's printed texts link to that source; modifies four requirements of setup-permission-flow.
        ("idd-671-printed-grant-texts", ["setup-permission-flow", "grant-guidance-single-source"], nil),
        // #671, review round 1: modifies two of those requirements and the one #671 added to the single-source spec.
        ("idd-671-fix1", ["setup-permission-flow", "grant-guidance-single-source"], nil),
        // #671, review round 2: the same three requirements again.
        ("idd-671-fix2", ["setup-permission-flow", "grant-guidance-single-source"], nil),
        // #671, review round 3: two scenarios of one requirement.
        ("idd-671-fix3", ["setup-permission-flow"], nil),
        // #695: rows of the post-merge review of #659 and #665 (the windows' gap, two known limits, two texts).
        ("idd-695-undo-review-rows", ["undo-history-discard"], nil),
        // #695, review round 1: row 3's narrowing taken out (a known limit instead), three texts made exact.
        ("idd-695-fix1", ["undo-history-discard"], nil),
        // #657: availability on the event write tools and on event reads (a new capability).
        ("idd-657-event-availability", ["event-availability"], nil),
        // #628: travel_time_minutes on the event write tools, reads, undo and copies (a new capability).
        ("idd-628-event-travel-time", ["event-travel-time"], nil),
        // #703: the plugin wrapper installs the pin without the API and does not start an older binary.
        ("idd-703-wrapper-installs-the-pin", ["self-hosted-plugin-marketplace"], nil),
        // #653: the answer names the series' occurrence in another calendar; modifies #537's requirement (what is not covered).
        ("idd-653-slot-held-in-another-calendar", ["undo-history-discard"], nil),
        // #653 verify round 1: how the occurrence there is recognized, and no advice to delete.
        ("idd-653-fix1", ["undo-history-discard"], nil),
        // #653 verify round 2: only an event that still repeats counts as the series.
        ("idd-653-fix2", ["undo-history-discard"], nil),
        // #653 verify round 3: only an event that reports rules counts as the series.
        ("idd-653-fix3", ["undo-history-discard"], nil),
        // #653 verify round 4: the condition of the exception named in #537.
        ("idd-653-fix4", ["undo-history-discard"], nil),
        // #653 verify round 5: the condition of a Scenario of #537.
        ("idd-653-fix5", ["undo-history-discard"], nil),
    ]

    /// The requirements of an archived change that a later change in `changes` modifies. The archive
    /// keeps the text that was decided then; the canonical spec is compared with the later delta.
    static let supersededLater: [String: Set<String>] = [
        "idd-695-undo-review-rows": [
            "### Requirement: An edited occurrence's recorded slot is read as an instant, and a whole-series delete forecasts its undo",
        ],
        // #695 modifies it again (the windows' gap, the known limits of the slots taken).
        "idd-665-stray-records": [
            "### Requirement: An edited occurrence's recorded slot is read as an instant, and a whole-series delete forecasts its undo",
        ],
        "idd-560-answer-off-by-one": [
            "### Requirement: An edited occurrence's recorded slot is read as an instant, and a whole-series delete forecasts its undo",
        ],
        "idd-560-limits-as-conditions": [
            "### Requirement: An edited occurrence's recorded slot is read as an instant, and a whole-series delete forecasts its undo",
        ],
        "idd-560-drop-673-forecast": [
            "### Requirement: An edited occurrence's recorded slot is read as an instant, and a whole-series delete forecasts its undo",
        ],
        "idd-659-stale-record-count": [
            "### Requirement: An edited occurrence's recorded slot is read as an instant, and a whole-series delete forecasts its undo",
        ],
        "setup-window-gui": [
            "### Requirement: Interactive --setup presents TCC dialogs from a foreground app context",
            "### Requirement: The window grants access directly and surfaces the authorization target binary",
            "### Requirement: Non-interactive --setup reports status without blocking on a dialog",
        ],
        "idd-621-setup-window-fallback-and-texts": [
            "### Requirement: Interactive --setup presents TCC dialogs from a foreground app context",
            "### Requirement: The window grants access directly and surfaces the authorization target binary",
        ],
        "idd-671-printed-grant-texts": [
            "### Requirement: Permission-denied responses surface the resolvable binary path and --setup command",
            "### Requirement: The window grants access directly and surfaces the authorization target binary",
            "### Requirement: The binary's printed texts say what the run read and link to the source",
        ],
        "idd-671-fix2": [
            "### Requirement: Permission-denied responses surface the resolvable binary path and --setup command",
        ],
        "idd-671-fix1": [
            "### Requirement: Permission-denied responses surface the resolvable binary path and --setup command",
            "### Requirement: The window grants access directly and surfaces the authorization target binary",
            "### Requirement: The binary's printed texts say what the run read and link to the source",
        ],
        // #671 modifies both again (the opening lines and the lines after the status link to the reference).
        "idd-625-noninteractive-lines": [
            "### Requirement: Interactive --setup presents TCC dialogs from a foreground app context",
            "### Requirement: Non-interactive --setup reports status without blocking on a dialog",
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
        "idd-660-stale-slot-undo-refusal": [
            "### Requirement: An occurrence's own delete is refused where the slot check cannot decide",
        ],
        "idd-660-fix1": [
            "### Requirement: An occurrence's own delete is refused where the slot check cannot decide",
        ],
        "idd-660-fix2": [
            "### Requirement: An occurrence's own delete is refused where the slot check cannot decide",
        ],
        "idd-660-fix3": [
            "### Requirement: An occurrence's own delete is refused where the slot check cannot decide",
        ],
        "idd-660-fix3b": [
            "### Requirement: An occurrence's own delete is refused where the slot check cannot decide",
        ],
        "idd-660-fix4": [
            "### Requirement: An occurrence's own delete is refused where the slot check cannot decide",
        ],
        "idd-660-fix5": [
            "### Requirement: An occurrence's own delete is refused where the slot check cannot decide",
        ],
        "idd-669-series-rename-guard-low-findings-left-by": [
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
        "idd-674-fix5": [
            "### Requirement: The archived source is kept as a snapshot in the project folder",
        ],
        "idd-674-fix6": [
            "### Requirement: The archived source is kept as a snapshot in the project folder",
        ],
        "idd-674-fix7": [
            "### Requirement: The archived source is kept as a snapshot in the project folder",
        ],
        "idd-674-fix8": [
            "### Requirement: The archived source is kept as a snapshot in the project folder",
        ],
        "idd-674-fix9": [
            "### Requirement: The archived source is kept as a snapshot in the project folder",
        ],
        "idd-658-fix3": [
            "### Requirement: The occurrence slot check follows a series this server renamed",
        ],
        "idd-667-floating-refusal-texts-low-findings": [
            "### Requirement: Span future refusals say what the identifier takes",
            "### Requirement: A span future update through an occurrence whose recurrence ID reads two ways is refused",
        ],
        "idd-653-slot-held-in-another-calendar": [
            "### Requirement: The undo of an occurrence delete says when its series holds the slot in another calendar",
            "### Requirement: The occurrence slot check follows a series this server renamed",
        ],
        "idd-653-fix1": [
            "### Requirement: The undo of an occurrence delete says when its series holds the slot in another calendar",
        ],
        "idd-653-fix2": [
            "### Requirement: The occurrence slot check follows a series this server renamed",
            "### Requirement: The undo of an occurrence delete says when its series holds the slot in another calendar",
        ],
        "idd-653-fix3": [
            "### Requirement: The occurrence slot check follows a series this server renamed",
        ],
        "idd-653-fix4": [
            "### Requirement: The occurrence slot check follows a series this server renamed",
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
