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
        var rolledBack = 0
        var removedOneOffs: [String] = []
        var events: [String] = []
    }

    private func run(_ exceptions: SeriesExceptions, generated: [Date]? = nil, log: Log = Log(),
                     failRemoveAt: Date? = nil, failCreateTitle: String? = nil, failRollback: Bool = false,
                     failOneOffCleanup: Bool = false, writeThenThrow: Bool = false,
                     seriesStart: Date? = nil, createError: Error? = nil, removeError: Error? = nil) throws -> (SeriesExceptionsRestorer.Outcome, Log) {
        let outcome = try SeriesExceptionsRestorer.restore(
            exceptions: exceptions, seriesStart: seriesStart ?? at(slots[0]),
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
                log.created.append(detached.snapshot.title); log.events.append("create")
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

    /// #560's record: a plain occurrence kept at the first slot, and an edited occurrence recorded at that slot that
    /// starts at the second (its true slot; the second slot is in neither list). It does not match the recreated
    /// series: nothing is removed or written and the series stands from its rules alone. `main` dropped the edit at
    /// the anchor and removed the second slot as surplus.
    // spec-example: undo-history-discard / #560 restorer record at the first slot
    // spec-example: undo-history-discard / #285 a plain and an edited occurrence at the first slot do not match
    func testAPlainAndAnEditedOccurrenceAtTheFirstSlotRestoreFromTheRulesAlone() throws {
        let exceptions = SeriesExceptions(window: window, keptSlots: [at(slots[0]), at(slots[2]), at(slots[3])],
                                          detached: [detached("Edited", slot: slots[0], startingAt: slots[1])])
        let (outcome, log) = try run(exceptions)
        XCTAssertEqual(outcome, SeriesExceptionsRestorer.Outcome(stayedDeleted: 0, oneOffs: 0, notApplied: true))
        XCTAssertEqual(log.removed, [])
        XCTAssertEqual(log.created, [])
        XCTAssertEqual(log.rolledBack, 0)
        // Read through the series object, where the edited occurrence starts does not matter: at the first slot, or an
        // hour before it, the record is the same mismatch, with the same whole outcome (no removal, no one-off, no rollback).
        for start in [at(slots[0]), at(slots[0]).addingTimeInterval(-3600)] {
            let moved = SeriesExceptions(window: window, keptSlots: [at(slots[0]), at(slots[2]), at(slots[3])],
                                         detached: [DetachedOccurrence(slot: at(slots[0]), snapshot: UndoSnapshotFixtures.event(title: "Edited", startDate: start))])
            let (movedOutcome, movedLog) = try run(moved)
            XCTAssertEqual(movedOutcome, SeriesExceptionsRestorer.Outcome(stayedDeleted: 0, oneOffs: 0, notApplied: true), "\(start)")
            XCTAssertEqual(movedLog.removed, [], "\(start)")
            XCTAssertEqual(movedLog.created, [], "\(start)")
            XCTAssertEqual(movedLog.rolledBack, 0, "\(start)")
        }
    }

    /// #560: the control. An edit of the first occurrence itself (its slot not kept) keeps `main`'s path: the first
    /// occurrence is kept from the rule without its edit, flagged, nothing removed.
    // spec-example: undo-history-discard / #560 genuinely edited first occurrence
    func testAnEditedFirstOccurrenceThatIsNotAlsoKeptKeepsMainsPath() throws {
        let exceptions = SeriesExceptions(window: window, keptSlots: [at(slots[1]), at(slots[2]), at(slots[3])],
                                          detached: [detached("First (edited)", slot: slots[0])])
        XCTAssertFalse(exceptions.claimsFirstSlotTwice(seriesStart: at(slots[0])))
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

    /// #560: a record read through a stand-in (#326) whose claiming edited occurrence starts before the series' start keeps
    /// `main`'s path: the edit dropped at the anchor, and the second slot (the edit's recorded slot is the first, so the
    /// second is in neither list) removed as deleted on its own. Whether a delete through a stand-in removes occurrences
    /// before the stand-in is not measured (#662). The same record with the edited occurrence starting at or after the
    /// series' start restores from the rules alone, as one read through the series object does, unless a rule of the series
    /// ends by count (fix rounds 3-4: the stand-in keeps the count, so the rule would give as many slots past the series' end
    /// as occurrences precede the stand-in).
    func testAStandInRecordKeepsMainsPathForAnEditBeforeTheStandInOrACount() throws {
        var before = SeriesExceptions(window: window, keptSlots: [at(slots[0]), at(slots[2]), at(slots[3])],
                                      detached: [DetachedOccurrence(slot: at(slots[0]), snapshot: UndoSnapshotFixtures.event(
                                          title: "Edited", startDate: at(slots[0]).addingTimeInterval(-86_400)))])
        before.readThroughStandIn = true
        XCTAssertFalse(before.claimsFirstSlotTwice(seriesStart: at(slots[0])))
        let (outcome, log) = try run(before)
        XCTAssertEqual(outcome, SeriesExceptionsRestorer.Outcome(stayedDeleted: 1, oneOffs: 0, firstOccurrenceKeptFromRule: true))
        XCTAssertEqual(log.removed, [at(slots[1])])
        var after = SeriesExceptions(window: window, keptSlots: [at(slots[0]), at(slots[2]), at(slots[3])],
                                     detached: [detached("Edited", slot: slots[0], startingAt: slots[1])])
        after.readThroughStandIn = true
        XCTAssertEqual(try run(after).0, SeriesExceptionsRestorer.Outcome(stayedDeleted: 0, oneOffs: 0, notApplied: true))
        var count = after
        count.anyRuleEndsByCount = true
        XCTAssertFalse(count.claimsFirstSlotTwice(seriesStart: at(slots[0])))
        let (countOutcome, countLog) = try run(count)
        XCTAssertEqual(countOutcome, SeriesExceptionsRestorer.Outcome(stayedDeleted: 1, oneOffs: 0, firstOccurrenceKeptFromRule: true))
        XCTAssertEqual(countLog.removed, [at(slots[1])])
        // Through the series object a count does not change the answer: the recreated series starts at its first slot.
        var countThroughSeries = count
        countThroughSeries.readThroughStandIn = false
        XCTAssertTrue(countThroughSeries.claimsFirstSlotTwice(seriesStart: at(slots[0])))
    }

    /// #560: the restore judges the record with the recreated series' start, the forecast with the recorded start. They
    /// agree when the recreated series reads back with the recorded start (not measured on a device). Here it starts a
    /// week earlier: the record no longer claims that series' first slot and takes `main`'s path, writing the edit.
    func testTheRestoreJudgesTheRecordWithTheRecreatedSeriesStart() throws {
        let exceptions = SeriesExceptions(window: DateInterval(start: at("2028-03-26T10:00:00+08:00"), end: window.end),
                                          keptSlots: [at(slots[0]), at(slots[2]), at(slots[3])],
                                          detached: [detached("Edited", slot: slots[0], startingAt: slots[1])])
        let earlier = at("2028-03-27T10:00:00+08:00")
        XCTAssertTrue(exceptions.claimsFirstSlotTwice(seriesStart: at(slots[0])))
        XCTAssertFalse(exceptions.claimsFirstSlotTwice(seriesStart: earlier))
        let (outcome, log) = try run(exceptions, generated: [earlier] + slots.map(at), seriesStart: earlier)
        XCTAssertFalse(outcome.notApplied)
        XCTAssertEqual(log.created, ["Edited"])
    }

    /// #560: the predicate, first slot only. A later plain slot claimed twice (#659) is not this shape, and a first slot
    /// outside every window (#319) cannot be judged. A record read through a stand-in meets it only when the claiming edited
    /// occurrence starts at or after the series' start (to the second) and no rule of the series ends by count.
    func testTheFirstSlotIsClaimedTwiceOnlyAtTheFirstSlotAndInsideTheWindows() {
        var twice = SeriesExceptions(window: window, keptSlots: [at(slots[0]), at(slots[2])],
                                     detached: [detached("Edited", slot: slots[0], startingAt: slots[1])])
        XCTAssertTrue(twice.claimsFirstSlotTwice(seriesStart: at(slots[0])))
        XCTAssertFalse(twice.claimsFirstSlotTwice(seriesStart: at(slots[0]).addingTimeInterval(1)))
        // Read through a stand-in: the claiming edited occurrence must start at or after the series' start, to the second
        // (an event's start is whole seconds, so a second before the start is the nearest case that fails).
        twice.readThroughStandIn = true
        XCTAssertTrue(twice.claimsFirstSlotTwice(seriesStart: at(slots[0])), "a stand-in, the edit after the start")
        for (offset, claims) in [(-3600.0, false), (-1.0, false), (0.0, true), (1.0, true)] {
            var standIn = SeriesExceptions(window: window, keptSlots: [at(slots[0]), at(slots[2])],
                                           detached: [DetachedOccurrence(slot: at(slots[0]), snapshot: UndoSnapshotFixtures.event(
                                               title: "Edited", startDate: at(slots[0]).addingTimeInterval(offset)))])
            XCTAssertTrue(standIn.claimsFirstSlotTwice(seriesStart: at(slots[0])), "through the series object, \(offset)")
            standIn.readThroughStandIn = true
            XCTAssertEqual(standIn.claimsFirstSlotTwice(seriesStart: at(slots[0])), claims, "through a stand-in, \(offset)")
        }
        // #560 fix round 4: within a second before the series' start counts as at it (`sameInstant`). The series' start is
        // half a second after the slot here, so the edit at the slot starts before it, by less than a second.
        let halfAfter = at(slots[0]).addingTimeInterval(0.5)
        var withinASecond = SeriesExceptions(window: window, keptSlots: [at(slots[0]), at(slots[2])],
                                             detached: [DetachedOccurrence(slot: at(slots[0]), snapshot: UndoSnapshotFixtures.event(
                                                 title: "Edited", startDate: at(slots[0])))])
        withinASecond.readThroughStandIn = true
        XCTAssertLessThan(try XCTUnwrap(withinASecond.detached.first).snapshot.startDate, halfAfter)
        XCTAssertTrue(withinASecond.claimsFirstSlotTwice(seriesStart: halfAfter), "an edit less than a second before the start")
        let later = SeriesExceptions(window: window, keptSlots: [at(slots[0]), at(slots[1]), at(slots[3])],
                                     detached: [detached("Edited", slot: slots[1], startingAt: slots[2])])
        XCTAssertFalse(later.claimsFirstSlotTwice(seriesStart: at(slots[0])), "#659's shape")
        let outside = SeriesExceptions(window: DateInterval(start: at(slots[1]), end: window.end),
                                       keptSlots: [at(slots[0]), at(slots[2])], detached: [detached("Edited", slot: slots[0], startingAt: slots[1])])
        XCTAssertFalse(outside.claimsFirstSlotTwice(seriesStart: at(slots[0])))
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
