import XCTest
@testable import CheICalMCP

/// #539 step 6: the wiring of the forecast that an in-memory store cannot run: the four places that
/// capture a whole series before removal and calculate the forecast from those observations only
/// when the delete records the series. The dry run reuses the already resolved row.
final class SeriesDeleteForecastWiringTests: XCTestCase {
    private static let batchDeclaration = "func deleteEventsBatch( items: [(identifier: String, occurrenceDate: Date?)], span: EKSpan = .thisEvent, slots: [Date?]? = nil ) async throws -> BatchDeleteResult {"

    private func code(_ file: String) throws -> String {
        SourceScan.collapsingWhitespace(SourceScan.strippingComments(try SourcePins.source(file)))
    }

    private func body(_ declaration: String, in file: String = "EventKit/EventKitManager.swift") throws -> String {
        try XCTUnwrap(SourceScan.body(of: declaration, in: try code(file)), declaration)
    }

    /// Asserts each of `pieces` occurs once in `text`, in that order.
    private func assertInOrder(_ pieces: [String], in text: String, _ message: String, file: StaticString = #filePath, line: UInt = #line) {
        var from = text.startIndex
        for piece in pieces {
            XCTAssertEqual(text.components(separatedBy: piece).count - 1, 1, "\(message): once: \(piece)", file: file, line: line)
            guard let found = text.range(of: piece, range: from..<text.endIndex) else {
                return XCTFail("\(message): not after the previous piece: \(piece)", file: file, line: line)
            }
            from = found.upperBound
        }
    }

    /// #560 fix round 1: every whole-series delete records the route its series resolved through, on the record itself,
    /// and the capture helper passes it to the capture: the four call sites, and nothing derives it otherwise.
    func testEveryWholeSeriesDeleteRecordsWhetherItWasReadThroughAStandIn() throws {
        let manager = try code("EventKit/EventKitManager.swift")
        XCTAssertEqual(manager.components(separatedBy: "captureSeriesExceptionsForDelete(").count - 1, 4)
        XCTAssertEqual(manager.components(separatedBy: "anchor: anchor, readThroughStandIn: resolved.viaStandIn)").count - 1, 3)
        XCTAssertEqual(manager.components(separatedBy: "anchor: anchor, readThroughStandIn: resolvedRow.viaStandIn)").count - 1, 1)
        let helper = try body("func captureSeriesExceptionsForDelete(of series: EKEvent, anchor: SeriesDeleteAnchor?, readThroughStandIn: Bool) -> SeriesExceptions? {",
                              in: "EventKit/EventKitManager+SeriesExceptions.swift")
        XCTAssertTrue(helper.contains("SeriesExceptionsUndo.capture(of: series, in: store, readThroughStandIn: readThroughStandIn)"), helper)
        for file in ["EventKit/SeriesExceptionsUndo.swift", "EventKit/SeriesExceptions.swift", "EventKit/DeleteUndo.swift"] {
            XCTAssertEqual(try code(file).components(separatedBy: "readThroughStandIn = true").count - 1, 0, file)
        }
    }

    /// #560: the decision is made from the record with the recorded start (`snapshot.startDate`) before anything is written,
    /// by the undo (`recreateDeletedEvent`, before `store.makeEvent()`) and by the delete's forecast, the same call; the
    /// restorer checks the collision again with the recreated series' start (the safety net).
    func testTheUndoDecidesBeforeTheWriteAndTheRestoreChecksWithTheRecreatedStart() throws {
        let restore = try body("static func restore<Store: SeriesExceptionsStoreSource>(_ exceptions: SeriesExceptions, of restored: Store.Event, writingBack: Bool = false, in store: Store) throws -> SeriesExceptionsRestorer.Outcome {",
                               in: "EventKit/SeriesExceptionsUndo.swift")
        XCTAssertEqual(restore.components(separatedBy: "exceptions: exceptions, seriesStart: store.startDate(of: restored), writingBack: writingBack, generated: generated,").count - 1, 1, restore)
        let recreate = try body("static func recreateDeletedEvent<Store: SeriesExceptionsStoreSource>(_ snapshot: EventSnapshot, calendar: Store.Calendar, in store: Store) throws -> (text: String, outcome: UndoEventOutcome?, newID: String?) {",
                                in: "EventKit/SeriesExceptionsUndo.swift")
        assertInOrder(["if snapshot.restoresFromRules {", "switch CollisionYield.decide(snapshot, host: store.hostZone) {",
                       "case .refuse(let refusal): throw CollisionYield.refusal(refusal, title: snapshot.title)",
                       "case .writeBack: writingBack = true",
                       "let event = store.makeEvent()", "try store.save(event)",
                       "outcome = try restore(exceptions, of: event, writingBack: writingBack, in: store)"], in: recreate, "the decision precedes the first write")
        XCTAssertEqual(recreate.components(separatedBy: "try store.save(").count - 1, 1, "the one save, after the decision")
        let forecast = try body("func forecast(for snapshot: EventSnapshot, previewSlots: [Date]? = nil) -> RulesAloneOnUndo? {", in: "EventKit/DeleteUndo.swift")
        XCTAssertEqual(forecast.components(separatedBy: "if let collision = RulesAloneOnUndo.collisionForecast(of: snapshot, host: zone) { return collision }").count - 1, 1)
        let collision = try body("static func collisionForecast(of snapshot: EventSnapshot, host: TimeZone) -> RulesAloneOnUndo? {", in: "EventKit/DeleteUndo.swift")
        XCTAssertTrue(collision.contains("let decision = CollisionYield.decide(snapshot, host: host)"), collision)
    }

