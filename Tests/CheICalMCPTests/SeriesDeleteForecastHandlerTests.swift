import EventKit
import MCP
import XCTest
@testable import CheICalMCP

/// #539 step 6: where the forecast of a whole-series delete reaches the caller, through the two
/// deletion seams (`EventDeletionSource`, `EventBatchDeletionSource`). The count comes from the fakes;
/// how the manager computes it is `SeriesDeleteForecastTests` and `SeriesDeleteForecastWiringTests`.
/// The note never replaces the `undo_note` of #436 or #452: in `delete_event` the routes exclude each
/// other, and in `delete_events_batch` the forecast is per row while those notes are top-level (the
/// real call) or on rows the forecast is not asked for (the dry run).
/// A forecast of `edits`.
private func forecastOf(_ edits: Int) -> RulesAloneOnUndo { RulesAloneOnUndo(edits: edits) }

private actor ForecastDeletes: EventDeletionSource {
    let route: SeriesDeleteRoute
    let unplacedEdits: RulesAloneOnUndo?
    init(route: SeriesDeleteRoute = .series(unplacedEdits: nil), unplacedEdits: RulesAloneOnUndo? = nil) {
        self.route = route
        self.unplacedEdits = unplacedEdits
    }
    func occurrenceDateTimeZone(identifier: String) async throws -> TimeZone? { TimeZone(identifier: "UTC") }
    func deleteEvent(identifier: String, span: EKSpan, occurrenceDate: Date?) async throws -> RulesAloneOnUndo? { unplacedEdits }
    func deleteEventSeries(identifier: String) async throws -> SeriesDeleteRoute { route }
}

private actor ForecastBatch: EventBatchDeletionSource {
    private let listed: [BatchDeletionListedEvent]
    private let result: BatchDeleteResult
    private let rows: [String: BatchDeletionPreviewRow]
    private let forecasts: [String: RulesAloneOnUndo]
    private let firstEditRequest: String?
    private(set) var forecastAsks: [String] = []
    private let identities: [String: BatchForecastIdentity]

    init(listed: [BatchDeletionListedEvent] = [], result: BatchDeleteResult = BatchDeleteResult(successCount: 0, failedCount: 0, failures: []),
         rows: [String: BatchDeletionPreviewRow] = [:], forecasts: [String: RulesAloneOnUndo] = [:],
         firstEditRequest: String? = nil, identities: [String: BatchForecastIdentity] = [:]) {
        self.listed = listed
        self.result = result
        self.rows = rows
        self.forecasts = forecasts
        self.firstEditRequest = firstEditRequest
        self.identities = identities
    }

    func listEventsForDeletion(startDate: Date, endDate: Date, calendarName: String?,
                               calendarSource: String?) async throws -> [BatchDeletionListedEvent] { listed }
    func deleteEventsBatch(items: [(identifier: String, occurrenceDate: Date?)], span: EKSpan,
                           slots: [Date?]?) async throws -> BatchDeleteResult { result }
    func deleteEventSeriesBatch(identifiers: [String]) async throws -> BatchDeleteResult { result }
    func previewFollowingDeleteRefusals(identifiers: [String]) async throws -> [String: FollowingDeleteRefusals.Answer] { [:] }
    func previewEventDeletion(identifier: String, span: EKSpan, spanAll: Bool, namedInTheCall: Set<String>,
                              goneInTheCall: Set<String>, forecast: BatchDeletionForecastContext?) async throws -> BatchDeletionPreviewRow {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        if identifier == "S", let firstEditRequest, !goneInTheCall.contains(firstEditRequest) {
            // Even with a known external series key, this route invalidates forecasts for later rows.
            let identity = BatchForecastIdentity(requested: identifier, resolved: firstEditRequest, external: firstEditRequest,
                                                 throughFirstOccurrence: true)
            return .deletesThroughFirstOccurrence(start: start, end: start.addingTimeInterval(3600),
                                                  occurrenceID: firstEditRequest, identity: identity)
        }
        if let row = rows[identifier] { return row }
        let identity = identities[identifier] ?? BatchForecastIdentity(requested: identifier, resolved: identifier, external: nil)
        let estimate = forecast?.read(identity) { remaining in
            guard remaining >= 3, let note = forecasts[identifier] else { return (0, nil) }
            forecastAsks.append(identifier)
            return (3, note)
        }
        return .deletes(start: start, end: start.addingTimeInterval(3600), forecast: estimate)
    }
}

