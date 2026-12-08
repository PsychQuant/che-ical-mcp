import XCTest

/// #674: `archive-event` keeps a snapshot of every source it archives (a single event, a conference program, a
/// stay) in the user's project folder, so a source line can name something that outlasts the conversation and a
/// later reading of the same source can be compared with the earlier one. These pins keep the rules of that
/// snapshot in the skill's body. The requirement is "The archived source is kept as a snapshot in the project
/// folder" of `event-source-archiving`, added by the change `idd-674-source-snapshots`.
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

    /// The `## Source snapshots` section: from its heading to the next `## ` heading.
    private func section() throws -> String {
        let text = try read(skill)
        let start = try XCTUnwrap(text.range(of: "\n## Source snapshots\n"), "the skill has a Source snapshots section")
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
        XCTAssertTrue(try section().contains("source_snapshots"), "the rule sits in the Source snapshots section")
    }

    // spec-example: event-source-archiving / the body names the folder and its files
    func testTheBodyNamesTheFolderAndItsFiles() throws {
        let body = try section()
        assertOnce("`<source_snapshots>/YYYY-MM-DD_<short name>/`", in: body, "the Source snapshots section")
        for file in ["`_manifest.json`", "`raw/`", "`.gitignore`", "`program.json`", "`program.md`", "`stay.json`",
                     "`event.json`"] {
            XCTAssertTrue(body.contains(file), "the Source snapshots section names \(file)")
        }
        assertOnce("a `.gitignore` whose only line is `raw/`", in: body, "the Source snapshots section")
    }

    // spec-example: event-source-archiving / the body matches a folder only by its manifest
    func testTheBodyMatchesAFolderOnlyByItsManifest() throws {
        let text = try read(skill)
        assertOnce("A folder belongs to a source only by the `source` field of its `_manifest.json`, never by its name.",
                   in: text)
        assertOnce("A name already used by a folder of another source gets `-2`, then `-3`.", in: text)
    }

    // spec-example: event-source-archiving / the body keeps the comparison to the report
    func testTheBodyKeepsTheComparisonToTheReport() throws {
        assertOnce("The comparison of two readings is reported only: snapshot files are data anyone can edit, so it "
                   + "never changes what the conference module's section 6 or the lodging module's section 4 decides.",
                   in: try read(skill))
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
        assertOnce("A snapshot that cannot be written (the user's permission settings refuse the write, nobody can "
                   + "approve it, or the base was refused) is listed as pending in the report while the calendar work "
                   + "goes on, and the entry gets no `snapshot`.", in: try read(skill))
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
        assertOnce("An entry without `snapshot` works as before and is not back-filled", in: text)
    }

    // spec-example: event-source-archiving / only archive-event writes snapshots
    func testOnlyArchiveEventWritesSnapshots() throws {
        assertOnce("A module run from `/quick-event` or `calendar-management` writes no snapshot.", in: try read(skill))
        assertOnce("\"The archived source is kept as a snapshot in the project folder\"",
                   in: try read("plugin/rules/event-modules.md"), "the event-modules index")
    }

    // Not tied to a spec Example: the source line names the snapshot (§3), and the stay is left out of it.
    func testTheSourceLineNamesTheSnapshot() throws {
        let text = try read(skill)
        assertOnce("the source line ends with ` · 快照：` and the snapshot's path relative to the working directory",
                   in: text)
        assertOnce("A stay's notes stay as the lodging module writes them", in: text)
    }

    // Not tied to a spec Example: calendar-routing says which skill reads the key, without restating the rule.
    func testCalendarRoutingPointsToTheSnapshotRule() throws {
        assertOnce("`source_snapshots` is read by `archive-event` only", in: try read("plugin/rules/calendar-routing.md"),
                   "calendar-routing")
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