    /// #560: a batch member whose record the undo refuses refuses the whole batch before any member writes: `undoBatch`
    /// checks the whole batch (`collisionUndoRefusal(ofBatch:)`, nested members included) before the restore destinations,
    /// `restore_available` and the per-member pre-check (#236 D4). Verify r7 row 7: the per-member check that duplicated it
    /// in `verifyHistoryTarget` could not be reached and is gone.
    func testABatchRefusalPrecedesEveryWrite() throws {
        let verify = try body("func verifyHistoryTarget(of operation: UndoOperation, verb: UndoHistoryVerb) async throws {", in: "EventKit/EventKitManager+UndoGuard.swift")
        assertInOrder(["try verifyBatchMemberRestorable(operation, verb: verb)",
                       "_ = try await verifiedHistoryTarget(of: operation, verb: verb)"], in: verify, "the batch pre-check")
        XCTAssertFalse(verify.contains("collisionUndoRefusal"), verify)
        let undoBatch = try body("func undoBatch(_ ops: [UndoOperation], restoreAvailable: Bool = false) async throws -> (message: String, differing: [UndoRestoredDifference], events: [UndoEventOutcome], notFollowed: [Int]) {")
        assertInOrder(["try verifyBatchMemberRestorable(.batch(ops), verb: .undo)",
                       "if let refusal = UndoOperation.collisionUndoRefusal(ofBatch: ops, host: TimeZone.current) { throw refusal }",
                       "if restoreAvailable { return try await undoBatchRestoringAvailable(ops) }",
                       "try await verifyRestoreDestinations(of: ops, verb: .undo)",
                       "let outcome = try await UndoBatchExecution.run(",
                       "check: { try await self.verifyHistoryTarget(of: $0, verb: .undo) },",
                       "restore: { try await self.undoBatchMember($0) },",
                       // Verify r6 finding 18: the partial answer's member error is `writeFailureLog`, which gives a
                       // trusted error's message verbatim (the #560 refusal is one), as the net test assumes.
                       "describe: { EventKitErrorSanitizer.writeFailureLog(handler: \"undo\", identifier: \"batch member\", error: $0) })"],
                      in: undoBatch, "undoBatch checks every member through verifyHistoryTarget")
        // With restore_available, the members run through `undoBatch` itself, so the same check applies.
        let partial = try body("func undoBatchRestoringAvailable(_ ops: [UndoOperation]) async throws -> (message: String, differing: [UndoRestoredDifference], events: [UndoEventOutcome], notFollowed: [Int]) {")
        XCTAssertTrue(partial.contains("runMembers: { members in try await self.undoBatch(members) })"), partial)
        let found = try body("func firstCollisionRefusal(host: TimeZone) -> (refusal: CollisionYield.Refusal, title: String)? {", in: "EventKit/CollisionYield.swift")
        XCTAssertTrue(found.contains("case .batch(let members): return members.lazy.compactMap { $0.firstCollisionRefusal(host: host) }.first"), found)
    }

