import XCTest

/// #674: `archive-event` keeps a snapshot of every source it archives (a single event, a conference program, a
/// stay) in the user's project folder, so a source line can name something that outlasts the conversation and a
/// later reading of the same source can be compared with the earlier one. These pins keep the rules of that
/// snapshot in the skill's body. The requirement is "The archived source is kept as a snapshot in the project
/// folder" of `event-source-archiving`, added by the change `idd-674-source-snapshots` and modified by
/// `idd-674-fix1` (a folder follows the archived event, partial corrections, path checks, the report) and
/// `idd-674-fix2` (a raw subfolder per reading, name collisions) and `idd-674-fix3` (the snapshot after the calendar
/// writes, the structured file as assembled, partial readings) and `idd-674-fix4` (no snapshot path in source lines;
/// a found event keeps a reading also without a calendar write) and `idd-674-fix5` (pending identity, skipped creates,
/// the event_id route back to the folder).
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
                     "`event.json`", "`raw/1/`", "`mail.md`", "`page.html`", "`script.js`", "`document.pdf`", "`image.png`", "`pasted.txt`"] {
            XCTAssertTrue(body.contains(file), "the Source snapshots section names \(file)")
        }
        assertOnce("a `.gitignore` that lists `raw/`", in: body, "the Source snapshots section")
        assertOnce("An existing `.gitignore` is never overwritten: `raw/` is added to it when missing.", in: body,
                   "the Source snapshots section")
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
        assertOnce("Every path this skill writes under the base, every `snapshot` pointer it reads from "
                   + "`state/archives.json`, and every path it reads from a `_manifest.json` (`raw`, `structured`) must "
                   + "resolve inside the base the same way (symbolic links followed, the working directory resolved too); "
                   + "one that does not is reported and not used.", in: try read(skill))
    }

    // spec-example: event-source-archiving / the body orders the snapshot writes
    func testTheBodyOrdersTheSnapshotWrites() throws {
        let text = try read(skill)
        let parts = ["A run has three parts. First the resolution:",
                     "Then the calendar writes (`create_event`, `update_event`, `delete_event`).",
                     "Then the snapshot, for the event, set or stay the resolution found or a calendar write created:",
                     "its `.gitignore` written and read back, then the new structured file and `raw/` written,",
                     "and the manifest last, listing what was written."]
        var last = text.startIndex
        for part in parts {
            let found = try XCTUnwrap(text.range(of: part, range: last..<text.endIndex), "`\(part)` in order")
            last = found.upperBound
        }
        for sentence in ["When the `.gitignore` cannot be written or read back, nothing else of the snapshot is written. With `source_snapshots_raw: false` this step is left out: no `.gitignore` is read, written or needed, and one that cannot be written stops nothing.",
                         "A run that found no existing event, set or stay and created none (an answer still pending for a "
                         + "new item, every create failed or refused) keeps no snapshot and makes no folder, and the "
                         + "report says so.",
                         "A run that found one keeps a reading also when it wrote nothing to the calendar (every change kept "
                         + "or declined, an unchanged re-paste); `applied` records whether its calendar writes took effect.",
                         String(Self.skippedRule.dropFirst(2)),
                         String(Self.pendingRule.dropFirst(2)),
                         "A conference run that leaves the set without an umbrella under the program's marker (the "
                         + "module's section 6 names those outcomes) keeps no snapshot, and the report says so.",
                         "`applied` is true when at least one calendar write to that snapshot's own event, set or stay took effect, and false when none did or there was none; a write to another item of the same run does not count."] {
            assertOnce(sentence, in: text)
        }
        for gone in ["the snapshot's path is worked out", "only when at least one calendar write took effect",
                     "the run keeps no snapshot for it", "no later line that starts with `!raw`",
                     "no line after it that starts with `!`", "the message the stay reflects,"] {
            XCTAssertFalse(text.contains(gone), "the earlier order is gone: `\(gone)`")
        }
    }

    // spec-example: event-source-archiving / the body turns the snapshot or its raw source off
    func testTheBodyTurnsTheSnapshotOrItsRawSourceOff() throws {
        let text = try read(skill)
        assertOnce("**Turning it off.** `source_snapshots: false` turns snapshots off: no folder is made, none is read, and the report says so. `source_snapshots_raw: false` keeps the structured files and the manifest and writes nothing under `raw/` from then on: a new reading's `raw` is empty, and the report says so. It is for a project folder that is synchronised to other places, where `.gitignore` keeps nothing out. Folders and raw sources written before stay as they are, and so do the earlier readings' entries that list them.", in: text)
        let config = try XCTUnwrap(text.range(of: "**`config.yaml`**"))
        let open = try XCTUnwrap(text.range(of: "```yaml\n", range: config.upperBound..<text.endIndex)), close = try XCTUnwrap(text.range(of: "\n```", range: open.upperBound..<text.endIndex))
        let keys = text[open.upperBound..<close.lowerBound].components(separatedBy: "\n").filter { !$0.hasPrefix("#") }.compactMap { $0.components(separatedBy: ":").first }
        XCTAssertEqual(keys, ["default_calendar", "source_snapshots", "source_snapshots_raw"], "the config example names every field the skill reads")
    }

    /// The paragraph of the skill on a second reading of a source, whole (#675).
    static let secondReading = "**Reading the same source again** (a re-paste, a correction, a revised page, also when every change is kept or declined) uses the folder found as above: a reading is appended to the manifest. A file the manifest lists is never renamed or overwritten: the first reading's structured files have the plain names, and a later reading's carry its position in `readings` (`program-2.json`, `program-2.md`), or the next free number when that name is taken: by a file in the folder, or by an entry of the manifest, also one whose file is gone. This is for the files a run writes: a name an earlier version gave (with the reading's time) stays as the manifest lists it. The newest version is the structured file of the latest reading that lists one; a later reading that lists none is named in the report. So a run whose manifest write is refused leaves every earlier reading naming the files it named, and the report names the new files that nothing lists. For a partial correction (a message that names only some items) the structured file is that newest version with the named items replaced, so the comparison lists only the named items that changed. When no reading lists one, it holds only the named items and its reading is marked `partial`; a correction built on a `partial` one is `partial` too, until a structured file is written from a reading of the whole source, since corrections do not say that together they name every item. A first reading, a reading with no earlier structured file to compare with, and a reading compared with a `partial` one report no differences. The report lists what differs between the two. The comparison of two readings is reported only: snapshot files are data anyone can edit, so it never changes what the conference module's section 6 or the lodging module's section 4 decides."

    // spec-example: event-source-archiving / a listed file keeps its name
    func testAListedFileKeepsItsName() throws {
        let text = try read(skill)
        assertOnce("A file the manifest lists is never renamed or overwritten: the first reading's structured files have the plain names, and a later reading's carry its position in `readings` (`program-2.json`, `program-2.md`), or the next free number when that name is taken: by a file in the folder, or by an entry of the manifest, also one whose file is gone. This is for the files a run writes: a name an earlier version gave (with the reading's time) stays as the manifest lists it. The newest version is the structured file of the latest reading that lists one; a later reading that lists none is named in the report. So a run whose manifest write is refused leaves every earlier reading naming the files it named, and the report names the new files that nothing lists.", in: text)
        for gone in ["kept under names that carry their reading's time", "the new ones take the plain names", "the earlier structured files kept"] {
            XCTAssertFalse(text.contains(gone), gone)
        }
        // The whole paragraph on a second reading: a sentence added to it, or one changed, turns this red.
        let start = try XCTUnwrap(text.range(of: "**Reading the same source again**"))
        let end = try XCTUnwrap(text.range(of: "\n\n", range: start.upperBound..<text.endIndex))
        XCTAssertEqual(String(text[start.lowerBound..<end.lowerBound]), Self.secondReading)
        // Elsewhere in the section only these sentences speak of moving, renaming or copying anything.
        let others = try section("Source snapshots").replacingOccurrences(of: Self.secondReading, with: "")
        let said = others.components(separatedBy: "\n").flatMap { $0.replacingOccurrences(of: ". ", with: ".\u{0}").components(separatedBy: "\u{0}") }
            .filter { $0.range(of: #"(?i)\b(renam|mov|relocat|cop(y|ie)|back(ed|s)? ?up|swap|shift|put aside)"#, options: .regularExpression) != nil }
        XCTAssertEqual(said, [
            "otherwise a folder under the base whose manifest has that `event_id` (a renamed or moved folder is found this way, and the entry's `snapshot` is corrected);",
            "A folder moved after such a refusal is not found again: a new one is made, and the report says that the folder the entry named is gone.",
            "First the resolution: §1, §2 and every question of the module (a mapping table, a rename, a set-level No, a reused reservation number) are settled, which fixes the event, set or stay this run writes to, or that it makes a new one.",
            "- An event, set or stay still waiting for an answer about which one this source is (the mapping table's answer for the set itself, a rename, a reused reservation number, a possible match, an undetermined event) gets no snapshot, and the report says so.",
            "A screenshot that is only in the conversation is not a file the skill can copy: its reading's `raw` is empty, and the report says so.",
        ])
    }

    // spec-example: event-source-archiving / the folder of a replaced event, and of two
    func testTheFolderOfAReplacedEventAndOfTwo() throws {
        let text = try read(skill)
        assertOnce("The state entry's folder comes first. When it does not serve and step 2 finds more than one, the one whose last reading is the newest is used, and the report names the others.", in: text)
        assertOnce("When the run replaced the event the state entry named (the module made a set's umbrella again), the folder of the replaced event is used, and its manifest's `event_id` becomes the new event's: step 1 takes the replaced event's id too, and when step 1 finds nothing, step 2 looks for that id as well before a new folder is made. When that manifest write is refused, the entry's `snapshot` names the folder that was found all the same. A later run then takes it in step 1 although its manifest names an event that is no longer in the calendar, but only when one of its readings has this entry's source as `source`; the next manifest written there gets the new id. A folder moved after such a refusal is not found again: a new one is made, and the report says that the folder the entry named is gone.", in: text)
    }

    // spec-example: event-source-archiving / the limits of the writes
    // spectra-scenario: itinerary-calendar-check / A raw file of a source snapshot is among the changed files / the check's text on snapshots
    func testTheLimitsOfTheWritesAndTheItineraryCheck() throws {
        assertOnce("**Limits.** The paths are checked before the writes, and a path replaced by a symbolic link between the two is followed, since the skill writes with the Write tool. A `.gitignore` that is a hard link to a file elsewhere changes there too when `raw/` is added. A screenshot that is only in the conversation is not a file the skill can copy: its reading's `raw` is empty, and the report says so. The manifest is replaced by one write; a run that is cut off during it can leave a file that is not JSON. Such a folder is reported and left as it is, and the search goes on as if it were not there: another folder of the event is used when step 2 finds one, and a new one is made only when it finds none. A path in a manifest that leads out of its own folder is reported and not used.", in: try read(skill))
        assertOnce("and for a file under `raw/<number>/` the `.gitignore` and the `_manifest.json` of the folder that holds `raw/`, and the structured file that manifest names (below).", in: try read("plugin/skills/itinerary-check/SKILL.md"), "the files the itinerary check reads")
        assertOnce("the page's URL without its user name and password, query and fragment, or `none`", in: try read(skill))
        assertOnce("A raw file of a source snapshot is not read, by whatever name it is reached: before a file is opened its real path is worked out, and a file whose path or real path is under `raw/<number>/` is a raw file when the folder that holds `raw/` has a `_manifest.json`, or a `.gitignore` with a line `raw/` (`archive-event` makes both, and the folder stays when the config later turns snapshots off or names another base). It holds the source verbatim, secrets included. The `.gitignore`, the `_manifest.json` and the file read in the raw file's place are opened only when their own real path is inside that snapshot's folder and under no `raw/` folder; one that is not counts as missing. In the raw file's place the skill reads the `_manifest.json` and the `.json` file of the latest reading that lists one in `structured` (the `.md` beside it says the same for people to read). The raw file counts as read when that `.json` file was read and holds JSON, and the manifest lists the raw file in that reading or an earlier one. Otherwise it counts as not read, and the report names the snapshot as unfinished: there is no manifest or no such `.json` file, a file cannot be read or is not JSON, that reading lists more than one `.json` file (none is then used) or is marked `partial`, or the manifest does not list the raw file or lists it only in a later reading.", in: try read("plugin/skills/itinerary-check/SKILL.md"), "the itinerary check")
    }

    // spec-example: event-source-archiving / the body keeps every reading's raw source
    func testTheBodyKeepsEveryReadingsRawSource() throws {
        let body = try section("Source snapshots")
        assertOnce("one subfolder per reading, numbered by its position in `readings` (`raw/1/`, `raw/2/`, …; the next free number when that subfolder exists already or the manifest lists a path in it)", in: body,
                   "the Source snapshots section")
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
        assertOnce("For a partial correction (a message that names only some items) the structured file is that "
                   + "newest version with the named items replaced, so the comparison lists only the named items that changed.",
                   in: text)
        assertOnce("When no reading lists one, it holds only the named items and its reading is marked `partial`; a correction built on a `partial` one is `partial` too, until a structured file is written from a reading of the whole source, since corrections do not say that together they name every item. A first reading, a reading with no earlier structured file to compare with, and a reading compared with a `partial` one report no differences.", in: text)
        assertOnce("the program, stay or event as read and assembled from this reading's source", in: text)
        XCTAssertFalse(text.contains("as the calendar shows it after the run"), "the read-back rule is gone")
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
                   + "goes on, and the entry gets no `snapshot`; one it already has stays, or names the folder step 2 found.", in: text)
        assertOnce("When a write of the snapshot is refused, the files already written stay; the manifest, written last, "
                   + "lists only those.", in: text)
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

    // #674 fix6: the two rules verify round 5 found too wide or unclear, as the body states them (a leading "- ").
    static let pendingRule = "- An event, set or stay still waiting for an answer about which one this source is (the mapping table's answer for the set itself, a rename, a reused reservation number, a possible match, an undetermined event) gets no snapshot, and the report says so. A question about one session of a set already fixed does not stop the set's snapshot, and the run's other events, sets and stays keep theirs."
    static let skippedRule = "- A create that answers `skipped` hands back an existing event, and the snapshot follows the module's own verdict on it. A conference session the module answers *unchanged* for (a module event of this set at the same start) is part of the set and its snapshot; every case the module counts as *kept* is left out of it, and the report says so. A stay the lodging module takes as this stay (the same reservation number, the same stay as the user confirms, or an event the user adopts) gets the snapshot; any other returned event gets none, and the report says so. A single event that answers `skipped` gets no snapshot, and the report says so."

    // spec-example: event-source-archiving / the body states the stay source, the gitignore check and a pending cancellation
    func testTheBodyStatesTheStaySourceTheGitignoreCheckAndAPendingCancellation() throws {
        let text = try read(skill)
        assertOnce("for a stay the read message's own Message-ID, not the thread's first (the event's source line follows the lodging module's order of messages, which can stay on a newer message),", in: text)
        assertOnce("Reading it back means it holds a line `raw/`. Whether git ignores the raw source is then asked of git itself, not read from the file: inside a git work tree, before any file of a reading's `raw/` is written, `git check-ignore -q` on that reading's `raw/<n>/` path must answer ignored and `git ls-files` must list nothing under the folder's `raw/` (both run in the folder, and neither is pre-approved). When either answer is otherwise or git cannot be run, no raw source is written for that reading, its `raw` is empty, and the report says why; the structured files and the manifest are written as usual. Outside a git work tree the raw source is written. Inside a git work tree or not, every path a raw file of the reading is written to is checked before the first of them is written: when any part of one below the folder (`raw/`, `raw/<n>/`, the file itself) is a symbolic link, no raw source is written for that reading, in the same way.", in: text)
        assertOnce("It is built from the values as masked for the structured files (the conference module's section 4, the lodging module's secrets rule), so a masked value never reaches a folder name. It is text from the source, so it is made safe:", in: text)
        assertOnce("A cancellation whose delete still waits for the user's answer keeps no reading.", in: text)
    }

    // #674 fix8: a symbolic-link .gitignore is not touched, and the field table's applied is per item.
    func testTheGitignoreLinkAndTheTablesApplied() throws {
        let text = try read(skill)
        assertOnce("A `.gitignore` that is a symbolic link is neither read nor written, and counts as one that cannot be written. An existing `.gitignore` is never overwritten: `raw/` is added to it when missing.", in: text)
        assertOnce("`applied` (whether a calendar write to this snapshot's own event, set or stay took effect)", in: text)
        XCTAssertFalse(text.contains("`applied` (whether the run's calendar writes took effect)"), "the run-wide definition is gone")
    }

    // spec-example: event-source-archiving / every source line ends at its subject
    func testEverySourceLineEndsAtItsSubject() throws {
        let lines = try read(skill).components(separatedBy: "\n").filter { $0.hasPrefix("來源：") }
        XCTAssertFalse(lines.isEmpty, "the skill shows the source line")
        for line in lines {
            XCTAssertTrue(line.hasSuffix("」"), "a source line ends at its subject: \(line)")
        }
        // The stay's notes in the lodging module name their source without a snapshot path either (#675).
        let stay = try read("plugin/rules/modules/lodging.md")
        let stays = stay.components(separatedBy: "\n").filter { $0.contains("Source:") }
        XCTAssertFalse(stays.isEmpty, "the lodging module shows its source line")
        // The example's notes, whole: nothing, a path of any base included, stands after its source line.
        let example = try XCTUnwrap(stays.first { $0.hasPrefix("- **Create:** `title:") }, "the lodging module's example")
        let parts = example.components(separatedBy: "; notes: ")
        XCTAssertEqual(parts.count, 2, "one list of notes")
        XCTAssertEqual(parts.last?.components(separatedBy: ". Read back: ").first,
                       "`Bring: “Show a passport at check-in”`, `Reservation: 123456`, `Check-in: …`, `Check-out: 11/13 11:00`, `Room: …`, `Amount: unpaid, pay at the desk (as of 2026-10-20)`, `Cancellation: …`, `Source: …`, then `lodging-module: 123456`")
        for line in stays { XCTAssertFalse(line.lowercased().contains("snapshot"), "no snapshot in a stay's source line: \(line.prefix(200))") }
    }

    // spec-example: event-source-archiving / the source line names no snapshot
    func testTheSourceLineNamesNoSnapshot() throws {
        let text = try read(skill)
        assertOnce("The source line names no snapshot. The snapshot is found from an event through the `snapshot` of its "
                   + "`state/archives.json` entry, or as the folder under the base whose `_manifest.json` has the event's "
                   + "id as `event_id` (for a conference session, its umbrella's), which also works for a source with no "
                   + "identifier.", in: text)
        XCTAssertFalse(text.contains("A source line can then name something"), "the leftover sentence is gone")
        XCTAssertFalse(text.contains("快照："), "no source line carries a snapshot path")
        XCTAssertFalse(text.contains("the events whose source line does not name it"), "the report item is gone")
    }

    // spec-example: event-source-archiving / the body lists what the report says about the snapshot
    func testTheBodyListsWhatTheReportSaysAboutTheSnapshot() throws {
        let report = try section("Report")
        let items = report.components(separatedBy: "\n").filter { $0.hasPrefix("- the snapshot:") }
        XCTAssertEqual(items.count, 1, "the Report section has one snapshot item")
        let item = try XCTUnwrap(items.first)
        for part in ["its folder and whether it is new", "which reading this is and what differs from the previous one",
                     "whether the calendar writes to the snapshot's own item took effect", "any part that is pending and why",
                     "and when it was not written, why",
                     "when this reading is the first whose raw source was written to its folder, that `raw/` holds the source verbatim"] {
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
        assertOnce("`conference_mode`, `source_snapshots`, `source_snapshots_raw`, `itinerary_check`",
                   in: try read("plugin/skills/event-modules/SKILL.md"), "the event-modules skill")
    }

    // Not tied to a spec Example: the Procedure says where the snapshot sits around the calendar work.
    func testTheProcedureNamesTheSnapshot() throws {
        assertOnce("The snapshot ([Source snapshots](#source-snapshots)) follows the calendar writes: its folder and "
                   + "files are written after them, for the event the run found or created.",
                   in: try section("Procedure"), "the Procedure section")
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
