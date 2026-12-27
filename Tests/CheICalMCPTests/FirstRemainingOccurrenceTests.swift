import CheMCPKit
import XCTest
@testable import CheICalMCP

/// Pure-unit tests for resolving a series whose first occurrence was deleted (#326, root cause #284).
///
/// For such a series `event(withIdentifier: <series id>)` still returns the series object, but its
/// `refresh()` returns false, so `freshEvent` returned nil and move, update, copy and delete all
/// reported "Event not found" (device, iCloud, 2026-10-19). The remaining occurrences are still
/// listed with the series identifier, so the earliest of them stands in for the series. Which
/// listed event qualifies is decided here; the narrow conditions keep a detached occurrence
/// (no rules of its own, so a caller would treat it as a one-off) and a different series out.
final class FirstRemainingOccurrenceTests: XCTestCase {

    private let day: TimeInterval = 86_400
    private let start = Date(timeIntervalSinceReferenceDate: 800_000_000)

    private func candidate(_ id: String?, detached: Bool = false, rules: Bool = true, dayOffset: Double,
                           slotOffset: Double? = nil, sameSeriesByExternalID: Bool = false) -> FirstRemainingOccurrence.Candidate {
        .init(eventIdentifier: id, isDetached: detached, hasRecurrenceRules: rules,
              start: start.addingTimeInterval(dayOffset * day),
              slot: slotOffset.map { start.addingTimeInterval($0 * day) },
              sameSeriesByExternalID: sameSeriesByExternalID)
    }

    func testTheEarliestOccurrenceOfTheSeriesIsPicked() {
        let listed = [candidate("S", dayOffset: 14), candidate("S", dayOffset: 7), candidate("S", dayOffset: 21)]
        XCTAssertEqual(FirstRemainingOccurrence.pick(listed, identifier: "S"), 1)
    }

    func testAnotherSeriesAndAnEditedOccurrenceAreNotPicked() {
        let listed = [
            candidate("T", dayOffset: 1),                              // another series
            candidate("S/RID=1", detached: true, rules: false, dayOffset: 12, slotOffset: 12), // edited, after the stand-in
            candidate("S", detached: true, dayOffset: 30, slotOffset: 30), // detached even though it kept the id (after the stand-in)
            candidate("S", rules: false, dayOffset: 4),                // a one-off sharing the id: not the series
            candidate(nil, dayOffset: 5),
            candidate("S", dayOffset: 9)
        ]
        XCTAssertEqual(FirstRemainingOccurrence.pick(listed, identifier: "S"), 5)
    }

    func testNothingIsPickedWhenTheSeriesHasNoOccurrenceLeft() {
        XCTAssertNil(FirstRemainingOccurrence.pick([], identifier: "S"))
        XCTAssertNil(FirstRemainingOccurrence.pick([candidate("T", dayOffset: 1), candidate("S", detached: true, dayOffset: 2)],
                                                   identifier: "S"))
    }

    func testTheIdentifierMustMatchExactlyNotByPrefix() {
        XCTAssertNil(FirstRemainingOccurrence.pick([candidate("S2", dayOffset: 1), candidate("S/RID=5", dayOffset: 2)],
                                                   identifier: "S"))
    }

    /// Ties go to the one listed first, so the answer does not depend on sort stability.
    func testTwoOccurrencesStartingTogetherGiveTheFirstListed() {
        XCTAssertEqual(FirstRemainingOccurrence.pick([candidate("S", dayOffset: 3), candidate("S", dayOffset: 3)], identifier: "S"), 0)
    }

    /// An occurrence edited on its own whose slot is before the stand-in would be left behind by a
    /// write from the stand-in (a delete or update with `.futureEvents` covers its slot onward):
    /// the call would report success with part of the series untouched (verify round 1, #326). The
    /// series then stays not found (single occurrences can still be deleted or updated with span `this`).
    func testASeriesWithAnEditedOccurrenceBeforeTheStandInIsNotResolved() {
        let listed = [candidate("S", dayOffset: 14),
                      candidate("S/RID=5", detached: true, rules: false, dayOffset: 8, slotOffset: 7)]
        XCTAssertNil(FirstRemainingOccurrence.pick(listed, identifier: "S"))
    }

    /// #416: the `event_ids` dry run judges the bare id as if the occurrences this call deletes
    /// first were gone, as they are when the real call reaches that row. Only those: another edited
    /// occurrence before the stand-in still blocks it.
    func testAnEditedOccurrenceTheCallDeletesFirstDoesNotBlock() {
        let listed = [candidate("S/RID=1", detached: true, rules: false, dayOffset: 2, slotOffset: 0),
                      candidate("S", dayOffset: 7),
                      candidate("S", dayOffset: 14)]
        XCTAssertNil(FirstRemainingOccurrence.pick(listed, identifier: "S"))
        XCTAssertEqual(FirstRemainingOccurrence.pick(listed, identifier: "S", goneInTheCall: ["S/RID=1"]), 1)
        XCTAssertNil(FirstRemainingOccurrence.pick(listed, identifier: "S", goneInTheCall: ["S/RID=9"]))
        XCTAssertNil(FirstRemainingOccurrence.pick(listed + [candidate("S/RID=2", detached: true, rules: false, dayOffset: 3, slotOffset: 3)],
                                                   identifier: "S", goneInTheCall: ["S/RID=1"]))
    }

