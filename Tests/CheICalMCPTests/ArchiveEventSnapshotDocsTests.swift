import XCTest

/// #674: `archive-event` keeps a snapshot of every source it archives (a single event, a conference program, a
/// stay) in the user's project folder, so a source line can name something that outlasts the conversation and a
/// later reading of the same source can be compared with the earlier one. These pins keep the rules of that
/// snapshot in the skill's body. The requirement is "The archived source is kept as a snapshot in the project
/// folder" of `event-source-archiving`, added by the change `idd-674-source-snapshots` and modified by
/// `idd-674-fix1` (a folder follows the archived event, partial corrections, path checks, the report) and
/// `idd-674-fix2` (the write order after the resolution, a raw subfolder per reading, first readings, name collisions).
final class ArchiveEventSnapshotDocsTests: XCTestCase {
    private func repoRoot() throws -> URL {
        var dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        for _ in 0..<6 {
            if FileManager.default.fileExists(atPath: dir.appendingPathComponent("Package.swift").path) { return dir }
            dir.deleteLastPathComponent()
        }
        throw XCTSkip("package root not found")
    }

    private func read(_ relative: String) throws -> String {
        try String(contentsOf: try repoRoot().appendingPathComponent(relative), encoding: .utf8)
    }

    private let skill = "plugin/skills/archive-event/SKILL.md"

    private func assertOnce(_ needle: String, in text: String, _ what: String = "the skill",
                            file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(text.components(separatedBy: needle).count - 1, 1,
                       "\(what) must contain `\(needle)` exactly once", file: file, line: line)
    }

    /// A `## ` section of the skill: from its heading to the next `## ` heading.
    private func section(_ heading: String) throws -> String {
        let text = try read(skill)
        let start = try XCTUnwrap(text.range(of: "\n## \(heading)\n"), "the skill has a \(heading) section")
        let rest = text[start.upperBound...]
        let end = rest.range(of: "\n## ")?.lowerBound ?? rest.endIndex
        return String(rest[..<end])
    }

    // spec-example: event-source-archiving / the body names the snapshot base and its default
    func testTheBodyNamesTheSnapshotBaseAndItsDefault() throws {
        let text = try read(skill)
        assertOnce("`source_snapshots` in the config is a folder path relative to the working directory, the same base "
                   + "as `state/archives.json`, also when the config came from a parent directory; when no config sets "
                   + "it, it is `sources`.", in: text)
        assertOnce("A value that is absolute, contains a `..` segment, or resolves (symbolic links followed) outside the "
                   + "working directory is reported, and no snapshot is written.", in: text)
        XCTAssertTrue(try section("Source snapshots").contains("source_snapshots"),
                      "the rule sits in the Source snapshots section")
    }

    // spec-example: event-source-archiving / the body names the folder and its files
    func testTheBodyNamesTheFolderAndItsFiles() throws {
        let body = try section("Source snapshots")
        assertOnce("`<source_snapshots>/YYYY-MM-DD_<short name>/`", in: body, "the Source snapshots section")
        for file in ["`_manifest.json`", "`raw/`", "`.gitignore`", "`program.json`", "`program.md`", "`stay.json`",
                     "`event.json`", "`raw/1/`", "`mail.md`", "`page.html`", "`script.js`", "`document.pdf`", "`pasted.txt`"] {
            XCTAssertTrue(body.contains(file), "the Source snapshots section names \(file)")
        }
        assertOnce("a `.gitignore` whose only line is `raw/`", in: body, "the Source snapshots section")
        assertOnce("under names this skill chooses and never takes from the source", in: body,
                   "the Source snapshots section")
    }

    // spec-example: event-source-archiving / the body finds a folder by the archived event
    func testTheBodyFindsAFolderByTheArchivedEvent() throws {
        let body = try section("Source snapshots")
        assertOnce("A folder belongs to an archived event only by the `event_id` field of its `_manifest.json`, never by "
                   + "its name.", in: body, "the Source snapshots section")
        let steps = ["1. the state entry's `snapshot`, when that folder is inside the base and its manifest's `event_id` "
                     + "is the event this run resolved;",
                     "2. otherwise a folder under the base whose manifest has that `event_id`",
                     "3. otherwise a new folder, `<source_snapshots>/YYYY-MM-DD_<short name>/`."]
        var last = body.startIndex
        for step in steps {
            let found = try XCTUnwrap(body.range(of: step, range: last..<body.endIndex), "the lookup step `\(step)` in order")
            last = found.upperBound
        }
        assertOnce("A name that is already taken, by any file or folder, gets `-2`, then `-3`, and so on.", in: body,
                   "the Source snapshots section")
        assertOnce("every character other than a Unicode letter or digit, a space, `-`, `_` and `.` becomes `-`",
                   in: body, "the Source snapshots section")
        XCTAssertFalse(try read(skill).contains("belongs to a source only by"), "the earlier source-keyed rule is gone")
    }

