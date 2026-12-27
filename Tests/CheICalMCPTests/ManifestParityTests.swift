import MCP
import XCTest
@testable import CheICalMCP

/// Guards against drift between the two places the MCP tool surface is advertised:
///
/// 1. `Server.defineTools()` — the runtime tool list exposed via MCP
/// 2. `mcpb/manifest.json` — the bundle manifest shipped to Claude Desktop
///
/// If either advertises a tool the other doesn't, users see tools that don't work,
/// or miss tools that are actually implemented. The #21 two-commit history
/// (feat commit added only Server.swift; docs commit added manifest entry) showed
/// how easy this drift is. This test catches it at `swift test` time.
final class ManifestParityTests: XCTestCase {

    /// Walk up from this test file until `mcpb/manifest.json` is found.
    /// Robust against `swift test` working-directory quirks across CI and local runs.
    private func locateManifest() throws -> URL {
        var dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        for _ in 0..<10 {
            let candidate = dir.appendingPathComponent("mcpb/manifest.json")
            if FileManager.default.fileExists(atPath: candidate.path) {
                return candidate
            }
            let parent = dir.deletingLastPathComponent()
            guard parent.path != dir.path else { break }
            dir = parent
        }
        throw XCTSkip("mcpb/manifest.json not found within 10 parent directories of \(#filePath)")
    }

    func testManifestToolsMatchDefineTools() throws {
        let manifestURL = try locateManifest()
        let data = try Data(contentsOf: manifestURL)

        guard let manifest = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tools = manifest["tools"] as? [[String: Any]]
        else {
            XCTFail("mcpb/manifest.json did not parse as object with 'tools' array")
            return
        }

        let manifestNames = Set(tools.compactMap { $0["name"] as? String })
        let declaredNames = Set(CheICalMCPServer.defineTools().map { $0.name })

        let missingFromManifest = declaredNames.subtracting(manifestNames)
        let extraInManifest = manifestNames.subtracting(declaredNames)

        XCTAssertTrue(
            missingFromManifest.isEmpty,
            "Tools declared in defineTools() but missing from mcpb/manifest.json: \(missingFromManifest.sorted())"
        )
        XCTAssertTrue(
            extraInManifest.isEmpty,
            "Tools in mcpb/manifest.json but not in defineTools(): \(extraInManifest.sorted())"
        )
    }