    /// The refusal is conservative about how an edited occurrence is tied to its series (verify
    /// round 2): a detached occurrence that kept the bare series id, and one that other stores give
    /// an unrelated identifier but the same iCalendar UID (the external identifier), count too.
    func testAnEditedOccurrenceKeepingTheBareIdOrTheSameUIDAlsoBlocks() {
        XCTAssertNil(FirstRemainingOccurrence.pick(
            [candidate("S", dayOffset: 14), candidate("S", detached: true, dayOffset: 3, slotOffset: 3)], identifier: "S"))
        XCTAssertNil(FirstRemainingOccurrence.pick(
            [candidate("S", dayOffset: 14),
             candidate("unrelated-id", detached: true, rules: false, dayOffset: 3, slotOffset: 3, sameSeriesByExternalID: true)],
            identifier: "S"))
        XCTAssertEqual(FirstRemainingOccurrence.pick(
            [candidate("S", dayOffset: 14), candidate("unrelated-id", detached: true, rules: false, dayOffset: 3, slotOffset: 3)],
            identifier: "S"), 0, "an unrelated detached event is not the series' edited occurrence")
    }

    /// A move changes the calendar of the whole series and a copy copies one occurrence, so neither
    /// leaves an edited occurrence behind (device, iCloud, 2026-10-20: a move from the stand-in
    /// with an edited occurrence before it moved all 16 events; a delete from it left that
    /// occurrence in place). They resolve the stand-in without the edited-before refusal
    /// (verify round 4); deletes and updates keep it.
    func testTheEditedBeforeRefusalCanBeSwitchedOffForMoveAndCopy() {
        let listed = [candidate("S", dayOffset: 14),
                      candidate("S/RID=5", detached: true, rules: false, dayOffset: 8, slotOffset: 7)]
        XCTAssertNil(FirstRemainingOccurrence.pick(listed, identifier: "S"))
        XCTAssertNil(FirstRemainingOccurrence.pick(listed, identifier: "S", refuseWhenEditedBefore: true))
        XCTAssertEqual(FirstRemainingOccurrence.pick(listed, identifier: "S", refuseWhenEditedBefore: false), 0)
    }

    /// The refusal of span future at the stand-in itself turns on `<=`: an occurrence that starts
    /// at the stand-in is the stand-in (refused), a later one is not (verify round 4: nothing
    /// pinned the operator).
    func testSpanFutureAtTheStandInIsRefusedAndLaterOccurrencesAreNot() {
        let standIn = start
        XCTAssertTrue(FirstRemainingOccurrence.refusesFutureUpdate(viaStandIn: true, isFutureSpan: true,
                                                                   occurrenceStart: standIn, standInStart: standIn))
        XCTAssertTrue(FirstRemainingOccurrence.refusesFutureUpdate(viaStandIn: true, isFutureSpan: true,
                                                                   occurrenceStart: standIn.addingTimeInterval(-day), standInStart: standIn))
        XCTAssertFalse(FirstRemainingOccurrence.refusesFutureUpdate(viaStandIn: true, isFutureSpan: true,
                                                                    occurrenceStart: standIn.addingTimeInterval(day), standInStart: standIn))
        XCTAssertFalse(FirstRemainingOccurrence.refusesFutureUpdate(viaStandIn: false, isFutureSpan: true,
                                                                    occurrenceStart: standIn, standInStart: standIn), "a healthy series is never refused")
        XCTAssertFalse(FirstRemainingOccurrence.refusesFutureUpdate(viaStandIn: true, isFutureSpan: false,
                                                                    occurrenceStart: standIn, standInStart: standIn))
    }