    // spec-example: event-source-archiving / the body fences every snapshot path inside the base
    func testTheBodyFencesEverySnapshotPathInsideTheBase() throws {
        assertOnce("Every path this skill writes under the base, and every `snapshot` pointer it reads from "
                   + "`state/archives.json`, must resolve inside the base the same way (symbolic links followed, the "
                   + "working directory resolved too); one that does not is reported and not used.", in: try read(skill))
    }

    // spec-example: event-source-archiving / the body orders the snapshot writes
    func testTheBodyOrdersTheSnapshotWrites() throws {
        let text = try read(skill)
        let parts = ["A run has three parts. First the resolution:",
                     "Then the folder: found as above for one that exists, named new for one this run creates, and its "
                     + "`.gitignore` written and read back.",
                     "Then the calendar writes (`create_event`, `update_event`, `delete_event`), and after them the "
                     + "manifest, the structured file and `raw/`."]
        var last = text.startIndex
        for part in parts {
            let found = try XCTUnwrap(text.range(of: part, range: last..<text.endIndex), "`\(part)` in order")
            last = found.upperBound
        }
        for sentence in ["When the `.gitignore` cannot be written or read back, nothing else of the snapshot is written.",
                         "A run whose resolution leaves nothing to write (an answer still pending, a set kept or "
                         + "declined) keeps no snapshot, and the report says so.",
                         "A write that answers `skipped` with an existing event writes nothing, so no source line names a "
                         + "folder for it.",
                         "A cancellation that deletes a stay adds a reading to that stay's folder."] {
            assertOnce(sentence, in: text)
        }
        XCTAssertFalse(text.contains("then the calendar work; then the manifest"), "the earlier order is gone")
    }

    // spec-example: event-source-archiving / the body keeps every reading's raw source
    func testTheBodyKeepsEveryReadingsRawSource() throws {
        let body = try section("Source snapshots")
        assertOnce("one subfolder per reading (`raw/1/`, `raw/2/`, …)", in: body, "the Source snapshots section")
        assertOnce("a second file of one kind in one reading gets `-2` (`document-2.pdf`)", in: body,
                   "the Source snapshots section")
        assertOnce("`raw` (the paths under `raw/`)", in: body, "the Source snapshots section")
    }

    // spec-example: event-source-archiving / the body keeps the comparison to the report
    func testTheBodyKeepsTheComparisonToTheReport() throws {
        let text = try read(skill)
        assertOnce("The comparison of two readings is reported only: snapshot files are data anyone can edit, so it "
                   + "never changes what the conference module's section 6 or the lodging module's section 4 decides.",
                   in: text)
        assertOnce("For a partial correction (a message that names only some items) the structured file is still the "
                   + "whole set as the calendar shows it after the run, read back from its events, so the comparison "
                   + "lists only the named items that changed; a first reading reports no differences.", in: text)
        XCTAssertFalse(text.contains("the previous one with the named items replaced"), "the earlier rule is gone")
    }

    // spec-example: event-source-archiving / the body keeps secrets out of the structured files
    func testTheBodyKeepsSecretsOutOfTheStructuredFiles() throws {
        let text = try read(skill)
        assertOnce("The structured files and the manifest hold no value the conference module masks (its section 4) "
                   + "and none of the kinds the lodging module's secrets rule lists (its section 3).", in: text)
        assertOnce("`raw/` holds the source verbatim, secrets included", in: text)
    }

    // spec-example: event-source-archiving / the body leaves a refused write pending
    func testTheBodyLeavesARefusedWritePending() throws {
        let text = try read(skill)
        assertOnce("A snapshot that cannot be written (the user's permission settings refuse the write, nobody can "
                   + "approve it, or the base was refused) is listed as pending in the report while the calendar work "
                   + "goes on, and the entry gets no `snapshot`.", in: text)
        assertOnce("No event's source line names a snapshot whose `.gitignore` was not written.", in: text)
    }