    /// Every manifest entry must carry a non-empty description, so bundle
    /// consumers (Claude Desktop, etc.) can render a meaningful tool list.
    func testManifestEntriesHaveNonEmptyDescriptions() throws {
        let manifestURL = try locateManifest()
        let data = try Data(contentsOf: manifestURL)
        let manifest = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let tools = manifest?["tools"] as? [[String: Any]] ?? []

        var emptyDescriptionTools: [String] = []
        for entry in tools {
            let name = (entry["name"] as? String) ?? "<unknown>"
            let description = (entry["description"] as? String) ?? ""
            if description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                emptyDescriptionTools.append(name)
            }
        }
        XCTAssertTrue(
            emptyDescriptionTools.isEmpty,
            "Tools in manifest with empty descriptions: \(emptyDescriptionTools)"
        )
    }

    /// `AppVersion.mcpServerName` — the constant that feeds the running server's
    /// `serverInfo.name` at `Server.swift` — MUST equal the manifest / extension
    /// id (`mcpb/manifest.json` `name`). Both are kebab `che-ical-mcp`.
    ///
    /// Motivation (#166): `serverInfo.name` was PascalCase `CheICalMCP` while the
    /// manifest id is kebab `che-ical-mcp`; the leading (Desktop-side **unproven**)
    /// hypothesis is that Claude Desktop 1.18286.0 reconciles the two and drops the
    /// whole server on mismatch. A matching name is a baseline MCP expectation
    /// regardless, and this guards the same drift class as `tools[].name` above.
    ///
    /// SCOPE (deliberate): this asserts the **constant ↔ manifest** value parity.
    /// It does NOT assert the live `Server(name:)` **wiring** (that `Server.swift`
    /// actually passes `mcpServerName` rather than `AppVersion.name`) — a wiring
    /// revert would not be caught here. That wiring is grep- + runtime-probe-
    /// verified; a true wiring seam is tracked as a follow-up.
    func testServerInfoNameMatchesManifestName() throws {
        let manifestURL = try locateManifest()
        let data = try Data(contentsOf: manifestURL)

        guard let manifest = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let manifestName = manifest["name"] as? String
        else {
            XCTFail("mcpb/manifest.json did not parse as object with a 'name' string")
            return
        }

        XCTAssertEqual(
            AppVersion.mcpServerName, manifestName,
            "serverInfo.name (AppVersion.mcpServerName=\"\(AppVersion.mcpServerName)\") must equal mcpb/manifest.json name (\"\(manifestName)\") so Claude Desktop can reconcile the running server against its extension id (#166)."
        )
    }

    /// #166 CONFIRMED ROOT CAUSE: a literal `&` (ampersand) in the manifest
    /// `display_name` makes Claude Desktop 1.18286.0's tool-injection layer
    /// silently drop the ENTIRE server from every conversation — handshake and
    /// `tools/list` still complete, so nothing surfaces in any log.
    ///
    /// Proven by single-variable intervention on the exact failing Desktop
    /// install (2026-07-03): with the 29-tool binary + manifest unchanged except
    /// `display_name` "macOS Calendar & Reminders" → "macOS Calendar and
    /// Reminders", the server flipped from dropped → injecting real EventKit
    /// data. Two earlier hypotheses (serverInfo.name mismatch; tool
    /// schema-depth / description-length / tool-count) were empirically refuted
    /// — they survived every test precisely because `display_name` was never the
    /// varied variable.
    ///
    /// `&` is the only character CONFIRMED to break injection; `<` and `>` are
    /// guarded alongside it as defense-in-depth (same XML/HTML metacharacter
    /// class, unverified) so this bug class cannot silently recur.
    func testDisplayNameHasNoXMLMetacharacters() throws {
        let manifestURL = try locateManifest()
        let data = try Data(contentsOf: manifestURL)

        guard let manifest = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let displayName = manifest["display_name"] as? String
        else {
            XCTFail("mcpb/manifest.json did not parse as object with a 'display_name' string")
            return
        }

        let forbidden = displayName.filter { "&<>".contains($0) }
        XCTAssertTrue(
            forbidden.isEmpty,
            "mcpb/manifest.json display_name (\"\(displayName)\") must not contain XML/HTML metacharacters \(Array("&<>")) — a literal `&` makes Claude Desktop 1.18286.0 silently drop the whole server from conversations (#166, confirmed root cause). Found: \(Array(forbidden))."
        )
    }

    /// PR #387 verify round 2 (#166 class): no served tool text carries an XML/HTML metacharacter.
    /// #166's Desktop silent drop was a literal `&` in `display_name`; tool text had none of `<`
    /// and `>` until a description quoted an id shape in brackets. Every tool description, every
    /// string in every input schema (property descriptions, enum values) and every manifest tool
    /// description is checked.
    func testServedToolTextHasNoXMLMetacharacters() throws {
        func strings(_ value: Value) -> [String] {
            switch value {
            case .string(let text): return [text]
            case .array(let items): return items.flatMap(strings)
            case .object(let fields): return fields.keys.map { $0 } + fields.values.flatMap(strings)
            default: return []
            }
        }
        var offending: [String] = []
        for tool in CheICalMCPServer.defineTools() {
            for text in [tool.description ?? ""] + strings(tool.inputSchema) where text.contains(where: { "&<>".contains($0) }) {
                offending.append("\(tool.name): \(text.prefix(80))")
            }
        }
        let manifest = try JSONSerialization.jsonObject(with: Data(contentsOf: try locateManifest())) as? [String: Any]
        for entry in manifest?["tools"] as? [[String: Any]] ?? [] {
            let text = entry["description"] as? String ?? ""
            if text.contains(where: { "&<>".contains($0) }) { offending.append("manifest \(entry["name"] ?? ""): \(text.prefix(80))") }
        }
        XCTAssertEqual(offending, [], "served tool text must not contain & < > (#166)")
    }

    /// #261: the create tools say that a save reported as an error but found saved succeeds, and
    /// that `store_differs` names the differing fields with the exact keys `NewObjectSave.Fields`
    /// compares; undo says its message names them. Both in defineTools() and in the manifest.
    /// #291 item 6: the keys are read from the list in the store_differs sentence and compared
    /// with the constants both ways, so a key missing from the list and a key the list adds both fail.
    func testCreateAndUndoDescriptionsNameTheStoreDiffersKeys() throws {
        let data = try Data(contentsOf: try locateManifest())
        let manifest = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let entries = manifest?["tools"] as? [[String: Any]] ?? []
        func declared(_ name: String) -> String { CheICalMCPServer.defineTools().first { $0.name == name }?.description ?? "" }
        func summary(_ name: String) -> String { entries.first { $0["name"] as? String == name }?["description"] as? String ?? "" }
        for (name, keys) in [("create_reminder", NewObjectSave.reminderFieldNames), ("create_calendar", NewObjectSave.listFieldNames)] {
            for (place, text) in [("defineTools()", declared(name)), ("mcpb/manifest.json", summary(name))] {
                XCTAssertEqual(Self.storeDiffersKeys(in: text), keys, "\(place) \(name): \(text)")
            }
        }
        // #291 item 5: a retried create's duplicate check may not match an item the store holds
        // differently, so every create that can answer store_differs warns of a second copy.
        let warning = "again with the same parameters may make a second copy"
        for name in ["create_reminder", "create_reminders_batch", "create_calendar"] {
            XCTAssertTrue(declared(name).contains("store_differs") && declared(name).contains("note"), "defineTools() \(name)")
            XCTAssertTrue(summary(name).contains("store_differs"), "mcpb/manifest.json \(name): \(summary(name))")
            for (place, text) in [("defineTools()", declared(name)), ("mcpb/manifest.json", summary(name))] {
                XCTAssertTrue(text.contains(warning), "\(place) \(name): \(text)")
            }
        }
        XCTAssertTrue(declared("undo").contains("names those fields"), declared("undo"))
        XCTAssertTrue(summary("undo").contains("names the fields"), summary("undo"))
    }

    /// The keys listed after "store_differs lists their keys, from ": backticked names joined by
    /// ", " or " and ", up to the first other text. Nil without that sentence.
    static func storeDiffersKeys(in text: String) -> [String]? {
        guard let start = text.range(of: "store_differs lists their keys, from ") else { return nil }
        var rest = text[start.upperBound...]
        var keys: [String] = []
        while rest.hasPrefix("`"), let close = rest.dropFirst().firstIndex(of: "`") {
            keys.append(String(rest[rest.index(after: rest.startIndex)..<close]))
            rest = rest[rest.index(after: close)...]
            guard let separator = [", ", " and "].first(where: { rest.hasPrefix($0) && rest.dropFirst($0.count).hasPrefix("`") }) else { break }
            rest = rest.dropFirst(separator.count)
        }
        return keys
    }

    func testTheKeyListReaderStopsAtTheEndOfTheList() {
        XCTAssertEqual(Self.storeDiffersKeys(in: "x store_differs lists their keys, from `a`, `b c` and `d`, and note says `e`."), ["a", "b c", "d"])
        XCTAssertEqual(Self.storeDiffersKeys(in: "store_differs lists their keys, from `a` and `b`, and `c`"), ["a", "b"])
        XCTAssertNil(Self.storeDiffersKeys(in: "store_differs names `a`"))
    }

    /// #377 verify: the undo of a series created here whose first occurrence was deleted later is
    /// refused for good, so both places a client reads about undo list it where discard_id is the
    /// only choice.
    func testUndoDescriptionsNameTheSeriesWhoseFirstOccurrenceWasDeleted() throws {
        let data = try Data(contentsOf: try locateManifest())
        let manifest = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let entries = manifest?["tools"] as? [[String: Any]] ?? []
        let declared = CheICalMCPServer.defineTools().first { $0.name == "undo" }?.description ?? ""
        let summary = entries.first { $0["name"] as? String == "undo" }?["description"] as? String ?? ""
        XCTAssertTrue(declared.contains("or a series whose rule was shortened or whose first occurrence was deleted later)"), declared)
        XCTAssertTrue(summary.contains("a series created here whose first occurrence was deleted later is refused until the user discards it"), summary)
    }

    /// #231: `alarms[].minutes_before` flips EventKit's sign (EventKit: negative =
    /// before), so both places a client first reads about the field state the sign.
    func testReminderReadToolsStateTheSignOfMinutesBefore() throws {
        let sign = "positive = before the due date, negative = after"
        let data = try Data(contentsOf: try locateManifest())
        let manifest = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let entries = manifest?["tools"] as? [[String: Any]] ?? []
        for name in ["list_reminders", "search_reminders"] {
            let declared = CheICalMCPServer.defineTools().first { $0.name == name }?.description ?? ""
            XCTAssertTrue(declared.contains(sign), "defineTools() \(name): \(declared)")
            let summary = entries.first { $0["name"] as? String == name }?["description"] as? String ?? ""
            XCTAssertTrue(summary.contains(sign), "mcpb/manifest.json \(name): \(summary)")
        }
    }

    /// #332: the five range reads state the read bound, when it applies and its rate, in
    /// defineTools() and in the manifest; the two with an output default state that too, each with
    /// its own rows and where `default_limit` sits; the numbers are the constants.
    func testRangeReadToolsStateTheReadBound() throws {
        let data = try Data(contentsOf: try locateManifest())
        let manifest = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let entries = manifest?["tools"] as? [[String: Any]] ?? []
        func declared(_ name: String) -> String { CheICalMCPServer.defineTools().first { $0.name == name }?.description ?? "" }
        func summary(_ name: String) -> String { entries.first { $0["name"] as? String == name }?["description"] as? String ?? "" }
        XCTAssertEqual(EventRangeQuery.maxEventsRead, 200_000)
        XCTAssertEqual(EventRangeQuery.defaultWideOutput, 500)
        XCTAssertEqual(EventRangeQuery.wideRangeDays, 1462)
        for name in ["list_events", "search_events", "check_conflicts", "find_duplicate_events", "delete_events_batch"] {
            XCTAssertTrue(declared(name).contains("1462 days"), "defineTools() \(name)")
            XCTAssertFalse(declared(name).contains("1461 days"), "defineTools() \(name)")
            XCTAssertTrue(declared(name).contains("about 200,000 event occurrences (about 2,000 a year over 100 years"), "defineTools() \(name): \(declared(name))")
            XCTAssertTrue(summary(name).contains("about 200,000 occurrences (about 2,000 a year over 100 years)"), "mcpb/manifest.json \(name): \(summary(name))")
            XCTAssertTrue(summary(name).contains("1462 days"), "mcpb/manifest.json \(name): \(summary(name))")
            XCTAssertFalse(summary(name).contains("1461 days"), "mcpb/manifest.json \(name): \(summary(name))")
            XCTAssertFalse(declared(name).contains("20,000 "), name)
        }
        for name in ["list_events", "search_events"] {
            XCTAssertTrue(declared(name).contains("limit does not lift it"), "defineTools() \(name)")
            XCTAssertTrue(declared(name).contains("truncated: true whenever fewer events are returned than event_count, a limit's cut included; event_count is still the total"), "defineTools() \(name): \(declared(name))")
            XCTAssertFalse(declared(name).contains("replaces the 500"), name)
            XCTAssertTrue(summary(name).contains("without limit at most 500 events are returned"), "mcpb/manifest.json \(name): \(summary(name))")
            XCTAssertTrue(summary(name).contains("truncated: true when fewer events are returned than event_count"), "mcpb/manifest.json \(name): \(summary(name))")
            let schema = "\(String(describing: CheICalMCPServer.defineTools().first { $0.name == name }?.inputSchema))"
            XCTAssertTrue(schema.contains("except over a range longer than 1462 days: at most 500"), "limit of \(name)")
            XCTAssertTrue(schema.contains("A limit does not lift the read bound"), "limit of \(name)")
        }
        XCTAssertTrue(declared("list_events").contains("the first in the requested sort, with metadata.default_limit"), declared("list_events"))
        XCTAssertTrue(declared("search_events").contains("Any such cut, on any range, keeps the events closest to today, sorted by start, and says so in truncation_note"), declared("search_events"))
        let searchSchema = "\(String(describing: CheICalMCPServer.defineTools().first { $0.name == "search_events" }?.inputSchema))"
        XCTAssertTrue(searchSchema.contains("Maximum number of events to return, at most 10000: those closest to today, sorted by start"), searchSchema)
        XCTAssertTrue(declared("search_events").contains("With only start_date or only end_date the other side stays two years from today, so such a range can be longer than 1462 days"), declared("search_events"))
        XCTAssertTrue(summary("search_events").contains("those closest to today"), summary("search_events"))
        // Only different calendars are compared, so one calendar is not a way out.
        XCTAssertTrue(declared("find_duplicate_events").contains("naming fewer calendars in calendar_names, at least two"), declared("find_duplicate_events"))
        XCTAssertFalse(declared("find_duplicate_events").contains("not reported"), "#437: such a name is refused now")
        XCTAssertTrue(declared("delete_events_batch").contains("give both after_date and before_date, at most 1460 days apart"), declared("delete_events_batch"))
    }

    /// #434: the five tools that take `recurrence` say that any other key is refused.
    func testRecurrenceToolsStateThatUnknownKeysAreRefused() throws {
        let data = try Data(contentsOf: try locateManifest())
        let manifest = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let entries = manifest?["tools"] as? [[String: Any]] ?? []
        for name in ["create_event", "create_events_batch", "update_event", "create_reminder", "update_reminder"] {
            let schema = "\(String(describing: CheICalMCPServer.defineTools().first { $0.name == name }?.inputSchema))"
            XCTAssertTrue(schema.contains("so a misspelled bound cannot leave the series open-ended"), "defineTools() \(name)")
            let summary = entries.first { $0["name"] as? String == name }?["description"] as? String ?? ""
            XCTAssertTrue(summary.contains("unknown recurrence keys"), "mcpb/manifest.json \(name): \(summary)")
        }
    }

    /// #437: find_duplicate_events says what it does with calendar_names and what calendars_checked is.
    func testFindDuplicateEventsDescribesItsCalendars() throws {
        let data = try Data(contentsOf: try locateManifest())
        let manifest = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let entries = manifest?["tools"] as? [[String: Any]] ?? []
        let tool = CheICalMCPServer.defineTools().first { $0.name == "find_duplicate_events" }
        let declared = tool?.description ?? ""
        XCTAssertTrue(declared.contains("A name that matches no calendar, or fewer than two calendars, is refused and nothing is returned"), declared)
        XCTAssertTrue(declared.contains("calendars_checked lists the calendars read"), declared)
        XCTAssertTrue(declared.contains("Each side of a pair gives calendar and calendar_source"), declared)
        let schema = "\(String(describing: tool?.inputSchema))"
        XCTAssertTrue(schema.contains("matched as the other tools match them"), schema)
        XCTAssertTrue(schema.contains("A name two accounts share reads both"), schema)
        XCTAssertTrue(schema.contains("not a label from calendars_checked"), schema)
        let summary = entries.first { $0["name"] as? String == "find_duplicate_events" }?["description"] as? String ?? ""
        XCTAssertTrue(summary.contains("calendar_names that match nothing, or fewer than two calendars, are refused"), summary)
    }

    func testAllDayToolsDescribeSkippedMidnight() throws {
        let phrases = [
            "copy_event": "Copy refuses recognized skipped-midnight all-day pairs that can widen the event (#568).",
            "move_events_batch": "A split or fallback copy refuses recognized skipped-midnight all-day pairs that can widen the event (#568).",
            "list_events": "The server corrects recognized all-day pairs for floating events and events whose time zone matches the process time zone. display_timezone controls rendering. Range membership uses the stored dates.",
            "list_events_quick": "Quick ranges use stored dates for membership. The server corrects recognized pairs for floating all-day events and all-day events in the process time zone. display_timezone controls rendering.",
            "search_events": "Event search matches stored dates. The response corrects recognized all-day pairs for events without a time zone or with the process time zone. display_timezone controls rendering.",
            "check_conflicts": "Conflict checks use stored dates for overlap. The reply corrects recognized all-day pairs only for floating events and events with the process time zone.",
            "find_duplicate_events": "Duplicate matching and response dates use the stored event dates.",
            "delete_events_batch": "Dry-run rows correct recognized all-day pairs for events with no time zone or with the process time zone. Selection and deletion use the stored dates. The corrected dates in a row can fall outside the searched range.",
            "create_event": "An all-day start_time or end_time given as YYYY-MM-DD uses the first instant of that day if the server process time zone skips its midnight.",
            "create_events_batch": "Each all-day item's date-only endpoints can use the first instant of a day whose midnight the server process time zone skips. Similar-event hints show stored dates.",
            "update_event": "A date-only endpoint can use the first instant of a day whose midnight the server process time zone skips when the resulting event is all-day. An existing all-day event in another time zone refuses endpoints that need this fallback. An event that stays all-day uses the corrected pair for planning when it is floating or its zone matches the process zone, including equivalent aliases. occurrence_start shows the stored start of the matched occurrence."
        ]
        for (name, phrase) in phrases {
            let tool = try descriptions(of: name)
            XCTAssertEqual(tool.declared.components(separatedBy: phrase).count, 2, "defineTools() \(name)")
            XCTAssertEqual(tool.summary.components(separatedBy: phrase).count, 2, "mcpb/manifest.json \(name)")
        }
    }

    func testManifestEndsTheUndoSentenceBeforeTheAllDayCopyRefusal() throws {
        let copy = try descriptions(of: "copy_event")
        XCTAssertTrue(copy.summary.contains("unless the copy was changed since then. Copy refuses recognized"))
        let move = try descriptions(of: "move_events_batch")
        XCTAssertTrue(move.summary.contains("recorded for undo. A split or fallback copy refuses recognized"))
    }

    /// #240: the three event read tools name `alarms` and its sign, in defineTools() and in the
    /// manifest, as the reminder read tools do (#231).
    func testEventReadToolsDescribeAlarms() throws {
        let sign = "positive = before the start, negative = after"
        // PR #410 verify round 1: an occurrence edited on its own reports its own alarms.
        let occurrence = "An occurrence reports the series' alarms unless it was edited on its own."
        let data = try Data(contentsOf: try locateManifest())
        let manifest = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let entries = manifest?["tools"] as? [[String: Any]] ?? []
        // check_conflicts formats its events with formatEventDict too (verify round 1).
        for name in ["list_events", "list_events_quick", "search_events", "check_conflicts"] {
            let declared = CheICalMCPServer.defineTools().first { $0.name == name }?.description ?? ""
            XCTAssertTrue(declared.contains(sign), "defineTools() \(name): \(declared)")
            XCTAssertTrue(declared.contains("event lists its time-based alarms as alarms"), "defineTools() \(name)")
            XCTAssertTrue(declared.contains("location alarms are not listed"), "defineTools() \(name)")
            XCTAssertTrue(declared.contains(occurrence), "defineTools() \(name)")
            XCTAssertFalse(declared.contains("occurrences all report the series' alarms"), "defineTools() \(name)")
            let summary = entries.first { $0["name"] as? String == name }?["description"] as? String ?? ""
            XCTAssertTrue(summary.contains(sign), "mcpb/manifest.json \(name): \(summary)")
        }
        for name in ["list_events", "list_events_quick", "search_events"] {
            let declared = CheICalMCPServer.defineTools().first { $0.name == name }?.description ?? ""
            XCTAssertTrue(declared.contains("Outside detail_level summary each event lists its time-based alarms as alarms"), name)
        }
    }

    /// PR #410 verify round 1: the `fields` description of each event listing tool lists every
    /// field `fields` accepts (`InputValidation.validEventFields`, `id` always included), so a new
    /// field cannot be left out of it.
    func testEventFieldsDescriptionsListEveryValidField() throws {
        for name in ["list_events", "search_events", "list_events_quick"] {
            let schema = try XCTUnwrap(CheICalMCPServer.defineTools().first { $0.name == name }?.inputSchema.objectValue)
            let fields = try XCTUnwrap(schema["properties"]?.objectValue?["fields"]?.objectValue?["description"]?.stringValue, name)
            let listed = try XCTUnwrap(fields.components(separatedBy: "Available: ").last, name)
            let names = Set(listed.trimmingCharacters(in: CharacterSet(charactersIn: ". ")).components(separatedBy: ", "))
            XCTAssertEqual(names, InputValidation.validEventFields.subtracting(["id"]), "\(name): \(fields)")
        }
    }

    /// #241: both reminder read tools name `item_timezone` (the reminder's own zone, null when
    /// floating) and say what `timezone` names, in defineTools() and in the manifest.
    func testReminderReadToolsDescribeItemTimezone() throws {
        let data = try Data(contentsOf: try locateManifest())
        let manifest = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let entries = manifest?["tools"] as? [[String: Any]] ?? []
        for name in ["list_reminders", "search_reminders"] {
            let declared = CheICalMCPServer.defineTools().first { $0.name == name }?.description ?? ""
            XCTAssertTrue(declared.contains("item_timezone (the reminder's own time zone; null when floating)"), "defineTools() \(name): \(declared)")
            XCTAssertTrue(declared.contains("timezone is the host time zone, the zone of the *_local strings"), "defineTools() \(name): \(declared)")
            let summary = entries.first { $0["name"] as? String == name }?["description"] as? String ?? ""
            XCTAssertTrue(summary.contains("item_timezone (the reminder's own time zone, null when floating)"), "mcpb/manifest.json \(name): \(summary)")
        }
    }

    /// #386: the four event read tools name `item_timezone` (the event's own zone, null when
    /// floating) and say what `timezone` is, in defineTools() and in the manifest; the
    /// `detail_level` summary list and the `fields` list name the field too.
    func testEventReadToolsDescribeItemTimezone() throws {
        let data = try Data(contentsOf: try locateManifest())
        let manifest = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let entries = manifest?["tools"] as? [[String: Any]] ?? []
        let tools = CheICalMCPServer.defineTools()
        for name in ["list_events", "search_events", "list_events_quick", "check_conflicts"] {
            let tool = tools.first { $0.name == name }
            let declared = tool?.description ?? ""
            XCTAssertTrue(declared.contains("item_timezone (the event's own time zone; null when floating, all-day events included)"), "defineTools() \(name): \(declared)")
            XCTAssertTrue(declared.contains("timezone is the event's time zone, or the host time zone when the event is floating"), "defineTools() \(name): \(declared)")
            let summary = entries.first { $0["name"] as? String == name }?["description"] as? String ?? ""
            XCTAssertTrue(summary.contains("item_timezone (the event's own time zone, null when floating)"), "mcpb/manifest.json \(name): \(summary)")
            guard name != "check_conflicts" else { continue }
            let schema = "\(String(describing: tool?.inputSchema))"
            XCTAssertTrue(schema.contains("end_date_local, timezone, item_timezone, is_all_day, calendar — plus location when set"), "detail_level of \(name)")
            XCTAssertTrue(schema.contains("Available: title, start_date, start_date_local, end_date, end_date_local, timezone, item_timezone, is_all_day,"), "fields of \(name)")
        }
    }

    /// #383 verify: update_event's occurrence_date says which zone it is read in, for both forms,
    /// and the floating case; the description of the tool names occurrence_start; the manifest too.
    func testUpdateEventDescribesTheOccurrenceDateZone() throws {
        let tool = CheICalMCPServer.defineTools().first { $0.name == "update_event" }
        let schema = "\(String(describing: tool?.inputSchema))"
        XCTAssertTrue(schema.contains("Without an offset it is read in the event's current time zone, not in timezone (the zone the event gets); with an offset it is used as given, and its day is taken in the event's current time zone too. A floating or all-day series uses this Mac's time zone."), schema)
        XCTAssertTrue((tool?.description ?? "").contains("adds occurrence_start, the start of the occurrence occurrence_date matched"), tool?.description ?? "")
        let data = try Data(contentsOf: try locateManifest())
        let manifest = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let entries = manifest?["tools"] as? [[String: Any]] ?? []
        let summary = entries.first { $0["name"] as? String == "update_event" }?["description"] as? String ?? ""
        XCTAssertTrue(summary.contains("occurrence_start for the occurrence occurrence_date matched"), summary)
    }

    /// #564: all_day true on one timed occurrence is refused; the parameter and the manifest say so.
    func testUpdateEventSaysOneTimedOccurrenceIsNotMadeAllDay() throws {
        let tool = CheICalMCPServer.defineTools().first { $0.name == "update_event" }
        let schema = "\(String(describing: tool?.inputSchema))"
        let phrase = "true on one occurrence that is timed (span 'this', through occurrence_date or the occurrence's own identifier) is refused and writes nothing (#564)"
        XCTAssertEqual(SourcePins.ranges(of: phrase, in: schema).count, 1, schema)
        XCTAssertTrue(schema.contains("an occurrence asked to be all-day on one day was stored over two days, from the day before, and answered updated; the cause is not known yet."), schema)
        let data = try Data(contentsOf: try locateManifest())
        let manifest = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let entries = manifest?["tools"] as? [[String: Any]] ?? []
        let summary = entries.first { $0["name"] as? String == "update_event" }?["description"] as? String ?? ""
        XCTAssertEqual(SourcePins.ranges(of: "all_day true on one timed occurrence (span this; stored a day early over two days on iCloud, #564)", in: summary).count, 1, summary)
    }

    /// #416: the writes refused through the identifier of an occurrence edited on its own say when,
    /// in both places a client reads about them, and update_event lists the cases that change the
    /// id as they were measured.
    func testTheWritesRefusedThroughAnOccurrenceIdentifierSaySo() throws {
        let update = try descriptions(of: "update_event")
        XCTAssertTrue(update.declared.contains("in four cases only"), update.declared)
        // #428 verify r1: the series' id reaching its first edited occurrence is the fourth case.
        XCTAssertTrue(update.declared.contains("span 'all' through the series' identifier, when the series' first occurrence was edited on its own and still starts at its original time, or was deleted with the first occurrence left edited on its own, goes through that occurrence's identifier and answers it after the save as occurrence_id"), update.declared)
        XCTAssertFalse(update.declared.contains("a known behavior"), update.declared)
        XCTAssertTrue(update.declared.contains("span 'all' with the identifier of an occurrence edited on its own would split the series while an earlier occurrence remains, so it is then refused and writes nothing (#416)"), update.declared)
        XCTAssertTrue(update.declared.contains("the first occurrence left, after the first was deleted"), update.declared)
        XCTAssertFalse(update.declared.contains("Use occurrence_id only with span 'this'"), update.declared)
        XCTAssertTrue(update.declared.contains("A series whose first occurrence was deleted has no whole-series update unless its first occurrence left was edited on its own (#326)."), update.declared)
        XCTAssertTrue(update.declared.contains("With span 'all' or 'future' through such an identifier, and with span 'all' through the series' identifier in the shape just named, title, notes, location and recurrence can be written (not recurrence with span 'all' after the series' first occurrence was deleted, through either identifier); start_time, end_time, all_day true, alarms, timezone, url and structured_location only in the shapes that were measured, which the refusal lists"), update.declared)
        XCTAssertTrue(update.declared.contains("all_day true there cannot be turned back through that identifier."), update.declared)
        XCTAssertTrue(update.declared.contains("On a series that has started, these routes take the started-series rules below (#451), as the series' identifier goes through that occurrence's own; timezone among them (#478)."), "after #471: \(update.declared)")
        XCTAssertFalse(update.declared.contains("refused once the series has started"), "the #428 refusal gave way to #451's rules: \(update.declared)")
        XCTAssertTrue(update.declared.contains("one field per call, or start_time with end_time, as a new time of day on the same date;"), "verify r2: \(update.declared)")
        XCTAssertFalse(update.declared.contains("while it has the series' time, length and day"), "verify r1: wider than what was measured: \(update.declared)")
        XCTAssertTrue(update.declared.contains("A title, notes or location the occurrence already holds is refused too, as it would reach no other occurrence, and so is a write that would start a new series from an occurrence holding its own location or alarms."), update.declared)
        XCTAssertFalse(update.declared.contains("recurrence, clear_recurrence"), update.declared)
        XCTAssertTrue(update.declared.contains("With span 'this' or 'future' occurrence_date must be that occurrence's day."), update.declared)
        XCTAssertFalse(update.declared.contains("with any span"), update.declared)
        XCTAssertTrue(update.summary.contains("with span all or future through it title, notes, location and recurrence can be written, dates and a few others only in the measured shapes the refusal lists"), update.summary)
        XCTAssertTrue(update.summary.contains("span all through the series' id goes through its first occurrence when that one was edited on its own, with occurrence_id"), update.summary)
        XCTAssertFalse(update.declared.contains("the series' earliest occurrence"), update.declared)
        XCTAssertTrue(update.summary.contains("span all through an occurrence edited on its own is refused while an earlier occurrence remains"), update.summary)
        let single = try descriptions(of: "delete_event")
        XCTAssertTrue(single.declared.contains("With span 'this' or 'future' through such an identifier occurrence_date must be that occurrence's day."), single.declared)
        // #428 verify r1: that delete cannot be undone, and the description no longer promises it.
        XCTAssertTrue(single.declared.contains("the response adds occurrence_id and undo_note, as that delete cannot be undone."), single.declared)
        XCTAssertTrue(single.declared.contains("(that case, or span 'all' outside the shape named above) recreates the series"), single.declared)
        XCTAssertTrue(single.summary.contains("span all through the series' id deletes from its first occurrence when that one was edited on its own, which cannot be undone"), single.summary)
        XCTAssertTrue(single.declared.contains("Span 'all' through the identifier of an occurrence edited on its own would delete that occurrence only, so it is refused and deletes nothing while another occurrence remains (#416)"), single.declared)
        XCTAssertTrue(single.summary.contains("span all through an occurrence edited on its own is refused while another occurrence remains"), single.summary)
        let batch = try descriptions(of: "delete_events_batch")
        XCTAssertTrue(batch.declared.contains("By event_ids, span all through the identifier of an occurrence edited on its own would delete that occurrence only, so while another occurrence the call does not name remains that row is refused, in the dry run too, and the other rows go on (#416)"), batch.declared)
        XCTAssertTrue(batch.summary.contains("span all through an occurrence edited on its own is refused for that row while another occurrence remains"), batch.summary)
        // By date range the same row is refused (#427).
        XCTAssertTrue(batch.declared.contains("By date range, with span all, an occurrence edited on its own is refused the same way, in the dry run too, while another occurrence of its series is not listed (#427)."), batch.declared)
        // #427 cluster verify: a listed series takes its edited occurrence.
        XCTAssertTrue(batch.declared.contains("When the series' own identifier is listed too and its row deletes on its own, an occurrence whose id has a /RID= part is left to that row, which deletes the series with it; otherwise the occurrence's row runs first, as by event_ids."), batch.declared)
    }

    /// #267: a bare `YYYY-MM-DD` due_date writes a date-only reminder, and a date-only update also
    /// removes absolute-date alarms; both places a client reads about the three writers say so.
    func testReminderWritersDescribeTheBareDateForm() throws {
        let data = try Data(contentsOf: try locateManifest())
        let manifest = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let entries = manifest?["tools"] as? [[String: Any]] ?? []
        func declared(_ name: String) -> String { CheICalMCPServer.defineTools().first { $0.name == name }?.description ?? "" }
        func summary(_ name: String) -> String { entries.first { $0["name"] as? String == name }?["description"] as? String ?? "" }
        for name in ["create_reminder", "create_reminders_batch", "update_reminder"] {
            for (place, text) in [("defineTools()", declared(name)), ("mcpb/manifest.json", summary(name))] {
                XCTAssertTrue(text.contains("YYYY-MM-DD") && text.contains("date-only"), "\(place) \(name): \(text)")
            }
        }
        XCTAssertTrue(declared("update_reminder").contains("absolute-date alarms are removed"), declared("update_reminder"))
        XCTAssertTrue(summary("update_reminder").contains("removes absolute-date alarms"), summary("update_reminder"))
    }

    /// #247 (maintainer decision, 2026-10-07): a redo entry that writes nothing is answered once and
    /// then removed from the redo history, so both places a client reads about `redo` say so, and
    /// neither still says the entry stays.
    func testRedoDescriptionsSayAnEntryThatWritesNothingIsRemoved() throws {
        let removed = "removed from the redo history"
        let data = try Data(contentsOf: try locateManifest())
        let manifest = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let entries = manifest?["tools"] as? [[String: Any]] ?? []
        let declared = CheICalMCPServer.defineTools().first { $0.name == "redo" }?.description ?? ""
        let summary = entries.first { $0["name"] as? String == "redo" }?["description"] as? String ?? ""
        for (place, text) in [("defineTools()", declared), ("mcpb/manifest.json", summary)] {
            XCTAssertTrue(text.contains(removed), "\(place) redo: \(text)")
            XCTAssertFalse(text.contains("stays on top") || text.contains("as it was") || text.contains("as they were"),
                           "\(place) redo: \(text)")
        }
    }

    /// #295 (coordinator applied the diagnosis default A, 2026-11-05): redo staying
    /// instruction-only for creates, deletes, updates and moves is the design, not a gap, and both
    /// places a client reads about `redo` say so. Choosing to replay writes later is a contract
    /// change (Spectra), which this pin makes visible.
    func testRedoDescriptionsSayInstructionOnlyIsTheDesign() throws {
        let design = "does not replay a create, delete, update or move"
        let data = try Data(contentsOf: try locateManifest())
        let manifest = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let entries = manifest?["tools"] as? [[String: Any]] ?? []
        let declared = CheICalMCPServer.defineTools().first { $0.name == "redo" }?.description ?? ""
        let summary = entries.first { $0["name"] as? String == "redo" }?["description"] as? String ?? ""
        for (place, text) in [("defineTools()", declared), ("mcpb/manifest.json", summary)] {
            XCTAssertTrue(text.contains(design) && text.contains("by design"), "\(place) redo: \(text)")
        }
    }

    /// PR #282 round 3, finding 4: the `undo` description and its manifest summary are edited by
    /// #242 (PR #277), #244 (PR #278) and #248 (PR #282), each one line, so a merge that drops one
    /// clause passes every other test. Each clause is pinned in both places a client reads it; the
    /// phrasing may differ between them, the fact may not go.
    func testUndoDescriptionsKeepEveryClause() throws {
        // `summary` is nil for a clause the manifest summary does not carry: the summary is short,
        // and the error counts are named only in the description (PR #282 round 4, findings 5, 10).
        let clauses: [(what: String, declared: String, summary: String?)] = [
            ("#242: a reminder's recorded list not found",
             "the reminder list it restores into is not found under its recorded identifier",
             "a reminder's recorded list is not found"),
            ("#242: giving up a delete_reminder undo loses the reminder",
             "giving up the undo of a delete_reminder loses the deleted reminder",
             "discarding a delete_reminder undo loses the deleted reminder"),
            ("#244: a batch holding a never-restorable delete is refused whole and its entry discarded",
             "a delete_events_batch that holds such a delete (refused before any of its events is restored)",
             "a batch holding one that did not is refused before any write and its entry discarded"),
            ("#244: a deleted occurrence comes back as a one-off event",
             "Undo of a delete of one occurrence restores it as a one-off event",
             "a deleted occurrence comes back as a one-off event"),
            ("#244 (#285): a series deleted whole comes back from its rules with its exceptions restored",
             "undo of a whole-series delete (delete_event span future from the first occurrence, or span all) recreates the series from its rules and then restores its exceptions inside the checked window",
             "a series deleted whole comes back from its rules with its exceptions inside the checked window (at most four years, around the time of the delete; for a count, also the four years from its first occurrence) restored"),
            ("#261: a single delete_reminder undo names the fields the store holds differently (the batch clause follows)",
             "the message names those fields and asks to check the reminder.",
             "when a delete_reminder undo recreates a reminder the store then holds differently, the message names the fields"),
            ("#248 (#261): a batch undo names the first five restored reminders whose store differs, then counts, finished or part-way",
             "A batch undo, whether it finishes or stops part-way, names the first five restored reminders whose store holds fields differently, with their fields, then says how many more.",
             "a batch undo names the first five restored reminders whose store holds fields differently, then how many more, also when it stops part-way;"),
            ("#236, #244, #273: the count of refusals that discard the record",
             "Six refusals discard the record instead",
             nil),
            ("#273: undo reverts the most recent recorded operation",
             "Undo the most recent recorded calendar or reminder operation",
             "Undo the most recent recorded operation"),
            ("#273: a calendar operation is recorded, refused and discarded, so the next undo reverts the operation before it",
             "a create_calendar, update_calendar or delete_calendar, which undo never reverts (its entry is recorded so that undo does not revert an older operation in its place; once it is discarded, the next undo reverts the operation recorded before it)",
             "create_calendar, update_calendar and delete_calendar are recorded but never undone: their undo is refused and the entry discarded, so the next undo reverts the operation recorded before it"),
            ("#248: a batch undo is refused before any write, its entry kept, for a missing or read-only calendar or list",
             "is refused before any write, its record kept whole, when the calendar or list of any of its items is missing or read-only",
             "a batch undo is refused before any write, its entry kept, when an item's calendar or list is missing or read-only"),
            ("#248: the refusal counts the items",
             "the error counts the items this stops and those whose calendar or list is in place",
             nil),
            ("#248: giving up a batch undo drops every item",
             "giving up that undo with discard_id drops every item of the entry",
             "discarding it drops every item of the batch"),
            ("#287: restore_available restores the items whose calendar or list is in place and keeps the others",
             "Called with restore_available set to true (ask the user first), such a batch instead restores the items whose calendar or list is in place and keeps an entry of only the others, under the same id",
             "called with restore_available (ask the user first), such a batch undo instead restores the items whose calendar or list is in place and keeps an entry of only the others under the same id"),
            ("#248: a batch undo that fails part-way keeps only the items not yet restored",
             "A batch undo that fails part-way keeps only the items not yet restored.",
             "a batch undo that fails part-way keeps only the items not yet restored;"),
            ("#269: an event's recorded calendar not found, the record kept",
             "The undo of a delete_event, an update_event or a move of an event is refused the same way, its record kept, when the calendar it restores into is not found under its recorded identifier (judged after a Calendar access check and one re-read of the calendars, which can still show an older view); the error names the event, not the calendar or its account",
             "likewise when an event's recorded calendar is not found"),
            ("#269: a missing calendar is refused before the repeats-now discard, the record kept",
             "an update_event or a move of a one-off event that repeats or is an edited occurrence by the time of the undo (revert either in Calendar if wanted; the calendar it restores into is read first, so when that calendar is missing the missing-calendar refusal comes first and the record is kept)",
             nil),
            ("#269: giving up a delete_event undo loses the event",
             "giving up the undo of a delete_event loses the deleted event",
             "discarding a delete_event undo loses the deleted event"),
        ]
        let (declared, summary) = try descriptions(of: "undo")
        // Round 7, findings 4, 8, 12, 13: after the five-entry cap no text may say a batch undo names
        // "each" such reminder.
        XCTAssertFalse(declared.contains("names each") || summary.contains("names each"), declared + summary)
        // Round 5, finding 17: the client-facing text does not describe a member being dropped. One
        // member's write can throw a permanent error, a series whose exceptions restore failed and
        // whose compensating delete failed too (`SeriesExceptionsUndo.restoreFailure`; spec scenario
        // "Batch undo fails part-way", #542); the tool text does not say "no retry can restore".
        XCTAssertFalse(declared.contains("no retry can restore") || summary.contains("no retry can restore"), declared + summary)
        for clause in clauses {
            XCTAssertTrue(declared.contains(clause.declared), "defineTools() undo lost \(clause.what): \(declared)")
            if let pinned = clause.summary {
                XCTAssertTrue(summary.contains(pinned), "mcpb/manifest.json undo lost \(clause.what): \(summary)")
            }
        }
    }

    /// The same for the batch deletes whose undo is a batch record (#185, #243): what one undo
    /// restores, the #244 refusal (events), and #248's refusal and its discard cost (finding 16).
    func testBatchDeleteDescriptionsSayWhatTheirUndoRefusesAndWhatGivingUpCosts() throws {
        let clauses: [(tool: String, clause: String)] = [
            ("delete_events_batch", "comes back as a one-off event"),
            ("delete_events_batch", "holding a span 'future' delete that delete_event's undo would refuse is refused before any of its events is restored"),
            ("delete_events_batch", "when the calendar of any of its events is missing or read-only"),
            ("delete_events_batch", "giving up that undo with discard_id drops every event of the batch"),
            ("delete_reminders_batch", "one undo recreates every reminder it deleted"),
            ("delete_reminders_batch", "when the list of any of its reminders is missing or read-only"),
            ("delete_reminders_batch", "giving up that undo with discard_id drops every reminder of the call"),
            ("cleanup_completed_reminders", "One undo recreates every reminder it deleted"),
            ("cleanup_completed_reminders", "when the list of any of its reminders is missing or read-only"),
            ("cleanup_completed_reminders", "giving up that undo with discard_id drops every reminder of the call"),
        ]
        for (tool, clause) in clauses {
            let declared = try descriptions(of: tool).declared
            XCTAssertTrue(declared.contains(clause), "defineTools() \(tool) lost: \(clause)\n\(declared)")
        }
        // The manifest summaries say it too, shorter (PR #282 round 4, findings 4, 16).
        let summaries: [(tool: String, clause: String)] = [
            ("delete_events_batch", "the undo is refused before any write, and its entry kept, when an event's calendar is missing or read-only, and discarding it then drops every event"),
            ("delete_reminders_batch", "the undo is refused before any write, and its entry kept, when a reminder's list is missing or read-only, and discarding it then drops every reminder"),
            ("cleanup_completed_reminders", "the undo is refused before any write, and its entry kept, when a reminder's list is missing or read-only, and discarding it then drops every reminder"),
        ]
        for (tool, clause) in summaries {
            let summary = try descriptions(of: tool).summary
            XCTAssertTrue(summary.contains(clause), "mcpb/manifest.json \(tool) lost: \(clause)\n\(summary)")
        }
    }

    /// #273: the calendar tools say their undo is refused and what the next undo then reverts, and
    /// a plain copy says its undo deletes the copy; in both places a client reads them.
    func testCalendarToolsAndCopyEventSayWhatTheirUndoDoes() throws {
        let clauses: [(tool: String, declared: String, summary: String)] = [
            ("create_calendar", "undo of it is refused and its entry discarded", "undo is refused"),
            ("update_calendar", "undo of it is refused and its entry discarded", "undo is refused"),
            ("delete_calendar", "not undoable: it deletes every event or reminder in the calendar", "cannot be undone"),
            ("delete_calendar", "undo of it is refused and its entry discarded", "undo is refused"),
            ("copy_event", "undo of a copy deletes the copy", "undo deletes the copy"),
        ]
        for clause in clauses {
            let (declared, summary) = try descriptions(of: clause.tool)
            XCTAssertTrue(declared.contains(clause.declared), "defineTools() \(clause.tool) lost: \(clause.declared)\n\(declared)")
            XCTAssertTrue(summary.contains(clause.summary), "mcpb/manifest.json \(clause.tool) lost: \(clause.summary)\n\(summary)")
        }
        for tool in ["create_calendar", "update_calendar", "delete_calendar"] {
            let (declared, summary) = try descriptions(of: tool)
            for (place, text) in [("defineTools()", declared), ("mcpb/manifest.json", summary)] {
                XCTAssertTrue(text.contains("next undo reverts the operation recorded before it"), "\(place) \(tool): \(text)")
            }
        }
    }

    /// The `defineTools()` description and the manifest summary of `tool`.
    private func descriptions(of tool: String) throws -> (declared: String, summary: String) {
        let data = try Data(contentsOf: try locateManifest())
        let manifest = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let entries = manifest?["tools"] as? [[String: Any]] ?? []
        let declared = CheICalMCPServer.defineTools().first { $0.name == tool }?.description ?? ""
        let summary = entries.first { $0["name"] as? String == tool }?["description"] as? String ?? ""
        return (declared, summary)
    }

    /// #319: the checked window is placed around the delete, and #321: the slot of an occurrence
    /// is matched by its series and original slot, not by title. Every surface a client reads
    /// before the undo says both, and none keeps the window "from one day before the first
    /// occurrence to the end of the rule" (#285), which lay in the past for a long-running series.
    func testUndoSurfacesPlaceTheWindowAroundTheDeleteAndMatchTheSlotBySeries() throws {
        let manifestData = try Data(contentsOf: try locateManifest())
        let manifest = try JSONSerialization.jsonObject(with: manifestData) as? [String: Any]
        let entries = manifest?["tools"] as? [[String: Any]] ?? []
        let declared = CheICalMCPServer.defineTools()
        for name in ["delete_event", "delete_events_batch", "undo"] {
            let description = declared.first { $0.name == name }?.description ?? ""
            XCTAssertTrue(description.contains("from three years before the delete") || description.contains("around the time of the delete"),
                          "defineTools() \(name): \(description)")
            XCTAssertTrue(description.contains("not by title"), "defineTools() \(name) lost the #321 match: \(description)")
            XCTAssertFalse(description.contains("from one day before the first occurrence to the end of the rule"), "defineTools() \(name)")
        }
        let summary = entries.first { $0["name"] as? String == "undo" }?["description"] as? String ?? ""
        XCTAssertTrue(summary.contains("around the time of the delete"), summary)
        XCTAssertTrue(summary.contains("not by title"), summary)
    }

    /// #539: the surfaces that describe the undo of a whole-series delete say how an occurrence edited while
    /// its timed series had no time zone is read (as an instant, `main`'s behaviour), once per description, and
    /// in the manifest's package description. PR #558 fix round 5: the undo of one occurrence's delete is `main`'s too,
    /// so no surface describes a refusal at the wall-clock reading (ruling F, removed).
    func testUndoSurfacesSayHowAnOccurrenceEditedWithoutATimeZoneIsRead() throws {
        let read = "#539: measured on iCloud, an occurrence edited while its timed series had no time zone carries its original time as wall-clock time, which this undo reads as an instant, so on a Mac not at offset 0 at that time such a record is usually no slot of the recreated series and none of the series' exceptions is applied; #539 stays open for that"
        let declared = CheICalMCPServer.defineTools()
        for name in ["delete_event", "undo"] {
            let description = declared.first { $0.name == name }?.description ?? ""
            XCTAssertEqual(description.components(separatedBy: read).count - 1, 1, "defineTools() \(name): \(read)")
            XCTAssertEqual(description.components(separatedBy: "(matched by the series' identifiers and the occurrence's original slot, not by title) writes nothing and says so.").count - 1, 1,
                           "defineTools() \(name): main's slot check")
        }
        let batch = declared.first { $0.name == "delete_events_batch" }?.description ?? ""
        let batchRead = "(#539: the record of an occurrence edited while its timed series had no time zone, read as an instant, is usually no slot of the recreated series on a Mac not at offset 0, as delete_event says)"
        XCTAssertEqual(batch.components(separatedBy: batchRead).count - 1, 1, "defineTools() delete_events_batch")
        let manifest = try JSONSerialization.jsonObject(with: try Data(contentsOf: try locateManifest())) as? [String: Any]
        let summary = manifest?["long_description"] as? String ?? ""
        let phrase = "#539: timed RIDs are read as instants and all-day RIDs by local day. On a Mac not at offset 0, a timed RID recorded while the series had no time zone is usually no slot of the recreated series and undo applies none of the exceptions. #539 stays open."
        XCTAssertEqual(summary.components(separatedBy: phrase).count - 1, 1, "mcpb/manifest.json long_description: \(phrase)")
    }

    /// Both descriptions give the scope and abstentions next to the forecast fields.
    func testTheDeleteSurfacesSayWhenTheUndoIsForecastFromTheRulesAlone() throws {
        let declared = CheICalMCPServer.defineTools()
        let absent = "A delete without the note can still come back from its rules alone."
        // #560 fix round 4: the projection is the count forecast's; the #560 reason is decided from the record.
        let model = "The count forecast is computed from the recurrence rule. The store may list different slots at undo."
        let batchModel = "the rule's projection only decides whether a dry run's preview capture runs. The store may list different slots at undo."
        let phrases = [
            "delete_event": ["each recorded window of a simple daily or weekly rule from a proven first slot",
                             "timed RIDs as instants, all-day RIDs by local day, and occurrence date or start without a readable RID",
                             "the forecast assumes the time zone used for the rule is the same at undo",
                             "Reasons to skip the count forecast include a stand-in or an unproven first slot, failed capture or no recorded edit",
                             "more than 20,000 expanded slots, and a kept slot absent from the model.", model, absent],
            "delete_events_batch": ["rules_alone_on_undo with event_id and undo_note",
                                    "A recorded delete of an occurrence and the following ones suppresses all forecasts",
                                    "when its listed /RID= ID inherits the series row's answer.",
                                    "after an earlier successful row of the same series",
                                    "16 additional store listings per call.", batchModel,
                                    "A span future dry run gives no forecast.", absent]
        ]
        for (name, list) in phrases {
            let description = declared.first { $0.name == name }?.description ?? ""
            for phrase in list {
                XCTAssertEqual(description.components(separatedBy: phrase).count - 1, 1, "defineTools() \(name): \(phrase)")
            }
        }
        let manifest = try JSONSerialization.jsonObject(with: try Data(contentsOf: try locateManifest())) as? [String: Any]
        let packageSummary = manifest?["long_description"] as? String ?? ""
        let deletePhrase = "For delete_event, a whole-series delete can add undo_note (a forecast, not given in every case) when the undo's check is expected to apply none of the recorded exceptions: an occurrence edited on its own whose original time, read as undo reads it, is absent from the predicted restore listings, #539. The count forecast is computed from the recurrence rule. The store may list different slots at undo. A delete without the note can still come back from its rules alone."
        XCTAssertEqual(packageSummary.components(separatedBy: deletePhrase).count - 1, 1, "mcpb/manifest.json long_description")
        // #560 (strategy W): the package summary says what the note says, the write-back or the refusal and when,
        // as Server.swift does.
        // Verify r8 row 2: the full refusal list, the premise refusals included, and the known limits (#673).
        for phrase in ["(where a slot of the series is missing from the record, the edited occurrence starts inside the checked window and, for a record read through a stand-in, starts at a missing slot)",
                       "no slot missing, the edited occurrence starting outside the window, or, through a stand-in, not at a missing slot)",
                       "Known limits: the undo's count of occurrences deleted on their own"] {
            XCTAssertEqual(packageSummary.components(separatedBy: phrase).count - 1, 1, "mcpb/manifest.json long_description: \(phrase)")
        }
        // The superseded list (a missing slot alone enough for the write-back) is retired.
        XCTAssertFalse(packageSummary.contains("(where a slot of the series is missing from the record), or the undo refused"), "mcpb/manifest.json long_description")
        let undoSummary = (manifest?["tools"] as? [[String: Any]] ?? []).first { $0["name"] as? String == "undo" }?["description"] as? String ?? ""
        XCTAssertEqual(undoSummary.components(separatedBy: "no slot is missing, the edited occurrence starts outside the window, or, through a stand-in, not at a missing slot").count - 1, 1,
                       "mcpb/manifest.json undo: the #560 refusals")
        let tools = manifest?["tools"] as? [[String: Any]] ?? []
        let batchSummary = tools.first { $0["name"] as? String == "delete_events_batch" }?["description"] as? String ?? ""
        let batchPhrase = "series rows whose undo's check is forecast to apply none of the recorded exceptions can be listed in rules_alone_on_undo with an undo_note (not in every case), and an eligible span all dry-run row can give the note with up to 16 additional store listings per call, #539. The count forecast is computed from the recurrence rule. The store may list different slots at undo. A delete without the note can still come back from its rules alone"
        XCTAssertEqual(batchSummary.components(separatedBy: batchPhrase).count - 1, 1, "mcpb/manifest.json delete_events_batch")
        // #560: the summary keeps the limit of the collision note (decided from the record, through a stand-in too; in a dry
        // run only where its capture ran, never through a stand-in) and the batch refusal.
        XCTAssertEqual(batchSummary.components(separatedBy: "decided from the record (through a stand-in too) and in a dry run only where its preview capture ran, never through a stand-in; a refused member refuses the whole batch's undo before any calendar is read or any row restored, restore_available included, and then no row gives a forecast and the call's undo_note says so, #560").count - 1, 1,
                       "mcpb/manifest.json delete_events_batch: the #560 limit")
    }

    /// PR #558 fix round 4: no surface describes the restore rounds 0 to 3 changed and fix round 4 gave back
    /// to `main`: two readings of a whole-series delete's record, a floating edit that stops it, a record
    /// ending before it starts that stops it (ruling E). Fix round 5: nor ruling F's refusal at the wall-clock
    /// reading, nor the old wording of the forecast (verify finding Q9).
    func testNoSurfaceDescribesTheWithdrawnRestore() throws {
        var texts = CheICalMCPServer.defineTools().map { "\($0.description ?? "") \(String(describing: $0.inputSchema))" }
        let manifest = try JSONSerialization.jsonObject(with: try Data(contentsOf: try locateManifest())) as? [String: Any]
        texts += (manifest?["tools"] as? [[String: Any]] ?? []).compactMap { $0["description"] as? String }
        if let summary = manifest?["long_description"] as? String { texts.append(summary) }
        for text in texts {
            for retired in ["cannot be read reliably", "two readings", "stops them as well", "ends before it starts as this Mac reads it",
                            "on a Mac at offset 0 that time has one reading and is applied as before #539",
                            "read as wall-clock time", "seldom matches", "every occurrence edited on its own comes back without its edit",
                            "more slots than the check expands"] {
                XCTAssertFalse(text.contains(retired), retired)
            }
        }
    }

    /// #541: the `clear_timezone` parameter of `update_event` says the event is left floating, not in
    /// the system time zone, with what was measured on iCloud and on Google, once each (fix round 4, C8:
    /// the #503 refusal as measured and the conditions under which the check sees it).
    func testClearTimezoneSaysTheEventIsLeftFloating() throws {
        let update = CheICalMCPServer.defineTools().first { $0.name == "update_event" }
        let text = "\(String(describing: update?.inputSchema))"
        XCTAssertFalse(text.contains("revert to system timezone"), "the retired claim")
        for phrase in ["On iCloud it read back floating (item_timezone null) immediately, after 90 seconds and after 10 minutes on 2026-11-13.",
                       "On a Google calendar the series read a time zone again within 90 seconds",
                       "A reader can adjust a time skipped at a daylight-saving change",
                       "display_timezone controls the server's formatted local strings",
                       "This server reads a timed RID as an instant and an all-day RID by its local day.",
                       "On iCloud on a Mac at +08:00",
                       "the nonzero offset makes this wall-clock reading differ from the intended instant",
                       "Other changes, such as a move after the edit, can leave a stale slot even at UTC."] {
            XCTAssertEqual(text.components(separatedBy: phrase).count - 1, 1, phrase)
        }
    }

    /// #285: undo of a whole-series delete recreates the series from its rules and restores its
    /// exceptions inside the scan window: an occurrence deleted on its own earlier stays deleted,
    /// one edited on its own comes back as a separate one-off event, and exceptions outside the
    /// window come back from the rules alone. Every place a client reads about the undo before it
    /// runs states it in the same words (#244 verify rounds 4-6: the manifest summary too), and
    /// none keeps the earlier claim that an occurrence deleted on its own comes back and an edit is
    /// lost, or the "not yet checked" hedge that went with it. The negative checks catch those
    /// phrases only, not every rewording: the positive clauses are the guard.
    func testUndoSurfacesSayAWholeSeriesRestoreKeepsItsExceptions() throws {
        let restored = "an occurrence deleted on its own earlier stays deleted, one edited on its own comes back as a separate one-off event"
        let window = "exceptions outside that window"
        // PR #318 verify round 3: the limits clients cannot see otherwise are stated before the undo.
        let limits = ["first occurrence", "more than a year outside the window", "does not match the recreated series"]
        let retired = ["adds it a second time", "not yet checked with span", "comes back without its edit"]
        let backwards = "without the occurrences"
        let data = try Data(contentsOf: try locateManifest())
        let manifest = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let entries = manifest?["tools"] as? [[String: Any]] ?? []
        let declared = CheICalMCPServer.defineTools()
        for name in ["delete_event", "delete_events_batch", "undo"] {
            let description = declared.first { $0.name == name }?.description ?? ""
            XCTAssertTrue(description.contains(restored), "defineTools() \(name): \(description)")
            XCTAssertTrue(description.lowercased().contains(window), "defineTools() \(name) lost the window limit: \(description)")
            for limit in limits { XCTAssertTrue(description.contains(limit), "defineTools() \(name) lost the limit: \(limit)") }
            for phrase in retired { XCTAssertFalse(description.contains(phrase), "defineTools() \(name) still says: \(phrase)") }
        }
        let summary = entries.first { $0["name"] as? String == "undo" }?["description"] as? String ?? ""
        XCTAssertTrue(summary.contains(restored), "mcpb/manifest.json undo: \(summary)")
        XCTAssertTrue(summary.lowercased().contains(window), "mcpb/manifest.json undo lost the window limit: \(summary)")
        for limit in limits { XCTAssertTrue(summary.contains(limit), "mcpb/manifest.json undo lost the limit: \(limit)") }
        for phrase in retired { XCTAssertFalse(summary.contains(phrase), "mcpb/manifest.json undo still says: \(phrase)") }
        for tool in declared {
            XCTAssertFalse((tool.description ?? "").contains(backwards), "defineTools() \(tool.name)")
        }
        for entry in entries {
            XCTAssertFalse((entry["description"] as? String ?? "").contains(backwards), "mcpb/manifest.json \(entry["name"] ?? "")")
        }
    }

    /// #391 (PR #394 verify round 1): every parameter that names an occurrence by date says that it
    /// is the day the occurrence starts on, and what a date or time inside an overnight occurrence
    /// does. `update_event`'s keeps #392's zone wording too (`testUpdateEventDescribesTheOccurrenceDateZone`).
    func testOccurrenceDateParametersNameTheStartDay() throws {
        func descriptions(of key: String, in value: Value) -> [String] {
            guard let object = value.objectValue else {
                return value.arrayValue?.flatMap { descriptions(of: key, in: $0) } ?? []
            }
            var found: [String] = []
            if let property = object["properties"]?.objectValue?[key]?.objectValue?["description"]?.stringValue { found.append(property) }
            for (_, child) in object { found += descriptions(of: key, in: child) }
            return found
        }
        let tools = CheICalMCPServer.defineTools()
        let cases: [(tool: String, key: String, count: Int)] = [
            ("update_event", "occurrence_date", 1),
            ("delete_event", "occurrence_date", 1),
            ("move_events_batch", "occurrence_dates", 1),
            ("create_event", "excluded_occurrence_dates", 1),
            ("create_events_batch", "excluded_occurrence_dates", 1),
        ]
        for (name, key, count) in cases {
            let schema = try XCTUnwrap(tools.first { $0.name == name }?.inputSchema, name)
            let found = Array(Set(descriptions(of: key, in: schema)))
            XCTAssertEqual(found.count, count, "\(name).\(key): \(found)")
            for text in found {
                XCTAssertTrue(text.contains("the day the occurrence starts on"), "\(name).\(key): \(text)")
                XCTAssertTrue(text.contains("runs past midnight"), "\(name).\(key): \(text)")
            }
        }
        for key in ["occurrence_date", "occurrence_dates"] {
            for text in [("update_event", key), ("delete_event", key), ("move_events_batch", key)].flatMap({ pair in
                descriptions(of: pair.1, in: tools.first { $0.name == pair.0 }!.inputSchema) }) {
                XCTAssertTrue(text.contains("selects the occurrence starting on that following day"), text)
            }
        }
        for name in ["create_event", "create_events_batch"] {
            for text in descriptions(of: "excluded_occurrence_dates", in: tools.first { $0.name == name }!.inputSchema) {
                XCTAssertTrue(text.contains("rolled back"), "\(name): \(text)")
            }
        }
    }

    /// #532, #534: the series' identifier and a day do not reach an occurrence edited on its own.
    /// Both copies of the three write tools say so, when the refusal applies (PR #545 verify: a plain
    /// occurrence on the same day is resolved as before; narrowing round: only one that starts on the
    /// day, never one moved off it) and that the answer gives its identifier;
    /// the create tools say when a retry with exclusions conflicts, by what an edited occurrence is
    /// recognised, and what is not detected.
    func testTheWritesSayASeriesIdentifierAndADayDoNotReachAnEditedOccurrence() throws {
        func once(_ phrase: String, in text: String, _ name: String, file: StaticString = #filePath, line: UInt = #line) {
            XCTAssertEqual(text.components(separatedBy: phrase).count, 2, "\(name): \(phrase)", file: file, line: line)
        }
        for name in ["update_event", "delete_event", "move_events_batch"] {
            let tool = try descriptions(of: name)
            once("reaches only an occurrence that is still addressed by the series' identifier (on iCloud and, through EventKit, Google, one that was not edited on its own), and one that starts on that day is resolved as before.", in: tool.declared, name)
            once("When none does and an occurrence of the series that was edited on its own starts on that day,", in: tool.declared, name)
            // PR #545 narrowing round: an occurrence moved off the day is not found through it.
            // #574: it is not selected by that day; the call answers for what starts on it.
            once("An occurrence edited on its own and moved to another day is not selected through the series' identifier and the day it was moved off:", in: tool.declared, name)
            once(name == "move_events_batch" ? "the row answers for what starts on that day" : "the call answers for what starts on that day", in: tool.declared, name)
            for gone in ["reaches only an occurrence that was not edited on its own", "is not found through the series' identifier and the day it was moved off"] {
                XCTAssertFalse(tool.declared.contains(gone), "#574: \(name): \(gone)")
            }
            once("list_events shows the moved occurrence under its own identifier.", in: tool.declared, name)
            for gone in ["belongs to that day", "belongs to it", "no more than about a year away", "recorded slot", "original date is read", "was on that day"] {
                XCTAssertFalse(tool.declared.contains(gone), "\(name): \(gone)")
                XCTAssertFalse(tool.summary.contains(gone), "\(name) summary: \(gone)")
            }
            once("gives that occurrence's identifier (#532: only an occurrence whose identifier is the series' identifier followed by /RID= is found, the shape read on iCloud and, through EventKit, on Google; its identifier is given only when /RID= is followed by digits alone and it passes the echo check on characters and length, and otherwise the text points to list_events)", in: tool.declared, name)
            XCTAssertFalse(tool.declared.contains("gives that occurrence's identifier (#532);"), "#555: the shape limit: \(name)")
            // PR #545 verify round 2: the refusal needs an edited occurrence that starts on the day; a day
            // with no occurrence is not refused. #555: it is found only in the identifier shape read on
            // iCloud and Google, and the identifier is given only when it passes the echo check.
            once("does not reach an occurrence edited on its own where that occurrence has an identifier of its own (iCloud, Google): when no occurrence still under the series' id starts on that day and one edited on its own starts on it,", in: tool.summary, name)
            once(name == "move_events_batch" ? "(for a day on which nothing of the series starts the row's error says so; an edited occurrence is not selected by a day it was moved off)" : "(a day on which nothing of the series starts answers not found; an edited occurrence is not selected by a day it was moved off)", in: tool.summary, name)
            for gone in ["or one an edited occurrence was moved off", "when no occurrence that was not edited on its own starts"] {
                XCTAssertFalse(tool.summary.contains(gone), "#574: \(name) summary: \(gone)")
            }
            once("found by an identifier of the series' id followed by /RID= (the shape on iCloud and Google),", in: tool.summary, name)
            once("gives its identifier, or points to list_events when it does not echo it", in: tool.summary, name)
        }
        let update = try descriptions(of: "update_event").declared
        once("with span 'this' pass it as event_id without occurrence_date (measured on iCloud, where an occurrence edited on its own reports no recurrence rule of its own; where one does, the call asks for occurrence_date; Google and Exchange were not measured), and with span 'future' the refusal says which way is left and that a write through that identifier starts at that occurrence's original date, which this server does not read, so it can reach occurrences before that day and miss some after it; where the store recorded that occurrence at another time of day than the series, such a write moved the later occurrences to another day (#550).", in: update, "update_event")
        once("When no occurrence is on that day, the error names the day as a date in the event's time zone, this Mac's for an event with none (#535).", in: update, "update_event")
        // #550: the span future update through such an identifier is refused where its /RID= reads two ways.
        once("With span 'future' through such an identifier the update is refused and writes nothing when that occurrence is timed, has no time zone of its own and the /RID= digits at the end of its identifier or external identifier, read as an instant and as its original wall-clock time written as UTC, give two different instants on this Mac, which is so wherever the wall-clock time those digits give occurs once on this Mac, not skipped or repeated by a daylight-saving change, at an offset from UTC that is not 0 (#550; without such digits, or where those digits read as one instant both ways (as at offset 0 outside a daylight-saving change), this check does not refuse it, and what it does there was not measured; an occurrence that reads back with a time zone of its own is not refused; the check reads the occurrence that would be saved, also when occurrence_date selects it); the refusal names update_event with span 'this' for that occurrence only (where the store reports it as edited on its own, span 'this' there refuses a recurrence rule or clear_recurrence, making that timed occurrence all-day (#564), and a calendar_name other than its current calendar, each with an answer of its own; neither the route the rule answer gives (through the series' identifier) nor the one the calendar_name answer gives within one account (move_events_batch with span 'this') was measured for this shape, and across accounts the calendar_name answer gives routes for the whole series) and Calendar for the series or the part of it from an occurrence on. Span 'all' through the series' first occurrence edited on its own (its own identifier, or the series' identifier, below) makes the same save from that occurrence and is not refused by this check; that was not measured in this shape.", in: update, "update_event")
        // #652: what span 'this' refuses on one occurrence, not "no calendar_name or all_day".
        XCTAssertFalse(update.contains("takes no recurrence rule, calendar_name or all_day"), "#652")
        let delete = try descriptions(of: "delete_event").declared
        once("with span 'this' pass it as event_id without occurrence_date (measured on iCloud, where an occurrence edited on its own reports no recurrence rule of its own; where one does, the call asks for occurrence_date; Google and Exchange were not measured), and with span 'future' a delete through it starts at that occurrence's original date, which this server does not read, so it can delete occurrences before that day and leave some after it, and cannot be undone; where the store recorded that occurrence at another time of day than the series, such a delete removed that occurrence and the later ones, and an occurrence the rule shows on its day stayed (#550); in a timed series with no time zone that delete is refused where the occurrence's /RID= reads two ways, as said above (#549).", in: delete, "delete_event")
        // #549: the delete through such an identifier is refused where its /RID= reads two ways.
        once("With span 'future' through such an identifier, or with span 'all' through the series' identifier when that goes through its first occurrence (below), the delete is refused and deletes nothing when that occurrence is timed, has no time zone of its own and the /RID= digits at the end of its identifier or external identifier, read as an instant and as its original wall-clock time written as UTC, give two different instants on this Mac, which is so wherever the wall-clock time those digits give occurs once on this Mac, not skipped or repeated by a daylight-saving change, at an offset from UTC that is not 0 (#549: in a timed series with no time zone that delete answered deleted and left the edited occurrence itself, measured on iCloud for one edited in place and for one moved later; without such digits, or where those digits read as one instant both ways (as at offset 0 outside a daylight-saving change), this check does not refuse it, and what it does there was not measured; the check reads the occurrence that would be removed, also when occurrence_date selects it); the refusal names delete_event with span 'this' for that occurrence only and Calendar for the series or the part of it from an occurrence on, and through the series' identifier it says which occurrence the delete would go through.", in: delete, "delete_event")
        XCTAssertFalse(delete.contains("a known defect (#549)"), "#549: no longer a known defect of the call")
        let batch = try descriptions(of: "delete_events_batch").declared
        once("it is refused too, in the dry run as well, where delete_event refuses span 'future' through that occurrence's identifier (one edited to start after another occurrence, or, #549, a timed one with no time zone of its own whose /RID= reads as two different times on this Mac).", in: batch, "delete_events_batch")
        once("(refused, in the dry run too and by date range too, where delete_event refuses span 'future' through that identifier, #647: a timed occurrence with no time zone of its own whose /RID= reads as two different times on this Mac, #549, and the first occurrence by its original date when it was edited to start after another one; the refusals are read before the call deletes anything, except that by date range the occurrence a row finds for its date is checked for the two times only when the real call reaches the row, which the dry run does not show, and that the dry run by date range takes the rows it shows no refusal for as going ahead, so it shows no refusal after one that the real call refuses or fails; such a refusal comes before the answer that an earlier row reaches the occurrence by event_ids, and after it by date range)", in: batch, "delete_events_batch")
        once("in a timed series with no time zone, where that occurrence is the earliest listed one, that row is refused where delete_event refuses it, below)", in: batch, "delete_events_batch")
        // #555 item 1: the delete's span 'future' sentence carries #550, as every span 'future' refusal does.
        once("(#550)", in: delete, "delete_event")
        once("When no occurrence is on that day, the error names the day as a date in the event's time zone, this Mac's for an event with none (#535).", in: delete, "delete_event")
        let move = try descriptions(of: "move_events_batch").declared
        once("to pass in event_ids with the day it starts, read in that occurrence's own time zone, as its occurrence_dates entry.", in: move, "move_events_batch")
        // #666: in a timed series with no time zone that move was not measured, as the update refusal says.
        once("as its occurrence_dates entry. In a timed series with no time zone, that move was not measured for an occurrence whose /RID= reads two ways (#666).", in: move, "move_events_batch")
        once("or that no occurrence falls on occurrence_date when nothing does)", in: move, "move_events_batch")
        XCTAssertFalse(move.contains("that row answers that no occurrence falls on occurrence_date,"), "#574: the moved-off day answers for what starts on it")

        func schemaDescriptions(of key: String, in value: Value) -> [String] {
            guard let object = value.objectValue else {
                return value.arrayValue?.flatMap { schemaDescriptions(of: key, in: $0) } ?? []
            }
            var found: [String] = []
            if let property = object["properties"]?.objectValue?[key]?.objectValue?["description"]?.stringValue { found.append(property) }
            for (_, child) in object { found += schemaDescriptions(of: key, in: child) }
            return found
        }
        let tools = CheICalMCPServer.defineTools()
        for name in ["create_event", "create_events_batch"] {
            let schema = try XCTUnwrap(tools.first { $0.name == name }?.inputSchema, name)
            let found = Array(Set(schemaDescriptions(of: "excluded_occurrence_dates", in: schema)))
            XCTAssertEqual(found.count, 1, name)
            for text in found {
                once("an occurrence edited on its own that starts on an excluded date is a conflict", in: text, name)
                once("it is recognised by its identifier, the series' identifier followed by /RID= (as on iCloud).", in: text, name)
                once("One that was moved off that date, or whose identifier has another shape, is not detected, and the retry answers skipped.", in: text, name)
            }
        }
    }

    /// #544: both create tools say that a retry whose match is the series' edited first occurrence is
    /// checked against the series, and that the answers give the series' identifier.
    func testTheCreateToolsSayAnEditedFirstOccurrenceRetryIsCheckedAgainstItsSeries() throws {
        // PR #582 verify round 1 (X7, X11): only the first occurrence edited in place is taken, and the
        // other answer gives no series' identifier. #578 (PR #588 verify round 1): a retitled first
        // occurrence, in place and of the same kind, of a series read with the requested title and
        // first slot, is refused, creating nothing.
        let phrases = ["When the series' first occurrence was edited on its own in place, keeping its title and start, the retry is checked against the series named before /RID=, and its skipped answer and conflicts give the series' identifier (#544).",
                       "Any other match that is an occurrence edited on its own, or one whose series does not read as a recurring series with that title, is not checked: the call fails without checking the dates and writes nothing.",
                       "When the series' first occurrence was retitled on its own in place (same start and kind) and the series reads with the requested title and first slot, a recurring retry over it fails without creating anything (#578).",
                       // #585: a first occurrence moved off the requested start, refused only when shown.
                       "When it was moved on its own off the requested start, a recurring retry fails without creating anything only when an occurrence at the second slot of the request's own rule names a series in the request's calendar, read with the requested title and kind, whose first-slot proof puts its first slot at the requested start (#585, not measured on a device); otherwise a second series is created."]
        let tools = CheICalMCPServer.defineTools()
        for name in ["create_event", "create_events_batch"] {
            let schema = try XCTUnwrap(tools.first { $0.name == name }?.inputSchema, name)
            let encoder = JSONEncoder()
            encoder.outputFormatting = .withoutEscapingSlashes
            let raw = String(decoding: try encoder.encode(schema), as: UTF8.self)
            for phrase in phrases { XCTAssertEqual(raw.components(separatedBy: phrase).count, 2, "\(name): \(phrase)") }
        }
    }

    /// PR #415 verify round 2: update_reminder says when `alarms_note` appears, in its description,
    /// in its `alarms_minutes_offsets` parameter and in the manifest summary.
    func testUpdateReminderDescribesTheLeftoverAlarmsNote() throws {
        let tool = try XCTUnwrap(CheICalMCPServer.defineTools().first { $0.name == "update_reminder" })
        let declared = tool.description ?? ""
        XCTAssertTrue(declared.contains("alarms_note"), declared)
        XCTAssertTrue(declared.contains("keeps relative alarms"), declared)
        let parameter = tool.inputSchema.objectValue?["properties"]?.objectValue?["alarms_minutes_offsets"]?.objectValue?["description"]?.stringValue ?? ""
        XCTAssertTrue(parameter.contains("alarms_note"), parameter)
        let data = try Data(contentsOf: try locateManifest())
        let manifest = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let summary = (manifest?["tools"] as? [[String: Any]] ?? []).first { $0["name"] as? String == "update_reminder" }?["description"] as? String ?? ""
        XCTAssertTrue(summary.contains("alarms_note"), summary)
    }

    /// #433: the manifest says what Reminders.app's list shows for each tool that writes the offsets.
    func testTheManifestDescribesTheAlarmDisplay() throws {
        let data = try Data(contentsOf: try locateManifest())
        let manifest = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let tools = manifest?["tools"] as? [[String: Any]] ?? []
        for name in ["create_reminder", "update_reminder", "create_reminders_batch"] {
            let summary = tools.first { $0["name"] as? String == name }?["description"] as? String ?? ""
            XCTAssertTrue(summary.contains("earliest alarm time"), "\(name): \(summary)")
            XCTAssertTrue(summary.contains("not the due time"), "\(name): \(summary)")
            XCTAssertTrue(summary.contains("the one notification checked showed it too"), "\(name): \(summary)")
            XCTAssertTrue(summary.contains("when the earliest alarm is off the due time"), "\(name): \(summary)")
            XCTAssertTrue(summary.contains("alarms_note"), "\(name): \(summary)")
        }
    }

    /// PR #420 verify round 1: update_reminder names recurrence and clear_recurrence, and that a
    /// rule change does not move the due date, in its description and its manifest summary.
    func testUpdateReminderDescribesTheRecurrenceChange() throws {
        let declared = CheICalMCPServer.defineTools().first { $0.name == "update_reminder" }?.description ?? ""
        let data = try Data(contentsOf: try locateManifest())
        let manifest = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let summary = (manifest?["tools"] as? [[String: Any]] ?? []).first { $0["name"] as? String == "update_reminder" }?["description"] as? String ?? ""
        for (place, text) in [("defineTools()", declared), ("mcpb/manifest.json", summary)] {
            XCTAssertTrue(text.contains("clear_recurrence"), "\(place): \(text)")
            XCTAssertTrue(text.contains("does not move the due date"), "\(place): \(text)")
            XCTAssertTrue(text.contains("recurrence_note"), "\(place): \(text)")
        }
    }

    /// PR #425 verify (#423): complete_reminder says what it reports after a rollover, in both places.
    func testCompleteReminderDescribesTheRolloverAlarms() throws {
        let declared = CheICalMCPServer.defineTools().first { $0.name == "complete_reminder" }?.description ?? ""
        let data = try Data(contentsOf: try locateManifest())
        let manifest = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let summary = (manifest?["tools"] as? [[String: Any]] ?? []).first { $0["name"] as? String == "complete_reminder" }?["description"] as? String ?? ""
        for (place, text) in [("defineTools()", declared), ("mcpb/manifest.json", summary)] {
            XCTAssertTrue(text.contains("alarms_minutes_offsets"), "\(place): \(text)")
            XCTAssertTrue(text.contains("alarms_note"), "\(place): \(text)")
        }
    }

    /// PR #494 round 4: the `move_events_batch` description says the split undo's slot check is by
    /// series and original slot (#321), not by title, and that a held edited occurrence keeps the
    /// copy as the only version with its edit.
    func testTheMoveDescriptionSaysTheSplitSlotCheckIsBySeries() {
        let description = CheICalMCPServer.defineTools().first { $0.name == "move_events_batch" }?.description ?? ""
        XCTAssertFalse(description.contains("with the split occurrence's title"), description)
        XCTAssertTrue(description.contains("not by title"), description)
        XCTAssertTrue(description.contains("moved off its slot"), description)
        XCTAssertTrue(description.contains("the only version with that edit"), description)
    }

    /// PR #494 round 5: the delete and undo surfaces name the extra window of a count.
    func testTheDeleteAndUndoSurfacesNameTheCountWindow() throws {
        let manifestData = try Data(contentsOf: try locateManifest())
        let manifest = try JSONSerialization.jsonObject(with: manifestData) as? [String: Any]
        let entries = manifest?["tools"] as? [[String: Any]] ?? []
        let declared = CheICalMCPServer.defineTools()
        for name in ["delete_event", "delete_events_batch", "undo"] {
            let description = declared.first { $0.name == name }?.description ?? ""
            XCTAssertTrue(description.contains("for a count, also the four years from its first occurrence"), "defineTools() \(name): \(description)")
        }
        let summary = entries.first { $0["name"] as? String == "undo" }?["description"] as? String ?? ""
        XCTAssertTrue(summary.contains("for a count, also the four years from its first occurrence"), summary)
    }

    /// #484: every surface a client reads before a calendar change says that a calendar of the
    /// same Google account gives a new identifier too (measured), that older undo entries follow
    /// it, and that the undo's answer names it. Each pin occurs exactly once in its text.
    func testTheCalendarChangeSurfacesNameTheNewIdentifierWithinAnAccount() throws {
        func assertOnce(_ pin: String, in text: String, _ place: String, line: UInt = #line) {
            XCTAssertEqual(text.components(separatedBy: pin).count - 1, 1, "\(place): exactly one \"\(pin)\" in: \(text)", line: line)
        }
        let update = try descriptions(of: "update_event")
        // PR #562 verify r2 (D7): the condition is the new identifier; the accounts are the instances measured.
        assertOnce("calendar_name moves the event to another calendar and the store gives it a new identifier there (measured: a calendar in another account, and within a Google account another calendar of the same account; within an iCloud account the identifier stayed the same; Exchange was not measured)", in: update.declared, "update_event")
        XCTAssertFalse(update.declared.contains("gives it a new identifier there: a calendar in another account"), "D7: the closed-list colon: \(update.declared)")
        XCTAssertFalse(update.declared.contains("calendar_name moves the event to a calendar in another account ("), "the old first case: \(update.declared)")
        assertOnce("After a calendar change over the whole event (a one-off event, or a series with span 'all' through its own identifier), older undo entries of the event follow it to the new identifier (#484); a split of the series is not followed, nor is span 'future' from the series' first occurrence with calendar_name, which moved the whole series under a new identifier within a Google account while older entries kept the old one (#551).", in: update.declared, "update_event")
        assertOnce("a move to another calendar (measured: another account, or within a Google account; Exchange not measured)", in: update.summary, "manifest update_event")
        assertOnce("(older undo entries follow a calendar change of the whole event, not one through span future from the first occurrence, #551)", in: update.summary, "manifest update_event")
        XCTAssertFalse(update.summary.contains("when a move to another account or a split"), update.summary)

        let tool = CheICalMCPServer.defineTools().first { $0.name == "update_event" }
        let calendarName = tool?.inputSchema.objectValue?["properties"]?.objectValue?["calendar_name"]?.objectValue?["description"]?.stringValue ?? ""
        assertOnce("Another calendar can give the event a new identifier (measured: a calendar in another account, and another calendar within a Google account; within an iCloud account it stayed the same; Exchange was not measured): use the response's id (see id_changed).", in: calendarName, "calendar_name")
        XCTAssertFalse(calendarName.contains("(in another account, and within a Google account)"), "#554: the closed list: \(calendarName)")
        XCTAssertTrue(calendarName.contains("(#503: the move is a create plus a delete, not measured)"), "the #503 sentence stays: \(calendarName)")

        let undo = try descriptions(of: "undo")
        assertOnce("The undo of an in-place move, or of an update_event that changed the calendar of a one-off event and left it one-off, can give the event a new identifier where the store does that (measured within a Google account; for a calendar update also between iCloud and Google); the answer then ends with the new ID, and older entries of that event follow it (#484).", in: undo.declared, "undo")
        assertOnce("the undo of an in-place move or of a calendar update of a one-off event left one-off can give the event a new identifier (measured within a Google account; for a calendar update also between iCloud and Google), named at the end of the answer, and older entries of the event follow it", in: undo.summary, "manifest undo")
    }

    /// #590: the `create_events_batch` description and its manifest summary say the similar-events
    /// search reads only the calendar each written row went to, each once.
    func testTheBatchTextsSayTheSimilarEventsSearchReadsOnlyTheRowsCalendar() throws {
        let batch = try descriptions(of: "create_events_batch")
        let declared = "similar_events hints: existing events with similar titles in the calendar each written row went to, searched once per title and calendar; no other calendar is read and a failed row gets no hint (#590)"
        let summary = "They come only from the calendar each written row went to (#590)."
        XCTAssertEqual(batch.declared.components(separatedBy: declared).count - 1, 1, batch.declared)
        XCTAssertEqual(batch.summary.components(separatedBy: summary).count - 1, 1, batch.summary)
        XCTAssertFalse(batch.declared.contains("so you can reuse the correct calendar name"), "the cross-calendar purpose is gone")
    }

    /// #538: the `undo` description and its manifest summary say that older entries follow an item
    /// the undo of its delete recreated, and the one exception, each in its own words, once.
    func testTheUndoTextsSayOlderEntriesFollowARecreatedItem() throws {
        func assertOnce(_ pin: String, in text: String, _ place: String, line: UInt = #line) {
            XCTAssertEqual(text.components(separatedBy: pin).count - 1, 1, "\(place): exactly one \"\(pin)\" in: \(text)", line: line)
        }
        let undo = try descriptions(of: "undo")
        assertOnce("older entries of that event or reminder follow it, so a further undo acts on the recreated item and is checked like any undo (#538, measured on iCloud)", in: undo.declared, "undo")
        assertOnce("They do not follow a series whose occurrences edited on their own came back as separate events", in: undo.declared, "undo")
        assertOnce("The undo of one occurrence's delete, of a split move or of a move by copy moves no entry, and the undo of a delete moves no entry of a whole-series update that undo could restore (#263)", in: undo.declared, "undo")
        // #538 fix 1 (F22): which undos follow, in both texts, and the exceptions and the measurement in the summary.
        assertOnce("The undo of a delete_event of a one-off event or of a whole series, of a delete_reminder, or of one member of a batch delete writes the item again; where the store gives it a new identifier, as iCloud did", in: undo.declared, "undo")
        // #574: the new identifier is what the store gave on iCloud, not something the undo does.
        XCTAssertFalse(undo.declared.contains("writes the item again under a new identifier"), "#574: \(undo.declared)")
        XCTAssertFalse(undo.summary.contains("recreates the item under a new identifier"), "#574: \(undo.summary)")
        assertOnce("the undo of such an entry that is not found answers that the series it names was recreated as a new one", in: undo.declared, "undo")
        assertOnce("when one of them is an entry whose undo looks the series up", in: undo.declared, "undo")
        assertOnce("no entry follows a series whose edited occurrences came back as separate events; when entries of it whose undo looks it up remain (not when it reads back under its old identifier), the delete's undo says so", in: undo.summary, "manifest undo")
        // #559 (G6, G9, G15, G16, G32): the limit of entries named by an occurrence's own identifier is the #426 move's,
        // in both texts; the delete's undo is the one that says so; a recreated series under the removed identifier flags nothing.
        // PR #562 verify r2 (D10): the calendar the move goes back to is read first, as for every move.
        assertOnce("entries naming the series by an occurrence's own identifier (a whole-series move made through it, #426) are neither moved nor flagged, and their undo, once the calendar it moves back to is found (a missing one is refused first), answers the generic not-found while the removed identifier no longer resolves (as on iCloud);", in: undo.summary, "manifest undo")
        assertOnce("Entries that name the series by the own identifier of one of its occurrences (a whole-series move made through it, #426) are neither moved nor flagged, and their undo, once the calendar it moves the series back to is found (a missing one is refused first), answers the generic not-found while the removed identifier no longer resolves (as on iCloud).", in: undo.declared, "undo")
        // PR #562 verify r2 (M24, D8): the entry of a move by copy is not among the flagged ones, in both texts.
        // PR #562 verify r3 (N2, E5): with the exception of a split whose original slot is held (`keptSlotHeld`).
        assertOnce("(its create, an update of it while it was one-off, an in-place move of the whole event, a whole-series update that undo could restore, #263; not the entry of a move by copy, whose undo restores the original first and looks the copy up only after that restore succeeded, reporting a copy it does not find as not found, or, for a split move whose occurrence's slot its series already holds, writes nothing and does not look the copy up)", in: undo.declared, "undo")
        assertOnce("a move by copy's entry is not flagged: its undo restores the original first and looks the copy up only after that restore succeeded, reporting a copy it does not find as not found, or, for a split move whose occurrence's slot its series already holds, writes nothing and does not look the copy up;", in: undo.summary, "manifest undo")
        // #574: the slot-held case is a split move's, and the copy is looked up only after a restore that succeeded.
        XCTAssertFalse(undo.declared.contains("where the original's slot is already held"), "#574: \(undo.declared)")
        XCTAssertFalse(undo.summary.contains("where the original's slot is already held"), "#574: \(undo.summary)")
        XCTAssertFalse(undo.declared.contains("reports a copy it does not find as not found)"), "r3 N2: the clause without the slot-held case: \(undo.declared)")
        XCTAssertFalse(undo.summary.contains("reports a copy it does not find as not found;"), "r3 N2: the clause without the slot-held case: \(undo.summary)")
        assertOnce("the answer of the delete's undo (a batch undo's too) says so", in: undo.declared, "undo")
        assertOnce("when the recreated series reads back under the removed identifier, no entry is flagged and nothing is said.", in: undo.declared, "undo")
        XCTAssertFalse(undo.declared.contains("a whole-series move or an update made through it"), "#559 G15: such an update is a marker")
        XCTAssertFalse(undo.summary.contains("a whole-series move or an update made through it"), "#559 G15: such an update is a marker")
        assertOnce("the undo of a delete_event of a one-off event or a whole series, of a delete_reminder or of a batch member recreates the item, and where the store gives it a new identifier (as iCloud did) older entries of it follow", in: undo.summary, "manifest undo")
        assertOnce("an entry of a whole-series update that undo could restore (#263) is not moved;", in: undo.summary, "manifest undo")
        assertOnce("and the undo of one occurrence's delete, a split move or a move by copy moves no entry (#538)", in: undo.summary, "manifest undo")
        for character in ["<", ">", "&"] {
            XCTAssertFalse(undo.summary.contains(character), "manifest undo: \(character)")
        }
    }

    /// #660 (verify round 1): the manifest's `undo` summary said an occurrence whose slot its restored series
    /// holds is answered without writing, with no exception; the declared description carries the refusal.
    /// Both say it once.
    func testTheUndoSummaryCarriesTheStaleSlotException() throws {
        let data = try Data(contentsOf: try locateManifest())
        let manifest = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let entries = manifest?["tools"] as? [[String: Any]] ?? []
        let summary = entries.first { $0["name"] as? String == "undo" }?["description"] as? String ?? ""
        let declared = CheICalMCPServer.defineTools().first { $0.name == "undo" }?.description ?? ""
        XCTAssertEqual(summary.components(separatedBy: "except (#660)").count - 1, 1, summary)
        XCTAssertEqual(declared.components(separatedBy: "(#660)").count - 1, 1, declared)
    }
}