    /// An occurrence's own id is not a way round this refusal, which is about an unedited first
    /// occurrence left: updating from a later edited occurrence splits the series too (device,
    /// iCloud, 2026-10-20 and #416), so the message does not recommend it.
    func testTheRefusalDoesNotRecommendAnOccurrencesOwnId() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Sources/CheICalMCP/EventKit/EventKitManager.swift")
        let source = try String(contentsOf: url, encoding: .utf8)
        let line = try XCTUnwrap(source.components(separatedBy: "\n").first { $0.contains("static let standInSplitReason") })
        XCTAssertFalse(line.contains("own id"), line)
    }

    /// Which spans keep the refusal (verify round 5): a write that covers the rest of the series
    /// (`.futureEvents`, and every whole-series write) leaves an earlier edited occurrence behind;
    /// one occurrence (`.thisEvent`) cannot, so it is not refused. Without this a delete of one
    /// occurrence was refused while a move of one occurrence was not.
    func testOnlyWritesThatCoverTheRestOfTheSeriesKeepTheEditedBeforeRefusal() {
        XCTAssertFalse(FirstRemainingOccurrence.refusesEditedBefore(span: .thisEvent))
        XCTAssertTrue(FirstRemainingOccurrence.refusesEditedBefore(span: .futureEvents))
        XCTAssertTrue(FirstRemainingOccurrence.refusesEditedBefore(span: .thisEvent, wholeSeries: true))
    }

    /// A move across accounts is done by EventKit as a create plus a delete, and the delete from
    /// the stand-in is the write that leaves an earlier edited occurrence behind (verify round 5);
    /// the exemption was only shown within one iCloud account. Unknown sources count as different.
    func testAMoveAcrossAccountsKeepsTheEditedBeforeRefusal() {
        XCTAssertFalse(FirstRemainingOccurrence.movesAcrossAccounts(fromSourceID: "icloud", toSourceID: "icloud"))
        XCTAssertTrue(FirstRemainingOccurrence.movesAcrossAccounts(fromSourceID: "icloud", toSourceID: "google"))
        XCTAssertTrue(FirstRemainingOccurrence.movesAcrossAccounts(fromSourceID: nil, toSourceID: "icloud"))
        XCTAssertTrue(FirstRemainingOccurrence.movesAcrossAccounts(fromSourceID: "icloud", toSourceID: nil))
    }

    /// Which writes through the stand-in are the whole-series cross-account write (verify round 7):
    /// a move of the whole series, a calendar change in update_event (which moves the whole series
    /// even with span this, device), and a change of the recurrence rules (a series-level property
    /// like the calendar). A single occurrence moved to another account (span this with an
    /// occurrence date) is a copy plus a one-occurrence delete, as safe as deleting one.
    func testWhichStandInWritesAreRefused() {
        typealias F = FirstRemainingOccurrence
        // move
        XCTAssertTrue(F.refusesMoveThroughStandIn(viaStandIn: true, wholeSeries: true, acrossAccounts: true))
        XCTAssertFalse(F.refusesMoveThroughStandIn(viaStandIn: true, wholeSeries: false, acrossAccounts: true), "one occurrence")
        XCTAssertFalse(F.refusesMoveThroughStandIn(viaStandIn: true, wholeSeries: true, acrossAccounts: false), "same account")
        XCTAssertFalse(F.refusesMoveThroughStandIn(viaStandIn: false, wholeSeries: true, acrossAccounts: true), "a healthy series is never refused")
        // update_event
        XCTAssertTrue(F.refusesUpdateThroughStandIn(viaStandIn: true, changesAccount: true, changesRecurrence: false))
        XCTAssertTrue(F.refusesUpdateThroughStandIn(viaStandIn: true, changesAccount: false, changesRecurrence: true))
        XCTAssertFalse(F.refusesUpdateThroughStandIn(viaStandIn: true, changesAccount: false, changesRecurrence: false))
        XCTAssertFalse(F.refusesUpdateThroughStandIn(viaStandIn: false, changesAccount: true, changesRecurrence: true), "a healthy series is never refused")
    }

    func testTheRefusalsAreWiredAndRunBeforeAnyFieldIsAssigned() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Sources/CheICalMCP/EventKit/EventKitManager.swift")
        let source = try String(contentsOf: url, encoding: .utf8)
        // Bounded by updateEvent's own body, not a fixed prefix that new code pushes past (#383 verify).
        let body = try XCTUnwrap(SourcePins.body(of: "func updateEvent(", in: source))
        let refusal = try XCTUnwrap(body.range(of: "FirstRemainingOccurrence.refusesUpdateThroughStandIn("))
        let firstField = try XCTUnwrap(body.range(of: "if let t = title { event.title = t }"))
        XCTAssertLessThan(refusal.lowerBound, firstField.lowerBound, "before the first field of the event is assigned")
        // PR #505 round 4: moveEvent's own body, not a fixed prefix the #503 account check pushed past.
        let moveBody = try XCTUnwrap(SourcePins.body(of: "func moveEvent(", in: source))
        XCTAssertTrue(moveBody.contains("FirstRemainingOccurrence.refusesMoveThroughStandIn("))
        let moveRefusal = try XCTUnwrap(moveBody.range(of: "FirstRemainingOccurrence.refusesMoveThroughStandIn("))
        let firstWrite = try XCTUnwrap(moveBody.range(of: "defer { markNeedsRefresh() }"))
        XCTAssertLessThan(moveRefusal.lowerBound, firstWrite.lowerBound)
    }

    /// #335: a bare id that `list_events` lists, refused only because an occurrence edited on its
    /// own sits before the stand-in, says so instead of "Event not found". Every other case stays
    /// "Event not found": nothing stored, a series that refreshes (it was found), a series with no
    /// stand-in even without the refusal (gone, or nothing left), and a stored object that is not
    /// recurring.
    func testTheEditedBeforeHintAppliesOnlyWhenTheRefusalAloneHidesTheSeries() {
        typealias F = FirstRemainingOccurrence
        XCTAssertTrue(F.hintsEditedBefore(stored: true, refreshes: false, recurring: true, standInIgnoringTheRefusal: true))
        XCTAssertFalse(F.hintsEditedBefore(stored: false, refreshes: false, recurring: true, standInIgnoringTheRefusal: true))
        XCTAssertFalse(F.hintsEditedBefore(stored: true, refreshes: true, recurring: true, standInIgnoringTheRefusal: true))
        XCTAssertFalse(F.hintsEditedBefore(stored: true, refreshes: false, recurring: false, standInIgnoringTheRefusal: true))
        XCTAssertFalse(F.hintsEditedBefore(stored: true, refreshes: false, recurring: true, standInIgnoringTheRefusal: false), "gone")
    }

    /// #335 item 1: a series whose first occurrence was deleted and whose remaining occurrences were
    /// all edited on their own has no stand-in even without the refusal (an edited occurrence is
    /// never one). `list_events` still lists it, so it gets its own explanation, only when edited
    /// occurrences really exist; a series with nothing left stays "Event not found".
    func testTheAllEditedHintNeedsEditedOccurrencesAndNoStandIn() {
        typealias F = FirstRemainingOccurrence
        XCTAssertTrue(F.hintsAllEdited(stored: true, refreshes: false, recurring: true, standInIgnoringTheRefusal: false, editedOccurrences: true))
        XCTAssertFalse(F.hintsAllEdited(stored: true, refreshes: false, recurring: true, standInIgnoringTheRefusal: false, editedOccurrences: false), "nothing left")
        XCTAssertFalse(F.hintsAllEdited(stored: true, refreshes: false, recurring: true, standInIgnoringTheRefusal: true, editedOccurrences: true), "a stand-in exists: the edited-before hint applies, not this one")
        XCTAssertFalse(F.hintsAllEdited(stored: false, refreshes: false, recurring: true, standInIgnoringTheRefusal: false, editedOccurrences: true))
        XCTAssertFalse(F.hintsAllEdited(stored: true, refreshes: true, recurring: true, standInIgnoringTheRefusal: false, editedOccurrences: true))
        XCTAssertFalse(F.hintsAllEdited(stored: true, refreshes: false, recurring: false, standInIgnoringTheRefusal: false, editedOccurrences: true))
    }

    /// A stand-in candidate that exists keeps the all-edited hint off even when it failed to
    /// refresh later (the facts come from the candidates, not from a refresh).
    func testAStandInCandidateIsCountedBeforeItsRefresh() {
        typealias C = FirstRemainingOccurrence.Candidate
        let d = Date(timeIntervalSinceReferenceDate: 800_000_000)
        let plain = C(eventIdentifier: "S", isDetached: false, hasRecurrenceRules: true, start: d)
        let edited = C(eventIdentifier: "S/RID=1", isDetached: true, hasRecurrenceRules: false, start: d)
        XCTAssertTrue(FirstRemainingOccurrence.hasStandInCandidate([plain, edited], identifier: "S"))
        XCTAssertFalse(FirstRemainingOccurrence.hasStandInCandidate([edited], identifier: "S"), "an edited occurrence is never a stand-in")
        XCTAssertFalse(FirstRemainingOccurrence.hasStandInCandidate([], identifier: "S"))
    }

    func testAnEditedOccurrenceIsADetachedCandidate() {
        typealias C = FirstRemainingOccurrence.Candidate
        let d = Date(timeIntervalSinceReferenceDate: 800_000_000)
        let edited = C(eventIdentifier: "S/RID=1", isDetached: true, hasRecurrenceRules: false, start: d)
        let plain = C(eventIdentifier: "S", isDetached: false, hasRecurrenceRules: true, start: d)
        XCTAssertTrue(FirstRemainingOccurrence.hasEditedOccurrence([plain, edited]))
        XCTAssertFalse(FirstRemainingOccurrence.hasEditedOccurrence([plain]))
        XCTAssertFalse(FirstRemainingOccurrence.hasEditedOccurrence([]))
    }

    /// Device (iCloud, 2026-10-26): with every remaining occurrence edited on its own, the bare id
    /// is not found even with `occurrence_date` and span `this`, while the id `list_events` gives
    /// each occurrence (ending `/RID=…`) updates that one occurrence. The text says only that.
    func testTheAllEditedHintPointsAtTheOccurrenceIdsFromTheListing() {
        let reason = EventKitManager.standInAllEditedReason
        for word in ["list_events", "RID", "found for it"] {
            XCTAssertTrue(reason.contains(word), "the hint should name '\(word)': \(reason)")
        }
        XCTAssertFalse(reason.contains("every remaining occurrence"), "the scan is bounded: it cannot claim every occurrence")
        // #428 verify r2: span 'all' through the series' id does reach the earliest of them now
        // (the update's ids and the delete measured on iCloud, 2026-11-08).
        XCTAssertTrue(reason.contains("except update_event and delete_event with span 'all', which go through the earliest of them"), reason)
        XCTAssertFalse(reason.contains("move"), "no stand-in exists, so a move cannot work")
        XCTAssertFalse(reason.contains("copy"))
    }

    /// verify r5 (LOW): the "otherwise" case does not contradict the move the hint offers, covers an
    /// id with no /RID= part, and span future names only what it takes in these shapes.
    func testTheOtherwiseCaseAndTheSpanFutureFieldsAreStated() {
        for text in [EventKitManager.standInEditedBeforeReason, EventKitManager.standInEditedBeforeBatchReason] {
            XCTAssertTrue(text.contains("Otherwise (it starts later than another occurrence, or its identifier does not name it as an occurrence of this series) nothing else updates or deletes the series as a whole yet."), text)
            XCTAssertFalse(text.contains("nothing reaches the series as a whole"), text)
            XCTAssertTrue(text.contains("span 'future' through the id of a later occurrence edited on its own takes title, notes, location and recurrence."), text)
            XCTAssertFalse(text.contains("takes the same fields"), text)
        }
        let all = EventKitManager.standInAllEditedReason
        XCTAssertTrue(all.contains("Otherwise (it starts later than another occurrence, or its identifier does not name it as an occurrence of this series) only single occurrences can be updated or deleted."), all)
    }

    func testTheHintNamesWhatWorksAndIsFixedText() throws {
        let reason = EventKitManager.standInEditedBeforeReason
        for word in ["occurrence_date", "span 'this'", "move", "copy"] {
            XCTAssertTrue(reason.contains(word), "the hint should name '\(word)': \(reason)")
        }
        // #416 measured it: the occurrence that comes first reaches the series; #428 goes there
        // through the series' id. A later edited occurrence does not reach the series.
        XCTAssertTrue(reason.contains("When the occurrence that comes first in the series was edited on its own and its start is not later than any other occurrence's original or shown start, update_event and delete_event with span 'all' through the series' id go through it"), reason)
        XCTAssertFalse(reason.contains("RID"))
    }

    func testEveryRefusalSiteReportsTheHintThroughOneHelper() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Sources/CheICalMCP/EventKit/EventKitManager.swift")
        let source = try String(contentsOf: url, encoding: .utf8)
        // The sites that resolve with the edited-before refusal on: update, delete (single, series,
        // series batch, batch), and the dry-run preview (`EventBatchDeletionSource.swift`, pinned in
        // `DetachedOccurrenceSpanTests`). Move and copy resolve without it.
        for name in ["func updateEvent(", "func deleteEvent(identifier", "func deleteEventSeries("] {
            let from = try XCTUnwrap(source.range(of: name), name)
            // 4000 since #657 added a parameter and a tuple element to updateEvent's signature (was 3600).
            let body = String(source[from.upperBound...].prefix(4000))
            XCTAssertTrue(body.contains("notFoundError(id: "), name)
        }
        for name in ["func deleteEventSeriesBatch(", "func deleteEventsBatch("] {
            let from = try XCTUnwrap(source.range(of: name), name)
            // 4700 since #647 reads the refusals before deleteEventsBatch's loop and answers them in it (was 4200).
            XCTAssertTrue(source[from.upperBound...].prefix(4700).contains("notFoundReason(id: "), name)
        }
    }

    /// #335 item 1: copy and the two move entry points resolve with the refusal off, so the
    /// edited-before hint never applies to them, but a series whose occurrences were all edited
    /// has no stand-in for them either; they report through the same helper.
    func testCopyAndMoveReportNotFoundThroughTheSameHelper() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Sources/CheICalMCP/EventKit/EventKitManager.swift")
        let source = try String(contentsOf: url, encoding: .utf8)
        for name in ["func copyEvent(", "func moveEventForCopyTool(", "func moveEvent("] {
            let from = try XCTUnwrap(source.range(of: name), name)
            let body = String(source[from.upperBound...].prefix(1500))
            XCTAssertTrue(body.contains("notFoundError(id: identifier)"), name)
            XCTAssertFalse(body.contains("throw EventKitError.eventNotFound(identifier: identifier)"), name)
        }
    }

    func testMoveAndCopyAndSingleOccurrenceWritesWireTheNewRules() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Sources/CheICalMCP/EventKit/EventKitManager.swift")
        let source = try String(contentsOf: url, encoding: .utf8)
        func body(_ name: String, _ length: Int = 1800) throws -> String {
            let from = try XCTUnwrap(source.range(of: name), name)
            return String(source[from.upperBound...].prefix(length))
        }
        for name in ["func deleteEvent(identifier", "func deleteEventsBatch(", "func updateEvent("] {
            XCTAssertTrue(try body(name, 4200).contains("refusesEditedBefore("), name)
        }
        for name in ["func deleteEventSeries(", "func deleteEventSeriesBatch("] {
            XCTAssertFalse(try body(name).contains("refuseWhenEditedBefore: false"), name)
        }
        XCTAssertTrue(try body("func moveEvent(", 2600).contains("movesAcrossAccounts("), "a cross-account move keeps the refusal")
        let copy = try body("func copyEvent(", 900)
        XCTAssertTrue(copy.contains("copyOutAlarms(of: sourceEvent, isSplit: resolved.viaStandIn)"),
                      "a copy from the stand-in moves absolute alarms to its start, like a split")
    }

    func testMoveAndCopyResolveWithoutTheEditedBeforeRefusal() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Sources/CheICalMCP/EventKit/EventKitManager.swift")
        let source = try String(contentsOf: url, encoding: .utf8)
        for name in ["func copyEvent(", "func moveEventForCopyTool(", "func moveEvent("] {
            let from = try XCTUnwrap(source.range(of: name), name)
            XCTAssertTrue(source[from.upperBound...].prefix(900).contains("refuseWhenEditedBefore: false"), name)
        }
        for name in ["func deleteEvent(identifier", "func deleteEventSeries(", "func deleteEventsBatch("] {
            let from = try XCTUnwrap(source.range(of: name), name)
            XCTAssertFalse(source[from.upperBound...].prefix(900).contains("refuseWhenEditedBefore: false"), name)
        }
    }

    /// #369: the undo lookup resolves the stand-in exactly as the move did (no edited-before
    /// refusal, the cross-account refusal kept), and only behind the series-move predicate, so a
    /// create-undo never compares its series snapshot with a middle occurrence.
    func testTheUndoLookupResolvesTheStandInOnlyForASeriesMove() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Sources/CheICalMCP/EventKit/EventKitManager+UndoGuard.swift")
        let source = try String(contentsOf: url, encoding: .utf8)
        let from = try XCTUnwrap(source.range(of: "func verifiedHistoryTarget("))
        let to = try XCTUnwrap(source.range(of: "case .reminder:", range: from.upperBound..<source.endIndex))
        let body = String(source[from.upperBound..<to.lowerBound])
        let gate = try XCTUnwrap(body.range(of: "if operation.resolvesThroughStandIn {"), "the stand-in sits behind the predicate")
        let close = try XCTUnwrap(body.range(of: "\n                        }\n", range: gate.upperBound..<body.endIndex))
        let gated = String(body[gate.upperBound..<close.lowerBound])
        XCTAssertTrue(gated.contains("return try seriesMoveUndoTarget(operation, expected, verb: verb)"), "the helper is called inside the gate")
        let outside = String(body[..<gate.lowerBound]) + String(body[close.upperBound...])
        XCTAssertFalse(outside.contains("seriesMoveUndoTarget("), "and nowhere else in the event arm")
        XCTAssertTrue(outside.contains("return try storedEvent(id: expected.itemID)"), "every other record keeps the plain lookup")
        XCTAssertFalse(body.contains("refuseWhenEditedBefore"), "no other stand-in lookup in the event arm")
        XCTAssertEqual(source.components(separatedBy: "seriesMoveUndoTarget(").count, 3, "declared once, called once")
        let helperFrom = try XCTUnwrap(source.range(of: "private func seriesMoveUndoTarget("))
        let helperEnd = try XCTUnwrap(source.range(of: "\n    /// ", range: helperFrom.upperBound..<source.endIndex),
                                      "the helper ends where the next doc comment starts")
        let helper = String(source[helperFrom.upperBound..<helperEnd.lowerBound])
        XCTAssertFalse(helper.contains("\n    func "), "the extraction stays inside the helper")
        XCTAssertTrue(helper.contains("freshEventWithOrigin(id: id, refuseWhenEditedBefore: false)"), "resolved as the move resolved")
        // The store facts reach the decision (`SeriesMoveUndoDecisionTests`) from the right objects.
        XCTAssertTrue(helper.contains("SeriesMoveUndo.decide("), "the decision is the tested seam")
        XCTAssertTrue(helper.contains("viaStandIn: $0.viaStandIn"), "the resolution's own origin")
        XCTAssertTrue(helper.contains("sourceID: $0.event.calendar?.source?.sourceIdentifier"), "the stand-in's account")
        XCTAssertTrue(helper.contains("calendarID: $0.event.calendar?.calendarIdentifier"), "the stand-in's calendar")
        XCTAssertTrue(helper.contains("sourceID: $0.source?.sourceIdentifier"), "the original calendar's account")
        XCTAssertTrue(helper.contains("SeriesMoveUndo.restoringCalendarID(of: expected)"), "the original calendar from the record (tested seam)")
        XCTAssertTrue(helper.contains("eventStore.calendar(withIdentifier: restoring)"), "resolved from that identifier")
        XCTAssertTrue(helper.contains("stored: { try storedEvent(id: id) != nil }"), "the residual case asks the store")
    }

    /// #377: the one other stand-in probe in the event arm. It is the not-found hook of the
    /// create-undo only (the lookup stays plain, asserted above), runs only after the series
    /// failed to refresh (`SeriesCreateUndoTests`), and only decides the message: the stand-in is
    /// never returned as the target.
    func testTheCreateUndoProbesTheStandInOnlyForItsNotFoundMessage() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Sources/CheICalMCP/EventKit/EventKitManager+UndoGuard.swift")
        let source = try String(contentsOf: url, encoding: .utf8)
        let from = try XCTUnwrap(source.range(of: "func verifiedHistoryTarget("))
        let to = try XCTUnwrap(source.range(of: "case .reminder:", range: from.upperBound..<source.endIndex))
        let body = String(source[from.upperBound..<to.lowerBound])
        XCTAssertTrue(body.contains("missing: { stored in createUndoMissingError(of: operation, verb: verb, id: expected.itemID, stored: stored) },"),
                      "the event arm's not-found hook")
        XCTAssertEqual(source.components(separatedBy: "createUndoMissingError(").count, 3, "declared once, called once")
        let helperFrom = try XCTUnwrap(source.range(of: "private func createUndoMissingError("))
        let helperEnd = try XCTUnwrap(source.range(of: "\n    /// ", range: helperFrom.upperBound..<source.endIndex))
        let helper = String(source[helperFrom.upperBound..<helperEnd.lowerBound])
        XCTAssertFalse(helper.contains("\n    func "), "the extraction stays inside the helper")
        XCTAssertTrue(helper.contains("SeriesCreateUndo.missingError("), "the decision is the tested seam")
        XCTAssertTrue(helper.contains("stored: stored != nil"), "the object the lookup returned")
        XCTAssertTrue(helper.contains("recurring: stored?.hasRecurrenceRules ?? false"), "the stored object's rules")
        XCTAssertTrue(helper.contains("firstRemainingOccurrence(of: stored, id: id, refuseWhenEditedBefore: false)"),
                      "any remaining occurrence, edited-before or not")
        XCTAssertTrue(helper.contains("standInStart: {"), "the stand-in's start goes to the seam")
        // Round-3 LOWs: the closure body exactly (the scan stays lazy inside it and returns the
        // stand-in's own start), and no spelling of the stale object's start anywhere in the helper.
        XCTAssertTrue(helper.contains(
            "standInStart: {\n                guard let stored else { return nil }\n                return firstRemainingOccurrence(of: stored, id: id, refuseWhenEditedBefore: false)?.startDate\n            })"),
            "the lazy closure returns the stand-in's own start")
        XCTAssertEqual(helper.components(separatedBy: "firstRemainingOccurrence(").count, 2,
                       "the scan runs only inside the closure")
        XCTAssertFalse(helper.contains("stored.startDate"), "compared with the record's start in the seam, not the stale object's")
        XCTAssertFalse(helper.contains("stored?.startDate"), "no other spelling of the stale object's start")
        XCTAssertTrue(helper.contains("stored: EKEvent?) -> Error? {"), "the helper returns an error, never an event")
        XCTAssertFalse(helper.contains("return standIn\n"), "the stand-in is not a target")
    }

    /// Judged by its slot, not by where it was moved: moved later than the stand-in but originally
    /// before it still blocks; moved earlier but originally after it does not.
    func testTheEditedOccurrenceIsJudgedByItsSlot() {
        XCTAssertNil(FirstRemainingOccurrence.pick(
            [candidate("S", dayOffset: 14), candidate("S/RID=5", detached: true, rules: false, dayOffset: 30, slotOffset: 7)], identifier: "S"))
        XCTAssertEqual(FirstRemainingOccurrence.pick(
            [candidate("S", dayOffset: 14), candidate("S/RID=5", detached: true, rules: false, dayOffset: 3, slotOffset: 21)], identifier: "S"), 0)
        XCTAssertEqual(FirstRemainingOccurrence.pick(
            [candidate("S", dayOffset: 14), candidate("S/RID=5", detached: true, rules: false, dayOffset: 30, slotOffset: 21)], identifier: "S"), 0)
    }

    /// The resolution flow of `freshEvent`, with lookup, refresh and the stand-in injected
    /// (closure seam, #182): the cases a source-string check cannot tell apart (verify round 1).
    func testResolutionReturnsTheStoredObjectWhenItRefreshesAndNeverAsksForAStandIn() {
        var askedStandIn = false
        let result = FirstRemainingOccurrence.resolve(stored: "series", refresh: { _ in true },
                                                      standIn: { _ in askedStandIn = true; return "occurrence" })
        XCTAssertEqual(result?.event, "series")
        XCTAssertEqual(result?.viaStandIn, false)
        XCTAssertFalse(askedStandIn)
    }

    func testResolutionReturnsTheStandInAndSaysSoWhenTheStoredObjectDoesNotRefresh() {
        let result = FirstRemainingOccurrence.resolve(stored: "series", refresh: { _ in false }, standIn: { _ in "occurrence" })
        XCTAssertEqual(result?.event, "occurrence")
        XCTAssertEqual(result?.viaStandIn, true)
    }

    func testResolutionIsNilWhenNothingIsStoredOrNoStandInExists() {
        XCTAssertNil(FirstRemainingOccurrence.resolve(stored: String?.none, refresh: { _ in true }, standIn: { _ in "occurrence" }))
        XCTAssertNil(FirstRemainingOccurrence.resolve(stored: "series", refresh: { _ in false }, standIn: { _ in nil }))
    }

    /// A write to the whole series from the stand-in is a `.futureEvents` save on a middle
    /// occurrence, which EventKit splits into a new series with a new identifier (device, iCloud,
    /// 2026-10-20: after `update_event` span all the old id was "Event not found"; for an invitee
    /// it reads as the series cancelled and a new one sent). update_event refuses it for span all
    /// and for span future at the stand-in itself (verify round 3), before any write, with its
    /// own error (not labelled as a time range problem); move, copy and delete keep the
    /// identifier (device) and are not refused.
    func testUpdateRefusesAWholeSeriesSaveFromTheStandInBeforeAnyWrite() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Sources/CheICalMCP/EventKit/EventKitManager.swift")
        let source = try String(contentsOf: url, encoding: .utf8)
        let from = try XCTUnwrap(source.range(of: "func updateEvent("))
        let rest = source[from.upperBound...]
        let lookup = try XCTUnwrap(rest.range(of: "freshEventWithOrigin(\n            id: identifier,"))
        let wholeRefusal = try XCTUnwrap(rest.range(of: "applyToAll, resolved.viaStandIn"))
        let futureRefusal = try XCTUnwrap(rest.range(of: "FirstRemainingOccurrence.refusesFutureUpdate("))
        let firstWrite = try XCTUnwrap(rest.range(of: "event.title = "))
        let save = try XCTUnwrap(rest.range(of: "try eventStore.save(event, span: span)"))
        XCTAssertLessThan(lookup.lowerBound, wholeRefusal.lowerBound)
        XCTAssertLessThan(wholeRefusal.lowerBound, futureRefusal.lowerBound)
        XCTAssertLessThan(futureRefusal.lowerBound, firstWrite.lowerBound, "refused before any field is written")
        XCTAssertLessThan(futureRefusal.lowerBound, save.lowerBound)
        XCTAssertFalse(rest.prefix(3000).contains("invalidTimeRange(\n                message: \"This series"), "own error, not a time range")
        let moveFrom = try XCTUnwrap(source.range(of: "func moveEvent("))
        _ = moveFrom
    }

    func testTheStandInRefusalIsATrustedFixedMessage() {
        let error = EventKitError.standInRefused(reason: "fixed reason")
        XCTAssertEqual(error.localizedDescription, "fixed reason")
        XCTAssertTrue((error as Error) is TrustedErrorMessage)
    }

    /// The guard that looks for edited occurrences lists the same ranges as #285's exception
    /// capture: the window and a year on each side (verify round 3), so one moved a few months out
    /// is seen too.
    func testTheStandInSearchListsTheSameRangesAsTheSeriesExceptionCapture() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Sources/CheICalMCP/EventKit/FirstRemainingOccurrence.swift")
        let source = try String(contentsOf: url, encoding: .utf8)
        XCTAssertTrue(source.contains("SeriesExceptionsPlanner.listingRanges(for: window)"))
    }

    /// The dry-run preview resolves as the writes do; it used to read the unrefreshed object and
    /// so showed the deleted occurrence's date.
    func testThePreviewResolvesLikeTheWrites() throws {
        let source = SourceScan.strippingComments(try SourcePins.source("EventBatchDeletionSource.swift"))
        XCTAssertTrue(source.contains("freshEventWithOrigin("), source)
    }

    /// `freshEvent` falls back to the earliest remaining occurrence only when the series object
    /// fails to refresh, and gives it back only if that occurrence refreshes too; a series whose
    /// object refreshes is returned as before, and one that is really gone stays nil.
    func testFreshEventFallsBackOnlyWhenTheSeriesObjectFailsToRefresh() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Sources/CheICalMCP/EventKit/EventKitManager+UndoGuard.swift")
        let source = try String(contentsOf: url, encoding: .utf8)
        let from = try XCTUnwrap(source.range(of: "func freshEvent(id: String) throws -> EKEvent?"))
        let to = try XCTUnwrap(source.range(of: "func freshReminder(id: String)", range: from.upperBound..<source.endIndex))
        let body = String(source[from.lowerBound..<to.lowerBound])
        // The branches themselves are tested through `resolve`; this pins that freshEvent uses it.
        XCTAssertTrue(body.contains("FirstRemainingOccurrence.resolve("))
        XCTAssertTrue(body.contains("firstRemainingOccurrence(of:"))
    }
}