    // spec-example: event-source-archiving / the state example carries a snapshot
    func testTheStateExampleCarriesASnapshot() throws {
        let text = try read(skill)
        let marker = "**`state/archives.json`**"
        let after = try XCTUnwrap(text.range(of: marker), "the skill describes the state file").upperBound
        let open = try XCTUnwrap(text.range(of: "```json\n", range: after..<text.endIndex), "a JSON example follows")
        let close = try XCTUnwrap(text.range(of: "\n```", range: open.upperBound..<text.endIndex))
        let json = String(text[open.upperBound..<close.lowerBound])
        // JSONSerialization keeps no key order, so the first entry is found by its key.
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        let first = try XCTUnwrap(object["<message-id>"] as? [String: Any], "the example's first entry")
        XCTAssertNotNil(first["snapshot"], "the example's first entry has a snapshot field")
        XCTAssertTrue(json.hasPrefix("{\n  \"<message-id>\": {"), "the single-event entry comes first")
        assertOnce("An entry without `snapshot` works as before and is not back-filled: no snapshot is made for readings "
                   + "that happened before. The next archive of that source writes one and sets `snapshot`.", in: text)
    }

    // spec-example: event-source-archiving / the body leaves existing events' notes alone
    func testTheBodyLeavesExistingEventsNotesAlone() throws {
        let text = try read(skill)
        assertOnce("the source line ends with ` · 快照：` and the snapshot's path relative to the working directory, on a "
                   + "single event and on each event of a conference that this run creates.", in: text)
        assertOnce("An event that already exists keeps its notes: this skill never rewrites them to add or change the "
                   + "path", in: text)
        assertOnce("A stay's notes stay as the lodging module writes them", in: text)
    }

    // spec-example: event-source-archiving / the body lists what the report says about the snapshot
    func testTheBodyListsWhatTheReportSaysAboutTheSnapshot() throws {
        let report = try section("Report")
        let items = report.components(separatedBy: "\n").filter { $0.hasPrefix("- the snapshot:") }
        XCTAssertEqual(items.count, 1, "the Report section has one snapshot item")
        let item = try XCTUnwrap(items.first)
        for part in ["its folder and whether it is new", "which reading this is and what differs from the previous one",
                     "the events whose source line does not name it", "any part that is pending and why",
                     "`raw/` holds the source verbatim"] {
            XCTAssertTrue(item.contains(part), "the snapshot report item names \(part)")
        }
    }

    // spec-example: event-source-archiving / only archive-event writes snapshots
    func testOnlyArchiveEventWritesSnapshots() throws {
        assertOnce("A module run from `/quick-event` or `calendar-management` writes no snapshot.", in: try read(skill))
        assertOnce("\"The archived source is kept as a snapshot in the project folder\"",
                   in: try read("plugin/rules/event-modules.md"), "the event-modules index")
    }

    // Not tied to a spec Example: calendar-routing and the event-modules skill name the key without restating the rule.
    func testTheConfigKeyIsNamedWhereConfigKeysAreListed() throws {
        assertOnce("`source_snapshots` is read by `archive-event` only", in: try read("plugin/rules/calendar-routing.md"),
                   "calendar-routing")
        assertOnce("`conference_mode`, `source_snapshots`, `itinerary_check`",
                   in: try read("plugin/skills/event-modules/SKILL.md"), "the event-modules skill")
    }

    // Not tied to a spec Example: the Procedure says where the snapshot sits around the calendar work.
    func testTheProcedureNamesTheSnapshot() throws {
        assertOnce("The snapshot ([Source snapshots](#source-snapshots)) brackets the calendar writes: after the "
                   + "resolution its folder and `.gitignore`, after the writes the rest.", in: try section("Procedure"),
                   "the Procedure section")
    }

    // Not tied to a spec Example: the plugin's two change lists name the change and mark it plugin shell only.
    func testThePluginChangeListsNameTheChange() throws {
        let prefix = "- **`archive-event` keeps a snapshot of every archived source in the project folder** (#674)"
        for path in ["plugin/CHANGELOG.md", "plugin/README.md"] {
            let lines = try read(path).components(separatedBy: "\n").filter { $0.hasPrefix(prefix) }
            XCTAssertEqual(lines.count, 1, "\(path) has the entry once")
            XCTAssertTrue(lines.first?.contains("*plugin shell only*") ?? false, "\(path): the entry is plugin shell only")
        }
    }
}
