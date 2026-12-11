import XCTest
import EventKit
@testable import CheICalMCP

/// #285: the restore sequence after undo recreated the series from its rules: remove the surplus
/// slots (two-pass, #182), then recreate the occurrences edited on their own as one-off events,
/// all or nothing. Closure seams stand in for EventKit; the closures log what they were asked to do.
final class SeriesExceptionsRestorerTests: XCTestCase {

    private func at(_ iso: String) -> Date {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: iso)!
    }

    private let slots = ["2028-04-03T10:00:00+08:00", "2028-04-10T10:00:00+08:00",
                         "2028-04-17T10:00:00+08:00", "2028-04-24T10:00:00+08:00"]

    private var window: DateInterval {
        DateInterval(start: at("2028-04-02T10:00:00+08:00"), end: at("2028-04-25T10:00:00+08:00"))
    }

    private func detached(_ title: String, slot: String) -> DetachedOccurrence {
        DetachedOccurrence(slot: at(slot), snapshot: UndoSnapshotFixtures.event(title: title, startDate: at(slot)))
    }

    private struct Boom: Error {}

    /// Slot 1 and 4 kept, slot 2 edited, slot 3 deleted on its own, as in the on-device spike.
    private var spikeExceptions: SeriesExceptions {
        SeriesExceptions(window: window, keptSlots: [at(slots[0]), at(slots[3])],
                         detached: [detached("Standup (moved room)", slot: slots[1])])
    }

    private final class Log {
        var removed: [Date] = []
        var created: [String] = []
        var createdRecords: [DetachedOccurrence] = []
        var rolledBack = 0
        var removedOneOffs: [String] = []
        var events: [String] = []
    }

    private func run(_ exceptions: SeriesExceptions, generated: [Date]? = nil, log: Log = Log(),
                     failRemoveAt: Date? = nil, failCreateTitle: String? = nil, failRollback: Bool = false,
                     failOneOffCleanup: Bool = false, writeThenThrow: Bool = false,
                     seriesStart: Date? = nil, createError: Error? = nil, removeError: Error? = nil,
                     writingBack: Bool = false) throws -> (SeriesExceptionsRestorer.Outcome, Log) {
        let outcome = try SeriesExceptionsRestorer.restore(
            exceptions: exceptions, seriesStart: seriesStart ?? at(slots[0]), writingBack: writingBack,
            generated: (generated ?? slots.map(at)).map { (slot: $0, occurrence: $0) },
            remove: { date in
                if let failRemoveAt, UndoPostState.sameInstant(date, failRemoveAt) { throw removeError ?? Boom() }
                log.removed.append(date); log.events.append("remove")
            },
            createOneOff: { detached in
                if detached.snapshot.title == failCreateTitle {
                    if writeThenThrow { throw SeriesExceptionsOneOffWriteFailed(possiblyWritten: detached.snapshot.title, underlying: createError ?? Boom()) }
                    throw createError ?? Boom()
                }
                log.created.append(detached.snapshot.title); log.createdRecords.append(detached); log.events.append("create")
                return detached.snapshot.title
            },
            removeOneOff: { handle in
                if failOneOffCleanup { throw Boom() }
                log.removedOneOffs.append(handle)
            },
            rollbackSeries: {
                log.rolledBack += 1
                if failRollback { throw Boom() }
            })
        return (outcome, log)
    }

    func testRemovesTheSurplusSlotsThenCreatesTheOneOffs() throws {
        let (outcome, log) = try run(spikeExceptions)
        XCTAssertEqual(log.removed, [at(slots[1]), at(slots[2])])
        XCTAssertEqual(log.created, ["Standup (moved room)"])
        XCTAssertEqual(log.events, ["remove", "remove", "create"])   // the order the spike verified
        XCTAssertEqual(outcome.stayedDeleted, 1)                     // slot 3
        XCTAssertEqual(outcome.oneOffs, 1)                           // slot 2
        XCTAssertEqual(log.rolledBack, 0)
    }

    func testNothingToDoWhenTheRecreatedSeriesIsExactlyTheKeptSlots() throws {
        let exceptions = SeriesExceptions(window: window, keptSlots: slots.map(at), detached: [])
        let (outcome, log) = try run(exceptions)
        XCTAssertEqual(log.events, [])
        XCTAssertEqual(outcome.stayedDeleted, 0)
        XCTAssertEqual(outcome.oneOffs, 0)
    }

    func testTailDeleteCarriedByTheRuleRemovesNothing() throws {
        let exceptions = SeriesExceptions(window: window, keptSlots: slots.prefix(3).map(at), detached: [])
        let (_, log) = try run(exceptions, generated: slots.prefix(3).map(at))
        XCTAssertEqual(log.events, [])
    }

    func testOccurrencesOutsideTheWindowAreNotTouched() throws {
        let exceptions = SeriesExceptions(window: window, keptSlots: slots.map(at), detached: [])
        let (_, log) = try run(exceptions, generated: slots.map(at) + [at("2028-05-01T10:00:00+08:00")])
        XCTAssertEqual(log.removed, [])
    }

    func testAFailedRemovalRollsTheSeriesBackAndCreatesNothing() {
        let log = Log()
        XCTAssertThrowsError(try run(spikeExceptions, log: log, failRemoveAt: at(slots[2]))) { error in
            XCTAssertEqual(error as? SeriesExceptionsRestoreError, .removeFailed(at(slots[2]), code: "error_unknown"))
        }
        XCTAssertEqual(log.rolledBack, 1)
        XCTAssertEqual(log.created, [])
    }

    func testAFailedOneOffRemovesTheEarlierOnesAndTheSeries() {
        let two = SeriesExceptions(window: window, keptSlots: [at(slots[0])],
                                   detached: [detached("A", slot: slots[1]), detached("B", slot: slots[2]), detached("C", slot: slots[3])])
        let log = Log()
        XCTAssertThrowsError(try run(two, log: log, failCreateTitle: "C")) { error in
            XCTAssertEqual(error as? SeriesExceptionsRestoreError, .oneOffFailed(at(slots[3]), code: "error_unknown"))
        }
        XCTAssertEqual(log.created, ["A", "B"])
        XCTAssertEqual(log.removedOneOffs, ["A", "B"])
        XCTAssertEqual(log.rolledBack, 1)
    }

    // MARK: - #398: the failure's code is kept, sanitized

    private func ekError(_ code: Int) -> NSError {
        NSError(domain: EKErrorDomain, code: code, userInfo: [NSLocalizedDescriptionKey: "Calendar 'Private' refused"])
    }

    func testARemovalFailureKeepsTheEventKitCode() {
        XCTAssertThrowsError(try run(spikeExceptions, failRemoveAt: at(slots[2]), removeError: ekError(1))) { error in
            XCTAssertEqual(error as? SeriesExceptionsRestoreError, .removeFailed(at(slots[2]), code: "eventkit_error_1"))
        }
    }

    func testAOneOffFailureKeepsTheEventKitCodeOfTheSaveBehindTheWriteFailedWrapper() {
        let one = SeriesExceptions(window: window, keptSlots: [at(slots[0])], detached: [detached("B", slot: slots[1])])
        XCTAssertThrowsError(try run(one, failCreateTitle: "B", writeThenThrow: true, createError: ekError(3))) { error in
            XCTAssertEqual(error as? SeriesExceptionsRestoreError, .oneOffFailed(at(slots[1]), code: "eventkit_error_3"))
        }
        XCTAssertThrowsError(try run(one, failCreateTitle: "B", createError: ekError(4))) { error in
            XCTAssertEqual(error as? SeriesExceptionsRestoreError, .oneOffFailed(at(slots[1]), code: "eventkit_error_4"))
        }
    }

    /// PR #405 verify r1, 4: the description behind the code goes to stderr for an operator (escaped,
    /// through the sanitizer's failure log), never into the text.
    func testTheFailureDescriptionIsLoggedToStderrNotReturned() throws {
        let one = SeriesExceptions(window: window, keptSlots: [at(slots[0])], detached: [detached("B", slot: slots[1])])
        var thrown: Error?
        let log = try capturedStderr {
            XCTAssertThrowsError(try run(one, failCreateTitle: "B", createError: ekError(3))) { thrown = $0 }
        }
        XCTAssertTrue(log.contains("Calendar 'Private' refused"), log)
        XCTAssertEqual(thrown as? SeriesExceptionsRestoreError, .oneOffFailed(at(slots[1]), code: "eventkit_error_3"))
    }

    func testTheStrayAndMaybeLeftCasesKeepTheSaveCode() {
        let two = SeriesExceptions(window: window, keptSlots: [at(slots[0])],
                                   detached: [detached("A", slot: slots[1]), detached("B", slot: slots[2])])
        XCTAssertThrowsError(try run(two, failCreateTitle: "B", failOneOffCleanup: true, createError: ekError(5))) { error in
            XCTAssertEqual(error as? SeriesExceptionsRestoreError, .strayOneOffs(at(slots[2]), code: "eventkit_error_5"))
        }
        let one = SeriesExceptions(window: window, keptSlots: [at(slots[0])], detached: [detached("B", slot: slots[1])])
        XCTAssertThrowsError(try run(one, failCreateTitle: "B", failOneOffCleanup: true, writeThenThrow: true,
                                     createError: ekError(6))) { error in
            XCTAssertEqual(error as? SeriesExceptionsRestoreError, .oneOffMaybeLeft(at(slots[1]), code: "eventkit_error_6"))
        }
    }

    /// A trusted error's "code" under `sanitizeForResponse` is its whole text; the one that can reach
    /// a one-off's creation (`undoCalendarMissing`) is a complete give-up instruction, which in the
    /// "(code)" slot would contradict the restore text. Only the code is kept: the generic one.
    func testATrustedErrorIsReportedByCodeNotByItsText() {
        let one = SeriesExceptions(window: window, keptSlots: [at(slots[0])], detached: [detached("B", slot: slots[1])])
        let trusted = EventKitError.seriesExceptionsRestoreFailed(reason: "calendar 'Private' is gone")
        XCTAssertThrowsError(try run(one, failCreateTitle: "B", createError: trusted)) { error in
            XCTAssertEqual(error as? SeriesExceptionsRestoreError, .oneOffFailed(at(slots[1]), code: "error_unknown"))
        }
    }

    func testAFailedRollbackIsReportedNotSwallowed() {
        XCTAssertThrowsError(try run(spikeExceptions, failRemoveAt: at(slots[2]), failRollback: true)) { error in
            guard case .rollbackFailed? = error as? SeriesExceptionsRestoreError else {
                return XCTFail("expected rollbackFailed, got \(error)")
            }
        }
    }

    func testAFailedConfirmedOneOffCleanupWithTheSeriesRolledBackIsNotReportedAsTheSeriesExisting() {
        // PR #318 verify round 2, C: the series is gone; only a one-off could not be removed.
        let two = SeriesExceptions(window: window, keptSlots: [at(slots[0])],
                                   detached: [detached("A", slot: slots[1]), detached("B", slot: slots[2])])
        let log = Log()
        XCTAssertThrowsError(try run(two, log: log, failCreateTitle: "B", failOneOffCleanup: true)) { error in
            XCTAssertEqual(error as? SeriesExceptionsRestoreError, .strayOneOffs(at(slots[2]), code: "error_unknown"))
        }
        XCTAssertEqual(log.rolledBack, 1)
    }

    func testAFailedRollbackAfterAOneOffFailureIsStillReportedAsTheSeriesExisting() {
        let two = SeriesExceptions(window: window, keptSlots: [at(slots[0])],
                                   detached: [detached("A", slot: slots[1]), detached("B", slot: slots[2])])
        XCTAssertThrowsError(try run(two, failCreateTitle: "B", failRollback: true)) { error in
            guard case .rollbackFailed? = error as? SeriesExceptionsRestoreError else {
                return XCTFail("expected rollbackFailed, got \(error)")
            }
        }
    }

    func testAFailedCleanupOfAWriteThenThrowOneOffIsOnlyAMaybeBecauseItMayNeverHaveBeenWritten() {
        let one = SeriesExceptions(window: window, keptSlots: [at(slots[0])], detached: [detached("B", slot: slots[1])])
        let log = Log()
        XCTAssertThrowsError(try run(one, log: log, failCreateTitle: "B", failOneOffCleanup: true, writeThenThrow: true)) { error in
            XCTAssertEqual(error as? SeriesExceptionsRestoreError, .oneOffMaybeLeft(at(slots[1]), code: "error_unknown"))
        }
        XCTAssertEqual(log.rolledBack, 1)   // the series IS rolled back; only the unwritten-or-written event is uncertain
    }

    // MARK: - PR #318 verify round 2, B: the listing must match the recreated series

    func testAnEmptyGeneratedListFallsBackToTheRulesAndDoesNothing() throws {
        let (outcome, log) = try run(spikeExceptions, generated: [])
        XCTAssertEqual(log.events, [])
        XCTAssertTrue(outcome.notApplied)
    }

    func testAKeptSlotMissingFromTheRecreatedSeriesFallsBackToTheRulesAndDoesNothing() throws {
        // A systematic offset (time zone, DST, floating day): none of the recorded slots match.
        let offset = slots.map { at($0).addingTimeInterval(3_600) }
        let (outcome, log) = try run(spikeExceptions, generated: offset, seriesStart: at(slots[0]).addingTimeInterval(3_600))
        XCTAssertEqual(log.events, [])
        XCTAssertTrue(outcome.notApplied)
    }

    func testTheRecreatedSeriesMustContainItsOwnFirstSlot() throws {
        let (outcome, log) = try run(spikeExceptions, generated: Array(slots.dropFirst()).map(at))
        XCTAssertEqual(log.events, [])
        XCTAssertTrue(outcome.notApplied)
    }

    func testADetachedSlotTheRecreatedSeriesDoesNotGenerateFallsBackToTheRules() throws {
        // PR #318 verify round 3: every recorded slot is checked, edited ones included.
        let stray = SeriesExceptions(window: window, keptSlots: [at(slots[0])],
                                     detached: [detached("Edited", slot: "2028-04-12T10:00:00+08:00")])
        let (outcome, log) = try run(stray)
        XCTAssertTrue(outcome.notApplied)
        XCTAssertEqual(log.events, [])
    }

    func testWithNoKeptSlotsOnlyTheStartAndTheDetachedSlotsAreChecked() throws {
        let allEdited = SeriesExceptions(window: window, keptSlots: [],
                                         detached: [detached("B", slot: slots[1]), detached("C", slot: slots[2])])
        let (outcome, log) = try run(allEdited)
        XCTAssertFalse(outcome.notApplied)
        XCTAssertEqual(log.created, ["B", "C"])
    }

    func testAMatchingListingStillAppliesTheExceptions() throws {
        let (outcome, log) = try run(spikeExceptions)
        XCTAssertFalse(outcome.notApplied)
        XCTAssertEqual(log.removed.count, 2)
    }

    // MARK: - PR #318 verify B2: the series' first occurrence is never removed

    func testAFirstOccurrenceDeletedOnItsOwnIsKeptFromTheRuleAndSaid() throws {
        let exceptions = SeriesExceptions(window: window, keptSlots: [at(slots[1]), at(slots[2]), at(slots[3])], detached: [])
        let (outcome, log) = try run(exceptions)
        XCTAssertEqual(log.removed, [])                 // slot 1 stays: it anchors the series
        XCTAssertTrue(outcome.firstOccurrenceKeptFromRule)
    }

    func testAFirstOccurrenceEditedOnItsOwnStaysInTheSeriesAndGetsNoOneOff() throws {
        let exceptions = SeriesExceptions(window: window, keptSlots: [at(slots[1]), at(slots[2]), at(slots[3])],
                                          detached: [detached("First (edited)", slot: slots[0])])
        let (outcome, log) = try run(exceptions)
        XCTAssertEqual(log.removed, [])
        XCTAssertEqual(log.created, [])                 // a one-off beside the kept first slot would duplicate it
        XCTAssertEqual(outcome.oneOffs, 0)
        XCTAssertTrue(outcome.firstOccurrenceKeptFromRule)
    }

    // MARK: - #560: a plain and an edited occurrence both recorded at the first slot

    /// An occurrence edited on its own, recorded at `slot`, that starts at `start` (its true slot after a move).
    private func detached(_ title: String, slot: String, startingAt start: String) -> DetachedOccurrence {
        DetachedOccurrence(slot: at(slot), snapshot: UndoSnapshotFixtures.event(title: title, startDate: at(start)))
    }

    // MARK: - #659: a stale record at a later plain slot

    private let six = ["2028-04-03T10:00:00+08:00", "2028-04-10T10:00:00+08:00", "2028-04-17T10:00:00+08:00",
                       "2028-04-24T10:00:00+08:00", "2028-05-01T10:00:00+08:00", "2028-05-08T10:00:00+08:00"]
    private var sixWindow: DateInterval { DateInterval(start: at("2028-04-02T10:00:00+08:00"), end: at("2028-05-09T10:00:00+08:00")) }

    /// #659: an unaccounted slot is left out of the count for one record at most. Two stale records (recorded at the
    /// second and the third slot, both kept as plain) that both start at the fourth slot, with the fourth and the sixth
    /// unaccounted for: one of the two slots is taken as the slot a record left, the other is counted. (Whether a store
    /// gives two occurrences one start is not measured; the rule is that a slot is not taken twice.)
    // spec-example: undo-history-discard / #659 an unaccounted slot is left out for one record at most
    func testAnUnaccountedSlotIsLeftOutForOneStaleRecordAtMost() throws {
        let exceptions = SeriesExceptions(window: sixWindow, keptSlots: [six[0], six[1], six[2], six[4]].map(at),
                                          detached: [detached("D1", slot: six[1], startingAt: six[3]), detached("D2", slot: six[2], startingAt: six[3])])
        let (outcome, log) = try run(exceptions, generated: six.map(at))
        XCTAssertEqual(outcome, SeriesExceptionsRestorer.Outcome(stayedDeleted: 1, oneOffs: 2))
        XCTAssertEqual(log.removed, [at(six[3]), at(six[5])])
        XCTAssertEqual(log.created, ["D1", "D2"])
    }

    /// KNOWN LIMIT of #659's rule (found by the cross-model review of 2026-12-10), recorded as current behaviour, not a
    /// requirement: the start of an edited occurrence does not prove which slot it left. Five slots in the window; the
    /// third was deleted on its own; an occurrence whose own slot lies past the window was moved by its own edit onto the
    /// third slot's time, and its stale `/RID=` names the fifth slot, which a plain occurrence keeps. The only unaccounted
    /// slot is the third, and the occurrence starts at it, so it is left out: the count reads 0 where one occurrence
    /// deleted on its own stayed deleted (before #659 it read 1, which was right here). What is removed and written is
    /// unchanged.
    // spec-example: undo-history-discard / #659 known limit, an edit moved onto a slot deleted on its own
    func testKnownLimitAnEditMovedOntoASlotDeletedOnItsOwnCountsOneTooFew() throws {
        let five = Array(six.prefix(5))
        let exceptions = SeriesExceptions(window: DateInterval(start: at("2028-04-02T10:00:00+08:00"), end: at("2028-05-02T10:00:00+08:00")),
                                          keptSlots: [five[0], five[1], five[3], five[4]].map(at),
                                          detached: [detached("Moved", slot: five[4], startingAt: five[2])])
        let (outcome, log) = try run(exceptions, generated: five.map(at))
        XCTAssertEqual(outcome, SeriesExceptionsRestorer.Outcome(stayedDeleted: 0, oneOffs: 1), "known limit: 0 counted, 1 stayed deleted")
        XCTAssertEqual(log.removed, [at(five[2])])
        XCTAssertEqual(log.created, ["Moved"])
    }

    // MARK: - #665 (a): strays

    private func stray(_ title: String, recordedAt slot: String, startingAt start: String) -> DetachedOccurrence {
        DetachedOccurrence(slot: at(slot), snapshot: UndoSnapshotFixtures.event(title: title, startDate: at(start)))
    }

    private func withStrays(_ exceptions: SeriesExceptions, _ strays: [DetachedOccurrence]) -> SeriesExceptions {
        var copy = exceptions
        copy.strays = strays
        return copy
    }

    /// #665 (a): a stray that starts at an unaccounted slot is written back there and that slot is not counted. Six weekly
    /// slots, the second not kept; the stray's recorded slot is two weeks before the window.
    // spec-example: undo-history-discard / #665 a stray that starts at an unaccounted slot is written back
    func testAStrayThatStartsAtAnUnaccountedSlotIsWrittenBack() throws {
        let exceptions = withStrays(SeriesExceptions(window: sixWindow, keptSlots: [six[0], six[2], six[3], six[4], six[5]].map(at), detached: []),
                                    [stray("Edited", recordedAt: "2028-03-20T10:00:00+08:00", startingAt: six[1])])
        let (outcome, log) = try run(exceptions, generated: six.map(at))
        XCTAssertEqual(outcome, SeriesExceptionsRestorer.Outcome(stayedDeleted: 0, oneOffs: 1))
        XCTAssertEqual(log.removed, [at(six[1])])
        XCTAssertEqual(log.created, ["Edited"])
    }

    /// #665 (a), the cross-model review of 2026-12-11: a stray that starts at no unaccounted slot is NOT written, as before
    /// #665. Its recorded slot may be a true one outside the windows (an occurrence of a later week moved by its own edit
    /// into the window), where the rule brings its own occurrence back: a one-off would be one event too many. Three shapes:
    /// it starts off the rule's slots; it starts at a kept slot's time; it starts at the series' first slot (which is the
    /// anchor, never unaccounted), and then the answer does not say the first occurrence was edited or deleted.
    // spec-example: undo-history-discard / #665 a stray that starts at no unaccounted slot is left to the rule
    func testAStrayThatStartsAtNoUnaccountedSlotIsLeftToTheRule() throws {
        for start in ["2028-04-11T10:00:00+08:00", six[2], six[0]] {
            let exceptions = withStrays(SeriesExceptions(window: sixWindow, keptSlots: [six[0], six[2], six[3], six[4], six[5]].map(at), detached: []),
                                        [stray("Edited", recordedAt: "2028-03-20T10:00:00+08:00", startingAt: start)])
            let (outcome, log) = try run(exceptions, generated: six.map(at))
            XCTAssertEqual(outcome, SeriesExceptionsRestorer.Outcome(stayedDeleted: 1, oneOffs: 0), start)
            XCTAssertEqual(log.removed, [at(six[1])], start)
            XCTAssertEqual(log.created, [], start)
        }
    }

    /// #665 (a), the cross-model review's second pass: a stray whose recorded slot is at or after the series' first slot may
    /// be a true slot outside the windows: an occurrence of the week after the window moved by its own edit exactly onto a
    /// slot deleted on its own. Written back, it would stand at that slot while the rule brings its own occurrence back
    /// after the window: one event more than before the delete. It is left to the rule, as on `main`. Nor is a stray
    /// written for a record read through a stand-in.
    // spec-example: undo-history-discard / #665 a stray recorded at or after the first slot is left to the rule
    func testAStrayRecordedAtOrAfterTheFirstSlotIsLeftToTheRule() throws {
        let base = SeriesExceptions(window: sixWindow, keptSlots: [six[0], six[2], six[3], six[4], six[5]].map(at), detached: [])
        let later = withStrays(base, [stray("Moved in", recordedAt: "2028-05-15T10:00:00+08:00", startingAt: six[1])])
        let (outcome, log) = try run(later, generated: six.map(at))
        XCTAssertEqual(outcome, SeriesExceptionsRestorer.Outcome(stayedDeleted: 1, oneOffs: 0))
        XCTAssertEqual(log.created, [])
        // The series' first slot before the windows (third pass): the slot the occurrence left may be outside them.
        let lateWindow = DateInterval(start: at("2028-04-09T10:00:00+08:00"), end: at("2028-05-09T10:00:00+08:00"))
        let early = withStrays(SeriesExceptions(window: lateWindow, keptSlots: [six[1], six[3], six[4], six[5]].map(at), detached: []),
                               [stray("Edited", recordedAt: "2028-03-20T10:00:00+08:00", startingAt: six[2])])
        let (third, thirdLog) = try run(early, generated: Array(six.dropFirst()).map(at))
        XCTAssertEqual(third.oneOffs, 0)
        XCTAssertEqual(thirdLog.created, [])
        var standIn = withStrays(base, [stray("Edited", recordedAt: "2028-03-20T10:00:00+08:00", startingAt: six[1])])
        standIn.readThroughStandIn = true
        let (second, secondLog) = try run(standIn, generated: six.map(at))
        XCTAssertEqual(second.oneOffs, 0)
        XCTAssertEqual(second.stayedDeleted, 1)
        XCTAssertEqual(secondLog.created, [])
    }

    /// #695 row 3: "the first slot is inside the windows" is not "every slot from the first to the windows' end is
    /// checked" when the record has two windows with a gap between them (a rule that ends by count, deleted years after
    /// its first occurrence). An occurrence whose own slot is in the gap, moved by its own edit onto a vacated slot inside
    /// a window and carrying a stale `/RID=` before the first slot, would be written back while the rule brings its own
    /// occurrence back in the gap: one event more than before the delete. So a stray is written only when the windows
    /// leave no gap. Six weekly slots; the first three in one window, the sixth in the other, the fourth and fifth in the
    /// gap; the second is unaccounted for and the stray starts at it.
    // spec-example: undo-history-discard / #695 a stray is left to the rule when the windows leave a gap
    func testAStrayIsLeftToTheRuleWhenTheWindowsLeaveAGap() throws {
        var gapped = SeriesExceptions(window: DateInterval(start: at("2028-04-02T10:00:00+08:00"), end: at("2028-04-19T10:00:00+08:00")),
                                      keptSlots: [six[0], six[2], six[5]].map(at), detached: [])
        gapped.extraWindows = [DateInterval(start: at("2028-05-07T10:00:00+08:00"), end: at("2028-05-09T10:00:00+08:00"))]
        gapped = withStrays(gapped, [stray("Edited", recordedAt: "2028-03-20T10:00:00+08:00", startingAt: six[1])])
        XCTAssertFalse(SeriesExceptionsPlanner.windowsLeaveNoGap(gapped.windows))
        let (outcome, log) = try run(gapped, generated: [six[0], six[1], six[2], six[5]].map(at))
        XCTAssertEqual(outcome, SeriesExceptionsRestorer.Outcome(stayedDeleted: 1, oneOffs: 0))
        XCTAssertEqual(log.removed, [at(six[1])])
        XCTAssertEqual(log.created, [])

        // Two windows that overlap (the shape a count rule records, #527) leave no gap: the stray is written, as with one.
        var overlapping = SeriesExceptions(window: DateInterval(start: at("2028-04-20T10:00:00+08:00"), end: at("2028-05-09T10:00:00+08:00")),
                                           keptSlots: [six[0], six[2], six[3], six[4], six[5]].map(at), detached: [])
        overlapping.extraWindows = [DateInterval(start: at("2028-04-02T10:00:00+08:00"), end: at("2028-04-26T10:00:00+08:00"))]
        overlapping = withStrays(overlapping, [stray("Edited", recordedAt: "2028-03-20T10:00:00+08:00", startingAt: six[1])])
        XCTAssertTrue(SeriesExceptionsPlanner.windowsLeaveNoGap(overlapping.windows))
        let (second, secondLog) = try run(overlapping, generated: six.map(at))
        XCTAssertEqual(second, SeriesExceptionsRestorer.Outcome(stayedDeleted: 0, oneOffs: 1))
        XCTAssertEqual(secondLog.created, ["Edited"])

        // Windows that only touch (one ends where the next starts) leave no gap either; one window never does.
        let touching = [DateInterval(start: at(six[0]), end: at(six[2])), DateInterval(start: at(six[2]), end: at(six[4]))]
        XCTAssertTrue(SeriesExceptionsPlanner.windowsLeaveNoGap(touching))
        XCTAssertTrue(SeriesExceptionsPlanner.windowsLeaveNoGap([sixWindow]))
        XCTAssertTrue(SeriesExceptionsPlanner.windowsLeaveNoGap([]))
        XCTAssertFalse(SeriesExceptionsPlanner.windowsLeaveNoGap([touching[1], DateInterval(start: at(six[0]), end: at(six[1]))]))
    }

    /// #665 (a): a slot is taken by one stray at most, and a slot #659 took for a stale record is not taken again.
    func testAnUnaccountedSlotIsTakenByOneStrayAtMost() throws {
        let exceptions = withStrays(SeriesExceptions(window: sixWindow, keptSlots: [six[0], six[2], six[3], six[4]].map(at), detached: []),
                                    [stray("A", recordedAt: "2028-03-20T10:00:00+08:00", startingAt: six[1]),
                                     stray("B", recordedAt: "2028-03-13T10:00:00+08:00", startingAt: six[1])])
        let (outcome, log) = try run(exceptions, generated: six.map(at))
        XCTAssertEqual(outcome, SeriesExceptionsRestorer.Outcome(stayedDeleted: 1, oneOffs: 1))
        XCTAssertEqual(log.created, ["A"])
    }

    /// #695 row 2, KNOWN LIMIT recorded as current behaviour: one set of taken slots serves the count and the choice of
    /// which stray is written. A stale record of #659 (recorded at the kept third slot, starting at the second) takes the
    /// second slot first; a stray that starts at the same instant is then not written, and its edit does not come back.
    func testKnownLimitARecordWrittenBackAnywayTakesTheSlotBeforeAStray() throws {
        let base = SeriesExceptions(window: sixWindow, keptSlots: [six[0], six[2], six[3], six[4], six[5]].map(at),
                                    detached: [detached("Stale", slot: six[2], startingAt: six[1])])
        let exceptions = withStrays(base, [stray("Stray", recordedAt: "2028-03-20T10:00:00+08:00", startingAt: six[1])])
        let (outcome, log) = try run(exceptions, generated: six.map(at))
        XCTAssertEqual(outcome, SeriesExceptionsRestorer.Outcome(stayedDeleted: 0, oneOffs: 1))
        XCTAssertEqual(log.created, ["Stale"], "the stray is not written: the slot at its start was taken")
    }

    /// #665: a stray whose write fails is named by its start (where it is written), not by its recorded slot.
    func testAFailedStrayWriteNamesItsStart() throws {
        let exceptions = withStrays(SeriesExceptions(window: sixWindow, keptSlots: [six[0], six[2], six[3], six[4], six[5]].map(at), detached: []),
                                    [stray("Edited", recordedAt: "2028-03-20T10:00:00+08:00", startingAt: six[1])])
        XCTAssertThrowsError(try run(exceptions, generated: six.map(at), failCreateTitle: "Edited")) { error in
            guard case SeriesExceptionsRestoreError.oneOffFailed(let date, _) = error else { return XCTFail("\(error)") }
            XCTAssertEqual(date, at(six[1]))
        }
    }

    /// #659 beside #560's write-back: the colliding record's own slot is the one the write-back already leaves out, so a
    /// stale record that starts at the same instant does not take it again. C recorded at the first slot (kept) starts at
    /// the second; D recorded at the third (kept) starts at the second too; the second and the fifth are unaccounted for.
    /// One is left out for C; D's start is taken already, so the count is 1.
    // spec-example: undo-history-discard / #659 the written-back record's start is set aside first
    func testTheWrittenBackRecordsStartIsSetAsideBeforeStaleRecordsTakeSlots() throws {
        let exceptions = SeriesExceptions(window: sixWindow, keptSlots: [six[0], six[2], six[3], six[5]].map(at),
                                          detached: [detached("C", slot: six[0], startingAt: six[1]), detached("D", slot: six[2], startingAt: six[1])])
        let (outcome, _) = try run(exceptions, generated: six.map(at), writingBack: true)
        var expected = SeriesExceptionsRestorer.Outcome(stayedDeleted: 1, oneOffs: 2)
        expected.firstSlotOneOffs = 1
        expected.firstSlotWithOtherEdits = 1
        XCTAssertEqual(outcome, expected)
    }

    /// #560's record (strategy W): a plain occurrence kept at the first slot, an edited occurrence C recorded at that slot
    /// that starts at the second (the second slot is in neither list), B edited at the third, the fourth deleted on its
    /// own. Written back: C as a one-off at its start through `createOneOff`, the same record passed unchanged as every
    /// other edited record (so its fields are written as `main` writes theirs), B too; the first occurrence stays as the
    /// rule makes it and is not flagged; the second, third and fourth slots are removed; one slot counted as deleted on
    /// its own (two unaccounted for, less C's own).
    // spec-example: undo-history-discard / #560 restorer writes the colliding record back
    func testTheCollidingRecordIsWrittenBackAndTheOtherExceptionsApply() throws {
        let c = detached("C edited", slot: slots[0], startingAt: slots[1])
        let exceptions = SeriesExceptions(window: window, keptSlots: [at(slots[0])], detached: [c, detached("B edited", slot: slots[2])])
        XCTAssertTrue(exceptions.collidesAtFirstSlot(seriesStart: at(slots[0])))
        let (outcome, log) = try run(exceptions, writingBack: true)
        var expected = SeriesExceptionsRestorer.Outcome(stayedDeleted: 1, oneOffs: 2)
        expected.firstSlotOneOffs = 1
        expected.firstSlotWithOtherEdits = 1
        XCTAssertEqual(outcome, expected)
        XCTAssertEqual(log.removed, [at(slots[1]), at(slots[2]), at(slots[3])])
        XCTAssertEqual(log.created, ["C edited", "B edited"])
        XCTAssertEqual(log.createdRecords.first.map { "\($0.snapshot)" }, "\(c.snapshot)", "C's record is passed to the one-off write as recorded")
        XCTAssertEqual(log.events, ["remove", "remove", "remove", "create", "create"])
        XCTAssertEqual(log.rolledBack, 0)
        let report = UndoOperation.seriesExceptionsRestoredNote(outcome, exceptions: exceptions)
        XCTAssertTrue(report.contains("1 occurrence(s) deleted on their own earlier stayed deleted, 2 occurrence(s) edited on their own came back as separate one-off events"), report)
        XCTAssertTrue(report.hasSuffix(". " + UndoOperation.collisionWrittenBackNote(1, withOtherEdits: 1)), report)
        XCTAssertFalse(report.contains("first occurrence was edited or deleted on its own"), report)
    }

    /// Verify r9 rows 1-2, r10 row 1, r11 rows 5, 8 and 9: the record holds no own slot, so the count of occurrences
    /// deleted on their own can be off, in either direction, by terms the answer cannot name from the record. The answer
    /// says, every time, that the count is worked out from the record and can be off by one or more, and that where the
    /// slot the written-back occurrence left is outside the window the series can also bring back a plain occurrence at
    /// that slot, apart from the one-off at its start; it adds the hedge on the other edited occurrences exactly when the
    /// written-back record holds another one, with no direction, and says that any of them can come back beside a plain
    /// occurrence: with C alone, no hedge; with C and B, the hedge; on `main`'s path (no write-back), with B, neither.
    // spec-example: undo-history-discard / #560 the answer hedges its count where the record holds other edited occurrences
    func testTheHedgeOnOtherEditedRecordsFollowsTheRecord() throws {
        let c = detached("C edited", slot: slots[0], startingAt: slots[1])
        let alone = SeriesExceptions(window: window, keptSlots: [at(slots[0]), at(slots[2])], detached: [c])
        let (aloneOutcome, _) = try run(alone, writingBack: true)
        var expectedAlone = SeriesExceptionsRestorer.Outcome(stayedDeleted: 1, oneOffs: 1)
        expectedAlone.firstSlotOneOffs = 1
        XCTAssertEqual(aloneOutcome, expectedAlone, "C alone: no other edited record")
        let aloneReport = UndoOperation.seriesExceptionsRestoredNote(aloneOutcome, exceptions: alone)
        XCTAssertTrue(aloneReport.hasSuffix(". " + UndoOperation.collisionWrittenBackNote(1)), aloneReport)
        XCTAssertTrue(aloneReport.contains("is worked out from the record, which holds that occurrence's start, not the slot it left, so it can be off by one or more"), aloneReport)
        // Verify r11 row 8: the rule's extra occurrence is at the slot C left, apart from C at its start.
        XCTAssertTrue(aloneReport.contains("where the slot it left is outside the checked window or windows, the series can also bring back a plain occurrence at that slot, apart from this one-off at its start"), aloneReport)
        XCTAssertFalse(aloneReport.contains("there beside it"), aloneReport)
        XCTAssertFalse(aloneReport.contains("in either direction"), aloneReport)
        XCTAssertFalse(aloneReport.contains(UndoOperation.collisionOtherEditsHedge(1)), aloneReport)
        XCTAssertFalse(aloneReport.contains("other occurrences edited on their own"), aloneReport)

        let withB = SeriesExceptions(window: window, keptSlots: [at(slots[0])], detached: [c, detached("B edited", slot: slots[2])])
        let (withBOutcome, _) = try run(withB, writingBack: true)
        XCTAssertEqual(withBOutcome.firstSlotWithOtherEdits, 1)
        let withBReport = UndoOperation.seriesExceptionsRestoredNote(withBOutcome, exceptions: withB)
        XCTAssertTrue(withBReport.contains(UndoOperation.collisionOtherEditsHedge(1)), withBReport)
        XCTAssertTrue(withBReport.contains("That record also holds other occurrences edited on their own"), withBReport)
        XCTAssertTrue(withBReport.contains("can be off by one for each of them, in either direction"), withBReport)
        // Verify r11 rows 5 and 9: limit (b) applies to each of them, not to one only.
        XCTAssertTrue(withBReport.contains("and any of them whose own slot is outside the checked window or windows can come back while its series also brings back a plain occurrence at that slot"), withBReport)
        XCTAssertFalse(withBReport.contains("one of them can come back beside"), withBReport)

        let onMain = SeriesExceptions(window: window, keptSlots: [at(slots[0]), at(slots[3])], detached: [detached("B edited", slot: slots[2])])
        let (mainOutcome, _) = try run(onMain)
        XCTAssertEqual(mainOutcome.firstSlotWithOtherEdits, 0)
        XCTAssertEqual(mainOutcome.firstSlotOneOffs, 0)
        XCTAssertFalse(UndoOperation.seriesExceptionsRestoredNote(mainOutcome, exceptions: onMain).contains("(#560"))
    }

    /// Verify r9 rows 1-2, r10 row 5: a batch's answer gives the hedge when any written-back member's record holds other
    /// edited occurrences, and not otherwise; its subject names which series: "That record" for one series written back,
    /// "The record of one of those series" for one among several, "The records of N of those series" for N.
    // spec-example: undo-history-discard / #560 a batch answer hedges where a written-back record holds other edited occurrences
    func testTheBatchAnswerHedgesOnlyWhereAWrittenBackRecordHoldsOtherEdits() {
        var plain = SeriesExceptionsRestorer.Outcome(stayedDeleted: 1, oneOffs: 1)
        plain.firstSlotOneOffs = 1
        var withOthers = SeriesExceptionsRestorer.Outcome(stayedDeleted: 0, oneOffs: 2)
        withOthers.firstSlotOneOffs = 1
        withOthers.firstSlotWithOtherEdits = 1
        let none = UndoOperation.seriesExceptionsBatchNote([plain, plain])
        XCTAssertTrue(none.hasSuffix(". " + UndoOperation.collisionWrittenBackNote(2, inBatch: true)), none)
        XCTAssertFalse(none.contains("other occurrences edited on their own"), none)
        let one = UndoOperation.seriesExceptionsBatchNote([plain, withOthers])
        XCTAssertTrue(one.hasSuffix(". " + UndoOperation.collisionWrittenBackNote(2, withOtherEdits: 1, inBatch: true)), one)
        XCTAssertTrue(one.contains(". The record of one of those series also holds other occurrences edited on their own"), one)
        XCTAssertFalse(one.contains("That record also holds"), one)
        let two = UndoOperation.seriesExceptionsBatchNote([withOthers, withOthers])
        XCTAssertTrue(two.contains(". The records of 2 of those series also hold other occurrences edited on their own"), two)
        XCTAssertTrue(two.contains("can be off by one for each of them, in either direction"), two)
        let single = UndoOperation.seriesExceptionsBatchNote([withOthers])
        XCTAssertTrue(single.contains(". That record also holds other occurrences edited on their own"), single)
        // Verify r11 row 7: in a batch the count above is a total over the series, so it is not said to come from one
        // record; the single undo's answer keeps "the record".
        for batch in [single, one] {
            XCTAssertTrue(batch.contains("The count of occurrences deleted on their own above is worked out from the records of those series;"), batch)
            XCTAssertFalse(batch.contains("worked out from the record, which"), batch)
        }
        XCTAssertTrue(single.contains("this occurrence's record holds its start, not the slot it left, so that count can be off by one or more"), single)
    }

    /// KNOWN LIMIT (verify r9, the advisor's shape, #673), recorded as current behaviour: two edited records name one
    /// slot that is not the first. C at the first slot starts at the second; E1 (stale) is recorded at the third and starts
    /// at the fourth, its own slot; E2 is recorded at the third and starts there, its own slot. Nothing was deleted on its
    /// own. The restore removes the second, third and fourth slots and writes C, E1 and E2 back, so the calendar is as it
    /// was, but it counts 1 deleted on its own where none was: the fourth slot, E1's own, is unaccounted for because the
    /// record names the third slot twice. So the count is also one too high for each further record that names a slot
    /// another record names; the record holds other edited occurrences, so the answer gives the hedge.
    // spec-example: undo-history-discard / #560 known limit, two records name one slot
    func testKnownLimitTwoRecordsNamingOneSlotCountOneTooMany() throws {
        let c = detached("C edited", slot: slots[0], startingAt: slots[1])
        let e1 = detached("E1 edited", slot: slots[2], startingAt: slots[3])
        let e2 = detached("E2 edited", slot: slots[2], startingAt: slots[2])
        let exceptions = SeriesExceptions(window: window, keptSlots: [at(slots[0])], detached: [c, e1, e2])
        let (outcome, log) = try run(exceptions, writingBack: true)
        var current = SeriesExceptionsRestorer.Outcome(stayedDeleted: 1, oneOffs: 3)
        current.firstSlotOneOffs = 1
        current.firstSlotWithOtherEdits = 1
        XCTAssertEqual(outcome, current, "known limit: 1 counted where none was deleted on its own")
        XCTAssertEqual(log.removed, [at(slots[1]), at(slots[2]), at(slots[3])])
        XCTAssertEqual(log.created, ["C edited", "E1 edited", "E2 edited"], "the calendar as it was")
        XCTAssertTrue(UndoOperation.seriesExceptionsRestoredNote(outcome, exceptions: exceptions).contains(UndoOperation.collisionOtherEditsHedge(1)))
    }

    /// #560: a batch's answer sums the occurrences written back, as its other counts are, after the window sentence.
    func testTheBatchAnswerSumsTheWrittenBackOccurrences() {
        var one = SeriesExceptionsRestorer.Outcome(stayedDeleted: 1, oneOffs: 1)
        one.firstSlotOneOffs = 1
        let note = UndoOperation.seriesExceptionsBatchNote([one, one])
        XCTAssertTrue(note.hasSuffix(". " + UndoOperation.collisionWrittenBackNote(2, inBatch: true)), note)
        XCTAssertTrue(note.contains("2 occurrence(s) deleted on their own earlier stayed deleted, 2 occurrence(s) edited on their own came back"), note)
        XCTAssertFalse(UndoOperation.seriesExceptionsBatchNote([.init(stayedDeleted: 1, oneOffs: 0)]).contains("(#560)"))
        let total = UndoOperation.batchLossNote(events: [.seriesWithExceptions(one)]) ?? ""
        XCTAssertTrue(total.contains(UndoOperation.collisionWrittenBackNote(1, inBatch: true)), total)
    }

    /// #560: the safety net after the write. With a write-back decided, the restore goes on only when the recreated series
    /// lists every recorded slot, still collides with exactly one edited record at its first slot, and leaves at least one
    /// slot unaccounted for, and when the record still passes the premise checks of `CollisionYield.premiseRefusal` (verify
    /// r7 row 2); and a colliding record without a decided write-back is not restored either. Otherwise it
    /// deletes the recreated series again and throws, writing nothing else (mapped to a kept refusal,
    /// `CollisionYield.unresolvedRefusal`).
    // spec-example: undo-history-discard / #285 a colliding record the recreated series does not match is deleted again
    func testACollisionTheRecreatedSeriesDoesNotMatchRollsBack() throws {
        let one = SeriesExceptions(window: window, keptSlots: [at(slots[0]), at(slots[2])],
                                   detached: [detached("C edited", slot: slots[0], startingAt: slots[1])])
        let two = SeriesExceptions(window: window, keptSlots: one.keptSlots,
                                   detached: one.detached + [detached("D edited", slot: slots[0], startingAt: slots[3])])
        let noneLeft = SeriesExceptions(window: window, keptSlots: [at(slots[0]), at(slots[1]), at(slots[2]), at(slots[3])],
                                        detached: one.detached)
        let heldByD = SeriesExceptions(window: window, keptSlots: [at(slots[0]), at(slots[2]), at(slots[3])],
                                       detached: one.detached + [detached("D edited", slot: slots[1], startingAt: slots[3])])
        let outside = SeriesExceptions(window: window, keptSlots: one.keptSlots,
                                       detached: [detached("C edited", slot: slots[0], startingAt: "2028-04-25T11:00:00+08:00")])
        var offSlot = SeriesExceptions(window: window, keptSlots: one.keptSlots,
                                       detached: [detached("C edited", slot: slots[0], startingAt: "2028-04-10T12:00:00+08:00")])
        offSlot.readThroughStandIn = true
        let cases: [(String, SeriesExceptions, Bool, [Date]?)] = [
            ("no write-back decided", one, false, nil),
            ("two colliding records", two, true, nil),
            ("no slot unaccounted for", noneLeft, true, nil),
            ("the only missing slot is another edited record's", heldByD, true, nil),
            ("a kept slot the recreated series lacks", one, true, [at(slots[0]), at(slots[1]), at(slots[3])]),
            // Verify r7 row 2: the premise checks again, against the recreated series' slots.
            ("the edited occurrence starts outside the windows", outside, true, nil),
            ("read through a stand-in, the edited occurrence not at an unaccounted slot", offSlot, true, nil),
        ]
        for (label, exceptions, writingBack, generated) in cases {
            let log = Log()
            XCTAssertThrowsError(try run(exceptions, generated: generated, log: log, writingBack: writingBack), label) { error in
                XCTAssertEqual(error as? SeriesExceptionsRestoreError, .collisionUnresolved, label)
            }
            XCTAssertEqual(log.removed, [], label)
            XCTAssertEqual(log.created, [], label)
            XCTAssertEqual(log.rolledBack, 1, label)
        }
        // A rollback that fails is the unrecoverable error every other rollback failure gives.
        XCTAssertThrowsError(try run(one, failRollback: true)) { error in
            XCTAssertEqual(error as? SeriesExceptionsRestoreError, .rollbackFailed(exclusionsApplied: 0))
        }
        let refusal = SeriesExceptionsUndo.restoreFailure(.collisionUnresolved)
        XCTAssertFalse(refusal is UnrecoverableUndoError, "kept, not discarded")
        XCTAssertEqual(refusal.localizedDescription, CollisionYield.unresolvedRefusal.message)
        XCTAssertTrue(CollisionYield.unresolvedRefusal.message.hasSuffix(" " + SeriesUpdateUndo.wayOn))
    }

    /// #560: the control. An edit of the first occurrence itself (its slot not kept) keeps `main`'s path: the first
    /// occurrence is kept from the rule without its edit, flagged, nothing removed.
    // spec-example: undo-history-discard / #560 genuinely edited first occurrence
    func testAnEditedFirstOccurrenceThatIsNotAlsoKeptKeepsMainsPath() throws {
        let exceptions = SeriesExceptions(window: window, keptSlots: [at(slots[1]), at(slots[2]), at(slots[3])],
                                          detached: [detached("First (edited)", slot: slots[0])])
        XCTAssertFalse(exceptions.collidesAtFirstSlot(seriesStart: at(slots[0])))
        let (outcome, log) = try run(exceptions)
        XCTAssertEqual(outcome, SeriesExceptionsRestorer.Outcome(stayedDeleted: 0, oneOffs: 0, firstOccurrenceKeptFromRule: true))
        XCTAssertEqual(log.removed, [])
        XCTAssertEqual(log.created, [])
        // #560 fix round 4: the report the Example promises, as the undo renders it: the first occurrence kept from the
        // rule, without its edit, and no count of anything removed or written.
        let report = UndoOperation.seriesExceptionsRestoredNote(outcome, exceptions: exceptions)
        XCTAssertTrue(report.contains("0 occurrence(s) deleted on their own earlier stayed deleted, 0 occurrence(s) edited on their own came back"), report)
        XCTAssertTrue(report.hasSuffix(". The series' first occurrence was edited or deleted on its own; it is kept from the rule and not restored as an exception, because removing it would remove the series' anchor"), report)
    }

    /// #560: a write-back decided before the write commits the restore to that decision. Here the recreated series starts
    /// a week earlier, so the record no longer collides with its first slot: with the write-back decided, the recreated
    /// series is deleted again and the undo refused (the advance note promised the write-back); without a decision (the
    /// decision was `main`'s path) the record takes `main`'s path and writes the edit.
    // spec-example: undo-history-discard / #285 a decided write-back is refused when the recreated series starts elsewhere
    func testADecidedWriteBackIsRefusedWhenTheRecreatedSeriesStartsElsewhere() throws {
        let exceptions = SeriesExceptions(window: DateInterval(start: at("2028-03-26T10:00:00+08:00"), end: window.end),
                                          keptSlots: [at(slots[0]), at(slots[2]), at(slots[3])],
                                          detached: [detached("Edited", slot: slots[0], startingAt: slots[1])])
        let earlier = at("2028-03-27T10:00:00+08:00")
        XCTAssertTrue(exceptions.collidesAtFirstSlot(seriesStart: at(slots[0])))
        XCTAssertFalse(exceptions.collidesAtFirstSlot(seriesStart: earlier))
        let log = Log()
        XCTAssertThrowsError(try run(exceptions, generated: [earlier] + slots.map(at), log: log, seriesStart: earlier, writingBack: true)) { error in
            XCTAssertEqual(error as? SeriesExceptionsRestoreError, .collisionUnresolved)
        }
        XCTAssertEqual(log.rolledBack, 1)
        XCTAssertEqual(log.created, [])
        let (outcome, mainLog) = try run(exceptions, generated: [earlier] + slots.map(at), seriesStart: earlier)
        XCTAssertFalse(outcome.notApplied)
        XCTAssertEqual(mainLog.created, ["Edited"])
    }

    /// #560: a decided write-back takes precedence over the ordinary mismatch return. The listing lacks a kept slot and an
    /// unaccounted one, or only a kept slot, or is empty: the recreated series is deleted again and the undo refused,
    /// never left standing from its rules alone. Without a decided write-back the mismatch is `main`'s rules-alone return.
    // spec-example: undo-history-discard / #285 a decided write-back takes precedence over the ordinary mismatch
    func testADecidedWriteBackTakesPrecedenceOverTheOrdinaryMismatch() throws {
        let exceptions = SeriesExceptions(window: window, keptSlots: [at(slots[0]), at(slots[2]), at(slots[3])],
                                          detached: [detached("C edited", slot: slots[0], startingAt: slots[1])])
        for (label, generated) in [("missing an unaccounted and a kept slot", [at(slots[0]), at(slots[3])]),
                                   ("missing a kept slot", [at(slots[0]), at(slots[1]), at(slots[3])]),
                                   ("empty", [Date]())] {
            let log = Log()
            XCTAssertThrowsError(try run(exceptions, generated: generated, log: log, writingBack: true), label) { error in
                XCTAssertEqual(error as? SeriesExceptionsRestoreError, .collisionUnresolved, label)
            }
            XCTAssertEqual(log.rolledBack, 1, label)
            XCTAssertEqual(log.removed, [], label)
            XCTAssertEqual(log.created, [], label)
            let (plain, plainLog) = try run(exceptions, generated: generated)
            XCTAssertTrue(plain.notApplied, "without a decided write-back, \(label)")
            XCTAssertEqual(plainLog.rolledBack, 0, label)
        }
    }

    /// #560: the predicate, first slot only. A later plain slot claimed twice (#659) is not this shape, a first slot
    /// outside every window (#319) cannot be judged, and an edit of the first occurrence itself does not collide. A stand-in
    /// does not change the predicate; what follows from it is `CollisionYield.decide`'s.
    func testTheCollisionIsOnlyAtTheFirstSlotAndInsideTheWindows() {
        var twice = SeriesExceptions(window: window, keptSlots: [at(slots[0]), at(slots[2])],
                                     detached: [detached("Edited", slot: slots[0], startingAt: slots[1])])
        XCTAssertTrue(twice.collidesAtFirstSlot(seriesStart: at(slots[0])))
        XCTAssertEqual(twice.claimingFirstSlot(seriesStart: at(slots[0])).map(\.snapshot.title), ["Edited"])
        XCTAssertTrue(twice.collidesAtFirstSlot(seriesStart: at(slots[0]).addingTimeInterval(0.5)), "within a second")
        XCTAssertFalse(twice.collidesAtFirstSlot(seriesStart: at(slots[0]).addingTimeInterval(1)))
        twice.readThroughStandIn = true
        twice.anyRuleEndsByCount = true
        XCTAssertTrue(twice.collidesAtFirstSlot(seriesStart: at(slots[0])), "a stand-in and a count do not change the predicate")
        let later = SeriesExceptions(window: window, keptSlots: [at(slots[0]), at(slots[1]), at(slots[3])],
                                     detached: [detached("Edited", slot: slots[1], startingAt: slots[2])])
        XCTAssertFalse(later.collidesAtFirstSlot(seriesStart: at(slots[0])), "#659's shape")
        XCTAssertEqual(later.claimingFirstSlot(seriesStart: at(slots[0])).count, 0)
        let outside = SeriesExceptions(window: DateInterval(start: at(slots[1]), end: window.end),
                                       keptSlots: [at(slots[0]), at(slots[2])], detached: [detached("Edited", slot: slots[0], startingAt: slots[1])])
        XCTAssertFalse(outside.collidesAtFirstSlot(seriesStart: at(slots[0])))
        let firstEdited = SeriesExceptions(window: window, keptSlots: [at(slots[1])], detached: [detached("First", slot: slots[0])])
        XCTAssertFalse(firstEdited.collidesAtFirstSlot(seriesStart: at(slots[0])))
    }

    func testAnUntouchedFirstOccurrenceRaisesNoFlag() throws {
        let (outcome, _) = try run(spikeExceptions)
        XCTAssertFalse(outcome.firstOccurrenceKeptFromRule)
    }

    // MARK: - PR #318 verify B3: a save that wrote and then threw

    func testAOneOffThatWasWrittenAndThenThrewIsRemovedWithTheRest() {
        let two = SeriesExceptions(window: window, keptSlots: [at(slots[0])],
                                   detached: [detached("A", slot: slots[1]), detached("B", slot: slots[2])])
        let log = Log()
        XCTAssertThrowsError(try run(two, log: log, failCreateTitle: "B", writeThenThrow: true)) { error in
            XCTAssertEqual(error as? SeriesExceptionsRestoreError, .oneOffFailed(at(slots[2]), code: "error_unknown"))
        }
        XCTAssertEqual(log.removedOneOffs, ["A", "B"])  // B was possibly written: it is cleaned up too
        XCTAssertEqual(log.rolledBack, 1)
    }

    // MARK: - #319: a window that does not reach back to the series' first occurrence

    /// A series that began years before the delete is listed around the delete (#319), so its first
    /// occurrence is outside the window: it cannot be listed there, and its absence from the
    /// generated slots does not mean the record and the recreated series differ. The restore applies.
    func testARestoreWhoseWindowStartsAfterTheFirstOccurrenceStillApplies() throws {
        let window = DateInterval(start: at("2028-04-09T10:00:00+08:00"), end: at("2028-04-25T10:00:00+08:00"))
        let exceptions = SeriesExceptions(window: window, keptSlots: [at(slots[3])],
                                          detached: [detached("Standup (moved room)", slot: slots[1])])
        let (outcome, log) = try run(exceptions, generated: Array(slots.dropFirst()).map(at),
                                     seriesStart: at("2020-04-06T10:00:00+08:00"))
        XCTAssertFalse(outcome.notApplied)
        XCTAssertEqual(outcome, .init(stayedDeleted: 1, oneOffs: 1))
        XCTAssertEqual(log.removed, [at(slots[1]), at(slots[2])])
        XCTAssertEqual(log.created, ["Standup (moved room)"])
        XCTAssertFalse(outcome.firstOccurrenceKeptFromRule, "the first occurrence was not in the record")
    }

    /// The first slot is still required when it is inside the window.
    func testAFirstSlotInsideTheWindowIsStillRequired() throws {
        let (outcome, log) = try run(spikeExceptions, generated: Array(slots.dropFirst()).map(at), seriesStart: at(slots[0]))
        XCTAssertEqual(log.events, [])
        XCTAssertTrue(outcome.notApplied)
    }

    /// PR #494 round 1, MEDIUM 3: the first slot check itself. The first occurrence was deleted on
    /// its own, so it is in neither `keptSlots` nor `detached`, and the recreated series does not
    /// generate it (a record that does not describe this series). With the window holding the
    /// first slot, nothing is applied. Without this check (`guard true || ...`) every other check
    /// passes and the restore would apply.
    func testAFirstSlotInsideTheWindowThatTheRecordDoesNotHoldIsStillRequired() throws {
        let exceptions = SeriesExceptions(window: window, keptSlots: [at(slots[3])],
                                          detached: [detached("Standup (moved room)", slot: slots[1])])
        let (outcome, log) = try run(exceptions, generated: Array(slots.dropFirst()).map(at), seriesStart: at(slots[0]))
        XCTAssertTrue(outcome.notApplied)
        XCTAssertEqual(log.events, [])
    }

    /// The same record with the window starting after the first slot: the first slot cannot be
    /// listed, so it is not required, and the restore applies (#319).
    func testTheSameRecordWithTheWindowAfterTheFirstSlotApplies() throws {
        let later = DateInterval(start: at("2028-04-09T10:00:00+08:00"), end: window.end)
        let exceptions = SeriesExceptions(window: later, keptSlots: [at(slots[3])],
                                          detached: [detached("Standup (moved room)", slot: slots[1])])
        let (outcome, _) = try run(exceptions, generated: Array(slots.dropFirst()).map(at), seriesStart: at(slots[0]))
        XCTAssertFalse(outcome.notApplied)
        XCTAssertEqual(outcome, .init(stayedDeleted: 1, oneOffs: 1))
    }
}