final class SeriesDeleteForecastHandlerTests: XCTestCase {
    private func object(_ raw: String) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any])
    }

    private func deleteEvent(_ fake: ForecastDeletes, _ args: [String: Value]) async throws -> [String: Any] {
        let server = try await TestServer.make(eventDeletionSource: fake)
        return try object(await server.executeToolCall(name: "delete_event", arguments: args))
    }

    private func batch(_ fake: ForecastBatch, _ args: [String: Value]) async throws -> [String: Any] {
        let server = try await TestServer.make(eventBatchDeletionSource: fake)
        return try object(await server.executeToolCall(name: "delete_events_batch", arguments: args))
    }

    private func rows(_ response: [String: Any], _ key: String = "events_to_delete") throws -> [[String: Any]] {
        try XCTUnwrap(response[key] as? [[String: Any]], "\(key) in \(response)")
    }

    private func daily(_ id: String, count: Int) -> [BatchDeletionListedEvent] {
        (0..<count).map { i in
            let start = Date(timeIntervalSinceReferenceDate: 820_000_000 + Double(i) * 86_400)
            return BatchDeletionListedEvent(identifier: id, start: start, end: start.addingTimeInterval(3600), slot: start)
        }
    }

    private var range: [String: Value] {
        ["calendar_name": .string("Work"), "after_date": .string("2026-12-20T00:00:00Z"), "before_date": .string("2027-01-20T00:00:00Z")]
    }

    // MARK: - delete_event

    func testSpanAllWritesTheNoteWhenAnEditCannotBePlaced() async throws {
        let answer = try await deleteEvent(ForecastDeletes(route: .series(unplacedEdits: forecastOf(2))), ["event_id": .string("S"), "span": .string("all")])
        XCTAssertEqual(answer["undo_note"] as? String, CheICalMCPServer.rulesAloneUndoNote(forecastOf(2)))
        XCTAssertNil(answer["occurrence_id"])
        XCTAssertEqual(answer["action"] as? String, "deleted", "the delete is not refused")
    }

    func testSpanAllWithEveryEditPlacedHasNoNote() async throws {
        let answer = try await deleteEvent(ForecastDeletes(route: .series(unplacedEdits: nil)), ["event_id": .string("S"), "span": .string("all")])
        XCTAssertNil(answer["undo_note"])
    }

    /// #436's route keeps its own note: it records no whole-series delete, so there is no forecast.
    func testSpanAllThroughTheFirstEditedOccurrenceKeepsItsOwnNote() async throws {
        let answer = try await deleteEvent(ForecastDeletes(route: .firstEditedOccurrence(id: "S/RID=1")), ["event_id": .string("S"), "span": .string("all")])
        XCTAssertEqual(answer["undo_note"] as? String, CheICalMCPServer.seriesDeletedThroughOccurrenceNote)
        XCTAssertEqual(answer["occurrence_id"] as? String, "S/RID=1")
    }

    func testSpanFutureFromTheFirstOccurrenceWritesTheNote() async throws {
        let args: [String: Value] = ["event_id": .string("S"), "span": .string("future"), "occurrence_date": .string("2027-02-11")]
        let noted = try await deleteEvent(ForecastDeletes(unplacedEdits: forecastOf(1)), args)
        XCTAssertEqual(noted["undo_note"] as? String, CheICalMCPServer.rulesAloneUndoNote(forecastOf(1)))
        XCTAssertEqual(noted["span"] as? String, "future")
        let plain = try await deleteEvent(ForecastDeletes(unplacedEdits: nil), args)
        XCTAssertNil(plain["undo_note"])
    }

    // MARK: - delete_events_batch, the real call

    /// The forecast is a row of `rules_alone_on_undo`; #436's top-level `undo_note` is left as it is.
    func testTheRealCallListsTheForecastPerRowBesideTheTopLevelNote() async throws {
        var result = BatchDeleteResult(successCount: 2, failedCount: 0, failures: [], throughFirstOccurrence: [(identifier: "T", occurrenceID: "T/RID=1")])
        result.rulesAloneOnUndo = [.init(identifier: "S", forecast: forecastOf(1))]
        let answer = try await batch(ForecastBatch(result: result),
                                     ["event_ids": .array([.string("S"), .string("T")]), "span": .string("all"), "dry_run": .bool(false)])
        XCTAssertEqual(answer["undo_note"] as? String, CheICalMCPServer.batchSeriesDeletedThroughOccurrenceNote)
        let forecast = try rows(answer, "rules_alone_on_undo")
        XCTAssertEqual(forecast.count, 1)
        XCTAssertEqual(forecast.first?["event_id"] as? String, "S")
        XCTAssertEqual(forecast.first?["undo_note"] as? String, CheICalMCPServer.rulesAloneUndoNote(forecastOf(1)))
    }

    func testTheRealCallWithoutAForecastHasNoForecastRows() async throws {
        let answer = try await batch(ForecastBatch(result: BatchDeleteResult(successCount: 1, failedCount: 0, failures: [])),
                                     ["event_ids": .array([.string("S")]), "span": .string("all"), "dry_run": .bool(false)])
        XCTAssertNil(answer["rules_alone_on_undo"])
    }

    /// A span future row that removed a whole series (by date range) is listed the same way.
    func testTheRealSpanFutureCallListsTheForecast() async throws {
        var result = BatchDeleteResult(successCount: 1, failedCount: 0, failures: [])
        result.rulesAloneOnUndo = [.init(identifier: "S", forecast: forecastOf(3))]
        var args = range
        args["span"] = .string("future"); args["dry_run"] = .bool(false)
        let answer = try await batch(ForecastBatch(listed: daily("S", count: 3), result: result), args)
        let forecast = try rows(answer, "rules_alone_on_undo")
        XCTAssertEqual(forecast.first?["undo_note"] as? String, CheICalMCPServer.rulesAloneUndoNote(forecastOf(3)))
        XCTAssertNil(answer["undo_note"])
    }

    /// No row qualifies: the key is absent, not an empty list, with span future too.
    func testTheRealSpanFutureCallWithoutAForecastHasNoForecastRows() async throws {
        var args = range
        args["span"] = .string("future"); args["dry_run"] = .bool(false)
        let answer = try await batch(ForecastBatch(listed: daily("S", count: 3), result: BatchDeleteResult(successCount: 1, failedCount: 0, failures: [])), args)
        XCTAssertNil(answer["rules_alone_on_undo"])
        XCTAssertEqual(answer["succeeded"] as? Int, 1)
    }

    /// #560: the collision's notes reach `delete_event`'s `undo_note`, a real batch's `rules_alone_on_undo` row and a dry-run
    /// row, each in its own words and with no count: a write-back. A refusal (verify r6 row 2) refuses the whole call's undo, so
    /// in a batch no row forecasts anything and the call's own `undo_note` says it, real and dry run, with rows beside it.
    // spec-example: undo-history-discard / the collision note has no count
    func testTheCollisionNotesReachEverySurface() async throws {
        let slot = Date(timeIntervalSinceReferenceDate: 0)
        let writingBack = RulesAloneOnUndo(edits: 0, collision: .writeBack)
        let refusing = RulesAloneOnUndo(edits: 0, collision: .refuse(.noUnaccountedSlot))
        for forecast in [writingBack, refusing] {
            let single = try await deleteEvent(ForecastDeletes(route: .series(unplacedEdits: forecast)), ["event_id": .string("S"), "span": .string("all")])
            XCTAssertEqual(single["undo_note"] as? String, CheICalMCPServer.rulesAloneUndoNote(forecast))
            XCTAssertFalse((single["undo_note"] as? String)?.contains("recorded occurrence(s)") ?? true)
            XCTAssertTrue((single["undo_note"] as? String)?.contains(CollisionYield.collisionClause) ?? false)
        }
        var result = BatchDeleteResult(successCount: 1, failedCount: 0, failures: [])
        result.rulesAloneOnUndo = [.init(identifier: "S", forecast: writingBack)]
        let real = try await batch(ForecastBatch(result: result), ["event_ids": .array([.string("S")]), "span": .string("all"), "dry_run": .bool(false)])
        XCTAssertEqual(try rows(real, "rules_alone_on_undo").first?["undo_note"] as? String, CheICalMCPServer.rulesAloneUndoNote(writingBack))
        XCTAssertNil(real["undo_note"])
        let dry = try await batch(ForecastBatch(forecasts: ["S": writingBack]), ["event_ids": .array([.string("S")]), "span": .string("all"), "dry_run": .bool(true)])
        XCTAssertEqual(try rows(dry).first?["undo_note"] as? String, CheICalMCPServer.batchPreviewRulesAloneNote(writingBack))
        XCTAssertNil(dry["undo_note"])
    }

    /// #560 (verify r6 row 2): a multi-row batch with a refused row and a write-back and a count forecast. The real call's
    /// result carries no row forecast and the refusal (`RulesAloneForecast` clears them; the manager passes the refusal
    /// on); the response gives the call's note and no `rules_alone_on_undo`, for span all and for span future. The dry run
    /// strips the forecast notes of every row and gives the call's note, whichever row comes first.
    // spec-example: undo-history-discard / a refused row clears the batch's forecasts
    func testARefusedRowClearsTheBatchForecastsAndTheCallSaysSo() async throws {
        let slot = Date(timeIntervalSinceReferenceDate: 0)
        var result = BatchDeleteResult(successCount: 3, failedCount: 0, failures: [])
        result.undoRefusedByCollision = .countRuleThroughStandIn
        for span in ["all", "future"] {
            let real = try await batch(ForecastBatch(result: result), ["event_ids": .array([.string("A"), .string("B"), .string("C")]), "span": .string(span), "dry_run": .bool(false)])
            XCTAssertEqual(real["undo_note"] as? String, CheICalMCPServer.batchCollisionRefusedNote(.countRuleThroughStandIn), span)
            XCTAssertNil(real["rules_alone_on_undo"], span)
        }
        // With a row deleted through its first occurrence (#436), its note comes first and the refusal follows it.
        var through = result
        through.throughFirstOccurrence = [(identifier: "T", occurrenceID: "T/RID=1")]
        let both = try await batch(ForecastBatch(result: through), ["event_ids": .array([.string("A"), .string("T")]), "span": .string("all"), "dry_run": .bool(false)])
        XCTAssertEqual(both["undo_note"] as? String,
                       CheICalMCPServer.batchSeriesDeletedThroughOccurrenceNote + " " + CheICalMCPServer.batchCollisionRefusedNote(.countRuleThroughStandIn))
        let forecasts: [String: RulesAloneOnUndo] = ["A": RulesAloneOnUndo(edits: 0, collision: .writeBack),
                                                      "B": RulesAloneOnUndo(edits: 0, collision: .refuse(.noUnaccountedSlot)),
                                                      "C": forecastOf(2)]
        for order in [["A", "B", "C"], ["B", "C", "A"]] {
            let dry = try await batch(ForecastBatch(forecasts: forecasts), ["event_ids": .array(order.map { .string($0) }), "span": .string("all"), "dry_run": .bool(true)])
            XCTAssertEqual(dry["undo_note"] as? String, CheICalMCPServer.batchPreviewCollisionRefusedNote(.noUnaccountedSlot), "\(order)")
            XCTAssertTrue(try rows(dry).allSatisfy { $0["undo_note"] == nil }, "\(order)")
        }
        XCTAssertTrue(CheICalMCPServer.batchPreviewCollisionRefusedNote(.noUnaccountedSlot).hasPrefix("The undo of this call would be refused, writing nothing and restoring none of its rows"))
    }

    /// The manager side of row 2: `RulesAloneForecast` with a refused record among a write-back and a count clears every row and
    /// keeps the refusal, recorded first, between or last.
    func testTheForecastQueueClearsEveryRowOnARefusal() throws {
        let zone = TimeZone(identifier: "Asia/Taipei")!
        let first = Calendar.gregorian(in: zone).date(from: DateComponents(year: 2027, month: 3, day: 1, hour: 10))!
        let s = (0..<6).map { Calendar.gregorian(in: zone).date(byAdding: .day, value: 7 * $0, to: first)! }
        let window = DateInterval(start: s[0].addingTimeInterval(-86_400), end: s[5].addingTimeInterval(86_400))
        func record(_ kept: [Date], startingAt start: Date) -> UndoOperation {
            let exceptions = SeriesExceptions(window: window, keptSlots: kept,
                                              detached: [DetachedOccurrence(slot: s[0], snapshot: UndoSnapshotFixtures.event(title: "C", startDate: start))])
            return .deleteEvent(id: "S", snapshot: UndoSnapshotFixtures.event(title: "Standup", startDate: s[0],
                recurrence: EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, end: EKRecurrenceEnd(occurrenceCount: 6)), timeZone: zone).withExceptions(exceptions))
        }
        let writtenBack = record([s[0], s[2], s[3], s[4], s[5]], startingAt: s[1])
        let refused = record(s, startingAt: s[1])
        XCTAssertEqual(writtenBack.collisionDecision(host: zone), .writeBack)
        XCTAssertEqual(refused.collisionDecision(host: zone), .refuse(.noUnaccountedSlot))
        for members in [[refused, writtenBack], [writtenBack, refused]] {
            var forecast = RulesAloneForecast()
            for (index, member) in members.enumerated() { forecast.recorded(member, identifier: "R\(index)", anchor: nil, viaStandIn: true) }
            XCTAssertEqual(forecast.expected, [])
            XCTAssertEqual(forecast.collisionRefusal, .noUnaccountedSlot)
        }
    }

    // MARK: - delete_events_batch, the dry run

    func testTheDryRunWithSpanAllWritesTheNoteInTheSeriesRow() async throws {
        let fake = ForecastBatch(forecasts: ["S": forecastOf(2)])
        let answer = try await batch(fake, ["event_ids": .array([.string("S"), .string("U")]), "span": .string("all"), "dry_run": .bool(true)])
        let preview = try rows(answer)
        XCTAssertEqual(preview.first { $0["event_id"] as? String == "S" }?["undo_note"] as? String,
                       CheICalMCPServer.batchPreviewRulesAloneNote(forecastOf(2)))
        XCTAssertNil(preview.first { $0["event_id"] as? String == "U" }?["undo_note"])
        let asked = await fake.forecastAsks
        XCTAssertEqual(asked, ["S"])
    }

    // spec-example: undo-history-discard / the dry run identifies an opaque occurrence by its external identifier
    func testTheDryRunAbstainsAfterAnOpaqueOccurrenceWithTheSeriesExternalIdentifier() async throws {
        let fake = ForecastBatch(forecasts: ["S": forecastOf(1), "Unrelated": forecastOf(2)], identities: [
            "opaque": .init(requested: "opaque", resolved: "opaque", external: "series-uid/RID=42", detached: true),
            "S": .init(requested: "S", resolved: "S", external: "series-uid")
        ])
        let answer = try await batch(fake, ["event_ids": .array(["opaque", "S", "Unrelated"].map(Value.string)),
                                            "span": .string("all"), "dry_run": .bool(true)])
        let preview = try rows(answer)
        XCTAssertNil(preview[1]["undo_note"])
        XCTAssertNotNil(preview[2]["undo_note"])
        let asked = await fake.forecastAsks
        XCTAssertEqual(asked, ["Unrelated"])
    }

    func testTheDryRunAbstainsForAnAliasAfterTheSeriesOrItsFirstOccurrence() async throws {
        let alias = "alias"
        let identity = BatchForecastIdentity(requested: alias, resolved: "S", external: "series-uid")
        for throughFirst in [true, false] {
            let first = throughFirst ? "S/RID=42" : nil
            let fake = ForecastBatch(forecasts: [alias: forecastOf(1)], firstEditRequest: first,
                                     identities: [alias: identity])
            let answer = try await batch(fake, ["event_ids": .array(["S", alias].map(Value.string)),
                                                "span": .string("all"), "dry_run": .bool(true)])
            let preview = try rows(answer)
            XCTAssertEqual(preview[0]["occurrence_id"] as? String, first)
            XCTAssertNil(preview[1]["undo_note"])
            let asked = await fake.forecastAsks
            XCTAssertEqual(asked, [])
        }
    }

    func testTheDryRunAbstainsWhenAnEarlierDetachedRowsSeriesCannotBeNamed() async throws {
        let fake = ForecastBatch(forecasts: ["S": forecastOf(1)], identities: [
            "opaque": .init(requested: "opaque", resolved: "opaque", external: nil, detached: true)
        ])
        let answer = try await batch(fake, ["event_ids": .array(["opaque", "S"].map(Value.string)),
                                            "span": .string("all"), "dry_run": .bool(true)])
        XCTAssertNil(try rows(answer)[1]["undo_note"])
        let asked = await fake.forecastAsks
        XCTAssertEqual(asked, [])
    }

    // spec-example: undo-history-discard / the dry run skips a series after deleting its edited first occurrence
    func testRemovingTheFirstEditKeepsMainsStandInPreviewAndSkipsTheForecast() async throws {
        let first = "S/RID=42"
        let fake = ForecastBatch(forecasts: ["S": forecastOf(1)], firstEditRequest: first, identities: [
            first: .init(requested: first, resolved: "opaque-occurrence", external: nil, detached: true)
        ])
        let before = try rows(try await batch(fake, ["event_ids": .array([.string("S")]),
                                                   "span": .string("all"), "dry_run": .bool(true)]))
        XCTAssertEqual(before.first?["occurrence_id"] as? String, first)
        let answer = try await batch(fake, ["event_ids": .array([.string("S"), .string(first)]),
                                            "span": .string("all"), "dry_run": .bool(true)])
        let preview = try rows(answer)
        XCTAssertEqual(preview.compactMap { $0["event_id"] as? String }, [first, "S"])
        // Main passes the requested identifier to the next row, which picks a plain stand-in.
        let ordinary = try rows(try await batch(ForecastBatch(), ["event_ids": .array([.string("S")]),
                                                                 "span": .string("all"), "dry_run": .bool(true)]))
        let laterRow = try XCTUnwrap(preview.last) as NSDictionary
        let mainRow = try XCTUnwrap(ordinary.first) as NSDictionary
        XCTAssertEqual(laterRow, mainRow)
        let asked = await fake.forecastAsks
        XCTAssertFalse(asked.contains("S"))
    }

    // spec-example: undo-history-discard / the dry run skips later forecasts after an unidentified earlier row
    func testTheDryRunAbstainsAfterAChangedIdentifierWithoutAnExternalSeriesKey() async throws {
        let requested = "old/RID=42"
        for detached in [true, false] {
            let fake = ForecastBatch(forecasts: ["current": forecastOf(1), "other": forecastOf(2)], identities: [
                requested: .init(requested: requested, resolved: "opaque", external: nil, detached: detached)
            ])
            let answer = try await batch(fake, ["event_ids": .array([requested, "current", "other"].map(Value.string)),
                                                "span": .string("all"), "dry_run": .bool(true)])
            let preview = try rows(answer)
            XCTAssertEqual(preview.count, 3)
            XCTAssertTrue(preview.allSatisfy { $0["undo_note"] == nil })
            let asked = await fake.forecastAsks
            XCTAssertEqual(asked, [])
            // The later rows are the ordinary preview's answers: the same call on a store with no forecast at all.
            let ordinary = try rows(try await batch(ForecastBatch(identities: [
                requested: .init(requested: requested, resolved: "opaque", external: nil, detached: detached)
            ]), ["event_ids": .array([requested, "current", "other"].map(Value.string)), "span": .string("all"), "dry_run": .bool(true)]))
            XCTAssertEqual(ordinary.count, 3)
            for index in 1...2 {
                XCTAssertEqual(preview[index] as NSDictionary, ordinary[index] as NSDictionary, "row \(index), detached \(detached)")
            }
        }
    }

    func testTheDryRunKeepsProviderSuffixesOtherThanRID() async throws {
        let requested = "provider/series-A/RID=42"
        let other = "provider/series-B"
        let fake = ForecastBatch(forecasts: [other: forecastOf(1)], identities: [
            requested: .init(requested: requested, resolved: requested, external: nil, detached: true)
        ])
        let answer = try await batch(fake, ["event_ids": .array([requested, other].map(Value.string)),
                                            "span": .string("all"), "dry_run": .bool(true)])
        XCTAssertNotNil(try rows(answer)[1]["undo_note"])
        let asked = await fake.forecastAsks
        XCTAssertEqual(asked, [other])
    }

    func testFirstEditedRouteSuppressesEvenAnUnrelatedLaterForecast() async throws {
        let fake = ForecastBatch(forecasts: ["other": forecastOf(1)], firstEditRequest: "S/RID=42")
        let answer = try await batch(fake, ["event_ids": .array([.string("S"), .string("other")]),
                                            "span": .string("all"), "dry_run": .bool(true)])
        let preview = try rows(answer)
        XCTAssertEqual(preview[0]["occurrence_id"] as? String, "S/RID=42")
        XCTAssertNil(preview[1]["undo_note"])
        let asked = await fake.forecastAsks
        XCTAssertEqual(asked, [])
    }

    func testTheDryRunStopsAtTheListingBudget() async throws {
        let ids = (1...17).map { "series-\($0)" }
        let fake = ForecastBatch(forecasts: Dictionary(uniqueKeysWithValues: ids.map { ($0, forecastOf(1)) }))
        let answer = try await batch(fake, ["event_ids": .array(ids.map(Value.string)),
                                            "span": .string("all"), "dry_run": .bool(true)])
        let preview = try rows(answer)
        XCTAssertEqual(preview.count, 17)
        XCTAssertEqual(preview.filter { $0["undo_note"] != nil }.count, 5)
        XCTAssertNotNil(preview[4]["undo_note"])
        XCTAssertNil(preview[5]["undo_note"])
        let asked = await fake.forecastAsks
        XCTAssertEqual(asked, Array(ids.prefix(5)))
    }

    /// The three row-level notes exclude each other: a row through the first occurrence (#436) and an
    /// occurrence's own row with span future (#452) keep theirs, and the forecast is not asked for them.
    func testTheDryRunAsksTheForecastOnlyForARowThatDeletesWithSpanAll() async throws {
        let through = ForecastBatch(rows: ["S": .deletesThroughFirstOccurrence(start: Date(timeIntervalSinceReferenceDate: 0),
                                                                                 end: Date(timeIntervalSinceReferenceDate: 3600), occurrenceID: "S/RID=1")],
                                    forecasts: ["S": forecastOf(2)])
        let throughRows = try rows(try await batch(through, ["event_ids": .array([.string("S")]), "span": .string("all"), "dry_run": .bool(true)]))
        XCTAssertEqual(throughRows.first?["undo_note"] as? String, CheICalMCPServer.batchPreviewThroughOccurrenceNote)
        let throughAsks = await through.forecastAsks
        XCTAssertEqual(throughAsks, [])

        let following = ForecastBatch(forecasts: ["S/RID=5": forecastOf(2)])
        let followingRows = try rows(try await batch(following, ["event_ids": .array([.string("S/RID=5")]), "span": .string("future"), "dry_run": .bool(true)]))
        XCTAssertEqual(followingRows.first?["undo_note"] as? String, CheICalMCPServer.batchPreviewFollowingOccurrencesNote)
        let followingAsks = await following.forecastAsks
        XCTAssertEqual(followingAsks, [])
    }

    /// By date range with span all every listed occurrence of the series shows its row's answer.
    func testTheDryRunByDateRangeWithSpanAllCarriesTheNote() async throws {
        var args = range
        args["span"] = .string("all"); args["dry_run"] = .bool(true)
        let preview = try rows(try await batch(ForecastBatch(listed: daily("S", count: 3), forecasts: ["S": forecastOf(1)]), args))
        XCTAssertEqual(preview.count, 3)
        for row in preview {
            XCTAssertEqual(row["undo_note"] as? String, CheICalMCPServer.batchPreviewRulesAloneNote(forecastOf(1)))
        }
    }

    /// By date range with span future the dry run does not forecast: another row of the call can make
    /// its undo refuse, which the dry run cannot tell (the real call can, `RulesAloneForecast`).
    func testTheDryRunByDateRangeWithSpanFutureDoesNotForecast() async throws {
        var args = range
        args["span"] = .string("future"); args["dry_run"] = .bool(true)
        let fake = ForecastBatch(listed: daily("S", count: 3), forecasts: ["S": forecastOf(1)])
        let preview = try rows(try await batch(fake, args))
        XCTAssertTrue(preview.allSatisfy { $0["undo_note"] == nil })
        let asked = await fake.forecastAsks
        XCTAssertEqual(asked, [])
    }
}