    func testTheRealForecastDoesNotQueryTheStoreAgain() throws {
        let source = try code("EventKit/EventKitManager+SeriesExceptions.swift")
        XCTAssertFalse(source.contains("wholeSeriesBaseline("),
                       "the delete already captured the series before removal")
    }

    func testEachCapturePointObservesItsRecordBeforeRemoval() throws {
        let single = try body("func deleteEvent(identifier: String, span: EKSpan = .thisEvent, occurrenceDate: Date? = nil) async throws -> RulesAloneOnUndo? {")
        let futureBatch = try body(Self.batchDeclaration)
        for (path, resolution) in [(single, "resolved"), (futureBatch, "resolvedRow")] {
            assertInOrder(["seriesExceptions: { self.captureSeriesExceptionsForDelete(of: masterEvent, anchor: anchor, readThroughStandIn: \(resolution).viaStandIn) })",
                           "try eventStore.remove(occurrence, span: span)"], in: path, "span future")
        }
        for declaration in ["func deleteEventSeries(identifier: String) async throws -> SeriesDeleteRoute {",
                            "func deleteEventSeriesBatch(identifiers: [String]) async throws -> BatchDeleteResult {"] {
            assertInOrder(["EventSnapshot.recordingSeriesDelete(of: event, capture: { self.captureSeriesExceptionsForDelete(of: event, anchor: anchor, readThroughStandIn: resolved.viaStandIn) })",
                           "try eventStore.remove(event, span: .futureEvents)"], in: try body(declaration), "span all")
        }
    }

    func testTheCountLeavesFromTheRecordTheDeleteMade() throws {
        assertInOrder(["let record = snapshots.record(for: kind)", "await CalendarUndoManager.shared.record(record)",
                       "return RulesAloneForecast.expected(of: record, unplacedEdits: {",
                       "RulesAloneOnUndo.forecast(for: snapshots.series, anchor: anchor, viaStandIn: span == .futureEvents && resolved.viaStandIn)"],
                      in: try body("func deleteEvent(identifier: String, span: EKSpan = .thisEvent, occurrenceDate: Date? = nil) async throws -> RulesAloneOnUndo? {"),
                      "delete_event")
        assertInOrder(["await CalendarUndoManager.shared.record(.deleteEvent(id: removedID, snapshot: snapshot))",
                       "return .series(unplacedEdits: RulesAloneOnUndo.forecast(for: snapshot, anchor: anchor, viaStandIn: resolved.viaStandIn))"],
                      in: try body("func deleteEventSeries(identifier: String) async throws -> SeriesDeleteRoute {"), "delete_event span all")
        assertInOrder(["undoOperations.append(record)",
                       "forecast.recorded(record, identifier: id, anchor: anchor, viaStandIn: resolved.viaStandIn)",
                       "rulesAloneOnUndo: forecast.expected"],
                      in: try body("func deleteEventSeriesBatch(identifiers: [String]) async throws -> BatchDeleteResult {"), "batch span all")
        assertInOrder(["let record = snapshots.record(for: kind)", "undoOperations.append(record)",
                       "forecast.recorded(record, identifier: item.identifier, anchor: anchor,",
                       "viaStandIn: span == .futureEvents && hadRules && item.occurrenceDate != nil && resolvedRow.viaStandIn)",
                       "rulesAloneOnUndo: forecast.expected"], in: try body(Self.batchDeclaration), "batch span future")
    }

    func testTheCountReadsTheFirstSlotAsTheCheckOf503Does() throws {
        let source = try code("EventKit/DeleteUndo.swift")
        XCTAssertTrue(source.contains("guard !viaStandIn, series.hasRecurrenceRules, !series.isDetached else { return nil }"))
        // #560: the collision is decided from the record before the first-slot proof and the projection.
        assertInOrder(["guard let exceptions = snapshot.exceptions, !exceptions.detached.isEmpty,",
                       "if let collision = RulesAloneOnUndo.collisionForecast(of: snapshot, host: zone) { return collision }",
                       "let first = DeletedOccurrenceCheck.firstSlot(",
                       "guard let first, DeletedOccurrenceCheck.baseline(firstSlot: first, firstIsEdited: firstIsEdited, startDate: start) == .stored,",
                       "SeriesExceptionsPlanner.unplacedEdits(", "return RulesAloneOnUndo(edits: edits)"],
                      in: try body("func forecast(for snapshot: EventSnapshot, previewSlots: [Date]? = nil) -> RulesAloneOnUndo? {", in: "EventKit/DeleteUndo.swift"),
                      "the count")
        let capture = try body("func captureSeriesExceptionsForDelete(of series: EKEvent, anchor: SeriesDeleteAnchor?, readThroughStandIn: Bool) -> SeriesExceptions? {",
                               in: "EventKit/EventKitManager+SeriesExceptions.swift")
        assertInOrder(["if let anchor { store.observeForForecast = anchor.observe }",
                       "return SeriesExceptionsUndo.capture(of: series, in: store, readThroughStandIn: readThroughStandIn)"], in: capture, "capture observations only")
        XCTAssertFalse(try code("EventKit/EventKitManager+SeriesUpdateUndo.swift").contains("captureSeriesExceptionsForDelete("))
    }

    func testTheModelChecksTheAnchorBeforeReportingAMissingEdit() throws {
        let source = try code("EventKit/SeriesExceptions.swift")
        let projection = try XCTUnwrap(SourceScan.body(of: "static func projectedSlots(", in: source))
        assertInOrder(["for window in windows", "taken.insert(slot)"], in: projection, "the model preserves listing order")
        let declaration = "static func unplacedEdits(_ exceptions: SeriesExceptions, firstSlot: Date, slotsListed: [Date]) -> Int? {"
        let check = try XCTUnwrap(SourceScan.body(of: declaration, in: source))
        assertInOrder(["guard !inWindows(firstSlot, exceptions.windows) || generated.contains(firstSlot),",
                       "exceptions.keptSlots.allSatisfy(generated.contains)",
                       "return exceptions.detached.filter { !generated.contains($0.slot) }.count"],
                      in: check, "the forecast checks the anchor before counting")
    }

    func testTheDryRunReadsTheResolvedIdentityInBothDeletionArms() throws {
        let source = try code("EventBatchDeletionSource.swift")
        assertInOrder(["BatchForecastIdentity(requested: identifier, resolved: occurrence.eventIdentifier, external: occurrence.calendarItemExternalIdentifier, throughFirstOccurrence: true)",
                       "return .deletesThroughFirstOccurrence(start: start, end: end, occurrenceID: first.id, isAllDay: occurrence.isAllDay, timeZone: occurrence.timeZone, identity: identity)",
                       "BatchForecastIdentity(requested: identifier, resolved: event.eventIdentifier, external: event.calendarItemExternalIdentifier, detached: event.isDetached)",
                       "return .deletes(start: start, end: end, isAllDay: event.isAllDay, timeZone: event.timeZone, forecast: estimate)"], in: source, "record the fetched identity on either route")
    }

    func testBatchDefersForecastWorkUntilStructuralRefusalsAreKnown() throws {
        let future = try body(Self.batchDeclaration)
        assertInOrder(["anchor = span == .futureEvents && !forecast.isSuppressed",
                       "let record = snapshots.record(for: kind)", "undoOperations.append(record)",
                       "forecast.recorded(record, identifier: item.identifier, anchor: anchor,",
                       "viaStandIn: span == .futureEvents && hadRules && item.occurrenceDate != nil && resolvedRow.viaStandIn)",
                       "rulesAloneOnUndo: forecast.expected"], in: future, "the batch queues only committed records")
    }

    func testCaptureOnlyCollectsInputsAndRefusedBatchesDiscardPendingWork() throws {
        let file = "EventKit/DeleteUndo.swift"
        let observe = try body("func observe(_ occurrence: SeriesExceptionsPlanner.ObservedOccurrence) {", in: file)
        XCTAssertFalse(observe.contains("UndoPostState.ruleSlot("))
        let queued = try body("mutating func recorded(_ record: UndoOperation, identifier: String, anchor: SeriesDeleteAnchor?, viaStandIn: Bool = false) {", in: file)
        XCTAssertEqual(queued.components(separatedBy: "isSuppressed = true pending.removeAll()").count - 1, 2, "both refusals discard the pending work")
        // Both real batch deletes hand the queue's refusal to the handler, which gives the call's note (verify r6 row 2).
        let manager = try code("EventKit/EventKitManager.swift")
        XCTAssertEqual(manager.components(separatedBy: "rulesAloneOnUndo: forecast.expected, undoRefusedByCollision: forecast.collisionRefusal").count - 1, 2)
        // Verify r8 row 15: a record that drops the call's undo clears the collision's refusal and stops later ones.
        assertInOrder(["if record.batchMemberUndoRefusal != nil", "dropsTheCallsUndo = true collisionRefusal = nil",
                       "if !dropsTheCallsUndo, collisionRefusal == nil, let found = record.firstCollisionRefusal(host: TimeZone.current) { collisionRefusal = found.refusal",
                       "guard !isSuppressed, case .deleteEvent", "anchor != nil || viaStandIn",
                       "pending.append((identifier, { RulesAloneOnUndo.forecast(for: snapshot, anchor: anchor, viaStandIn: viaStandIn) }))"],
                      in: queued, "defer the computation until all records can be undone")
    }

    /// #560 fix round 4: the dry run gives no forecast through a stand-in. Its preview capture runs only through
    /// `SeriesDeleteAnchor.preview`, which a stand-in row does not get (no anchor: its first slot is not proven), so no
    /// record is captured to decide the #560 reason from; a capture admitted without the projection would be a new
    /// listing rule. The real deletes decide it from their record (`RulesAloneOnUndo.forecast(for:anchor:viaStandIn:)`).
    func testTheDryRunCapturesNothingThroughAStandIn() throws {
        let source = try code("EventBatchDeletionSource.swift")
        assertInOrder(["guard let anchor = SeriesDeleteAnchor(of: event, viaStandIn: resolved.viaStandIn) else { return (0, nil) }",
                       "return anchor.preview(of: event, in: store, snapshot: EventSnapshot(from: event),"],
                      in: source, "the dry run's capture needs the anchor")
        let anchor = try code("EventKit/DeleteUndo.swift")
        XCTAssertEqual(anchor.components(separatedBy: "guard !viaStandIn, series.hasRecurrenceRules, !series.isDetached else { return nil }").count - 1, 1)
    }

    func testPreviewUsesTheCaptureListingPlanAndRemainingBudget() throws {
        let preview = try code("EventBatchDeletionSource.swift")
        assertInOrder(["context.read(identity)", "remainingListings in", "remainingListings: remainingListings"],
                      in: preview, "the preview passes the call's remaining listing budget")
        let capture = try code("EventKit/SeriesExceptionsUndo.swift")
        let start = try XCTUnwrap(capture.range(of: "let fromFirst")).lowerBound
        let end = try XCTUnwrap(capture.range(of: "let observed = observedOccurrences")).lowerBound
        assertInOrder(["guard admitPreview?(windows, ranges) ?? true else { return nil }", "over: ranges, in: store"],
                      in: String(capture[start..<end]), "the count-series capture checks exact query ranges before listing")
    }

    func testTheDryRunForecastsTheRowAsTheRealCallRecordsIt() throws {
        let source = try code("EventBatchDeletionSource.swift")
        assertInOrder(["guard let resolved = try freshEventWithOrigin(",
                       "if spanAll, let refusal = try seriesDeleteRefusal(",
                       "let start: Date = event.startDate, end: Date = event.endDate", "context.read(identity)",
                       "store.observeForForecast = anchor.observe", "return anchor.preview(of: event, in: store",
                       "return .deletes(start: start, end: end, isAllDay: event.isAllDay, timeZone: event.timeZone, forecast: estimate)"], in: source, "the read-only preview")
        let handler = try body("private func previewDeletionRowsAndNote(_ eventIds: [String], spanStr: String) async -> (rows: [[String: Any]], callNote: String?) {", in: "Server.swift")
        // #560 (verify r6 row 2): a row whose undo would be refused clears every row's forecast; the call says so once.
        assertInOrder(["if collisionRefusal == nil, case .refuse(let refusal)? = note.collision { collisionRefusal = refusal }",
                       "guard let collisionRefusal else { return (preview, nil) }",
                       "for index in forecastRows { preview[index][\"undo_note\"] = nil }",
                       "return (preview, Self.batchPreviewCollisionRefusedNote(collisionRefusal))"], in: handler, "the dry run's call note")
        assertInOrder(["goneInTheCall: gone, forecast: spanAll ? forecast : nil)",
                       "gone.insert(id) if let estimate", "forecast.record(estimate.identity, listings: estimate.listings)",
                       "case .deletesThroughFirstOccurrence(let start, let end, let occurrenceID, let isAllDay, let timeZone, let identity): if spanAll { gone.insert(id)"],
                      in: handler, "preserve main's requested identifiers")
    }
}
