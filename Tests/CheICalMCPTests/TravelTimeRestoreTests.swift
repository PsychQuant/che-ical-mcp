import EventKit
import XCTest
@testable import CheICalMCP

/// #714: an undo says when a travel time it wrote back did not take, a move's undo then keeps the copy, and a refusal
/// tells a value that could not be read from one that was changed.
final class TravelTimeRestoreTests: XCTestCase {
    private func event(_ minutes: Double?) throws -> EKEvent {
        let event = EKEvent(eventStore: SharedTestStore.store)
        event.title = "Visit"
        event.startDate = Date(timeIntervalSince1970: 1_810_000_000)
        event.endDate = event.startDate.addingTimeInterval(3600)
        guard EventTravelTime.canWrite(event) else { throw XCTSkip("this EventKit has no travelTime key") }
        if let minutes { XCTAssertTrue(EventTravelTime.write(minutes * 60, to: event)) }
        return event
    }

    // spec-example: event-travel-time / a travel time that did not take
    func testATravelTimeThatDidNotTake() {
        let log = TravelTimeRestoreLog()
        func answer(_ text: String = "Undone: X") -> String { TravelTimeRestoreLog.answer(text, unconfirmed: log.unconfirmed()) }
        log.wrote(1800) { 1800 }
        XCTAssertEqual(answer(), "Undone: X")
        log.wrote(2700) { nil }
        let one = "The restored event's travel time (45 minutes) did not read back after the save, so it may not be restored: check it in Calendar."
        XCTAssertEqual(answer(), "Undone: X. " + one)
        XCTAssertEqual(answer("Undone: X."), "Undone: X. " + one)
        log.wrote(30.4) { 29.6 }   // the same whole second, and 1 minute against 0 in the tools
        XCTAssertEqual(answer(), "Undone: X. The travel times of 2 restored events (45, 1 minutes) did not read back after the save, so they may not be restored: check them in Calendar.")
        XCTAssertEqual(log.unconfirmed(since: 2), [30.4], "a member of a batch asks about its own")
        let cleared = TravelTimeRestoreLog()
        cleared.wrote(0) { nil }   // a clearing whose event cannot be refreshed
        XCTAssertEqual(TravelTimeRestoreLog.answer("Undone: X", unconfirmed: cleared.unconfirmed()),
                       "Undone: X. The restored event's travel time (0 minutes) did not read back after the save, so it may not be restored: check it in Calendar.")
    }

    // spec-example: event-travel-time / a travel time is read once after the save
    func testATravelTimeIsReadOnceAfterTheSave() {
        for (first, later, back) in [(1800.0, 0.0, true), (0.0, 1800.0, false)] {
            let log = TravelTimeRestoreLog(), reads = NSMutableArray()
            log.wrote(1800) { reads.add("read"); return reads.count == 1 ? first : later }
            for _ in 0..<3 { XCTAssertEqual(log.unconfirmed(), back ? [] : [1800]) }
            XCTAssertEqual(reads.count, 1)
        }
    }

    /// Both restores note what the event is to have: written, or there before the save. No travel time that stays none is
    /// not noted. An event that was never saved does not refresh, so each one noted reads as not back.
    func testBothRestoresNoteWhatTheEventIsToHave() async throws {
        let calendar = EKCalendar(for: .event, eventStore: SharedTestStore.store)
        for (recorded, held, noted) in [(30.0, 0.0, [1800.0]), (30, 30, [1800]), (0, 30, [0]), (0, 0, [])] {
            let snapshot = EventSnapshot(from: try event(recorded))
            for restore in [{ (event: EKEvent) in snapshot.apply(to: event, calendar: calendar) },
                            { (event: EKEvent) in snapshot.applyRestoring(["travel_time"], to: event, calendar: calendar) }] {
                let log = TravelTimeRestoreLog(), target = try event(held)
                TravelTimeRestoreLog.$current.withValue(log) { restore(target) }
                XCTAssertEqual(EventTravelTime.seconds(of: target), recorded * 60)
                XCTAssertEqual(log.unconfirmed(), noted, "\(recorded) onto \(held)")
            }
        }
    }

    // spec-example: event-travel-time / a batch restored in part
    func testABatchRestoredInPart() async throws {
        let kept = try event(45), back = try event(45)
        kept.title = "Kept"; back.title = "Back"
        let members = [("K", kept), ("R", back)].map { UndoOperation.deleteEvent(id: $0, snapshot: EventSnapshot(from: $1)) }
        func ids(_ operations: [UndoOperation]) -> [String] {
            operations.map { if case .deleteEvent(let id, let snapshot) = $0 { return "\(id) \(snapshot.title)" } else { return "?" } }
        }
        let split = UndoBatchPartialRestore.split(members) { $0.itemTitle == "Kept" ? .missing : nil }
        do {
            _ = try await TravelTimeRestoreLog.reporting {
                let (message, kept) = try await UndoBatchPartialRestore.run(
                    members, restoreAvailable: true,
                    verify: { throw UndoRestoreDestinationMissingError(findings: split.findings, total: 2) }, split: { split },
                    runMembers: { restored in
                        // the restore itself, onto a new event that no store saves, so nothing reads back
                        for case .deleteEvent(_, let snapshot) in restored {
                            snapshot.apply(to: EKEvent(eventStore: SharedTestStore.store), calendar: EKCalendar(for: .event, eventStore: SharedTestStore.store))
                        }
                        return "Undone batch (1 operation)"
                    })
                return try UndoBatchPartialRestore.answer(message, kept: kept)
            }
            XCTFail("the partial restore arrives as this error")
        } catch let answer as UndoBatchKeptUnavailable {
            XCTAssertEqual(ids(answer.kept), ["K Kept"]); XCTAssertEqual(ids(answer.restored), ["R Back"])
            XCTAssertEqual(answer.message, "Undone batch (1 operation). 1 item of this batch was not restored, because the calendar or list each would be recreated in is missing or read-only: 1 event in a calendar that is not available: 'Kept'. This history entry was kept with only that item, under the same id; run undo again once their calendar or list is back (with restore_available set to true if only some of them can be restored then). A calendar or list that was deleted, or whose account was removed, does not come back. Giving up this undo with discard_id drops only that item and cannot be reversed: ask the user first; if they agree, read undo_history and call undo with discard_id set to its id. The restored event's travel time (45 minutes) did not read back after the save, so it may not be restored: check it in Calendar.")
        }
    }

    // spec-example: event-travel-time / the undo of a move by copy keeps the copy
    func testTheUndoOfAMoveByCopyKeepsTheCopy() async throws {
        let restored = "Undone: restored event 'Visit' (new ID: N). The copy the move made (id COPY) "
        let used = " This history entry is used up: running undo again undoes the operation before it, not this copy."
        let both = "and the event is now in both calendars: remove the copy there if it should go." + used
        let check = " The copy, if it is still there, may be the only event with the travel time: check it before removing it."
            + " The restored event's travel time (30 minutes) did not read back after the save, so it may not be restored: check it in Calendar."
        let recorded = EventSnapshot(from: try event(30))
        let move = UndoOperation.createEvent(id: "COPY", title: "Visit", created: recorded)
        let expected = try XCTUnwrap(move.undoPostState)
        /// Only the store is replaced: what it holds, what the restored event reads, and the removal.
        func undo(copy: EKEvent?, reads: Double) async throws -> (answer: String, removed: Int) {
            let removals = NSMutableArray()
            let answer = try await TravelTimeRestoreLog.reporting {
                let undone = try await MoveByCopyUndo.run(copyID: "COPY", restoreOriginal: {
                    TravelTimeRestoreLog.current?.wrote(1800) { reads }
                    return .written("Undone: restored event 'Visit' (new ID: N)")
                }, checkAndRemove: {
                    try await MoveByCopyUndo.removeUnchanged(
                        find: {
                            try UndoTargetCheck.check(expected, verb: .undo, lookup: { copy }, refresh: { _ in true },
                                                      conflicts: { expected.changedFields(in: $0) },
                                                      refusal: { move.postStateRefusal(verb: .undo, changedFields: $1, current: $0) })
                        }, hasAttendees: { $0.hasAttendees }, travelTimeMissing: { TravelTimeRestoreLog.missing(since: 0) },
                        remove: { _ in removals.add("COPY") }, describe: { "\($0)" })
                })
                return MoveByCopyUndo.message(restore: undone.restore, title: "Visit", copyID: "COPY", copy: undone.copy,
                                              travelTimeMissing: TravelTimeRestoreLog.missing(since: 0))
            }
            return (answer, removals.count)
        }
        let same = try await undo(copy: try event(30), reads: 0)
        XCTAssertEqual(same.answer, restored + "was not removed, since the restored event's travel time did not read back; it was left in the calendar it was moved to, " + both + check)
        XCTAssertEqual(same.removed, 0)
        let later = try event(30)
        later.title = "Later"
        let changed = try await undo(copy: later, reads: 0)
        XCTAssertEqual(changed.answer, restored + "was changed after the move (title), so it was left in the calendar it was moved to, " + both + check)
        XCTAssertEqual(changed.removed, 0)
        let gone = try await undo(copy: nil, reads: 0)
        XCTAssertEqual(gone.answer, restored + "was not found under its recorded identifier (deleted, given a new identifier by its account, or, made a series, recreated by the undo of its delete as a new series whose occurrences edited on their own came back as separate events), so nothing was removed; if it is still in the calendar it was moved to, the event is in both calendars: remove the copy there if it should go." + used + check)
        XCTAssertEqual(gone.removed, 0)
        let back = try await undo(copy: try event(30), reads: 1800)
        XCTAssertEqual(back.answer, "Undone: restored event 'Visit' (new ID: N). The copy the move made was removed from the calendar it was moved to.")
        XCTAssertEqual(back.removed, 1)
    }

    // spec-example: event-travel-time / a refusal for a travel time that was not seen
    func testARefusalForATravelTimeThatWasNotSeen() throws {
        let old = EventSnapshot(from: try event(30))
        var saved = old
        saved.travelTime = nil
        let update = UndoOperation.updateEvent(id: "E", oldSnapshot: old, saved: saved)
        let expected = try XCTUnwrap(update.undoPostState)
        func refusal(title: String, minutes: Double) throws -> String? {
            let current = try event(minutes)
            current.title = title
            do {
                _ = try UndoTargetCheck.check(expected, verb: .undo, lookup: { current }, refresh: { _ in true },
                                              conflicts: { expected.changedFields(in: $0) },
                                              refusal: { update.postStateRefusal(verb: .undo, changedFields: $1, current: $0) })
                return nil
            } catch { return error.localizedDescription }
        }
        let giveUp = "ask the user whether to give up this undo; if they agree, read undo_history and call undo with discard_id set to its id."
        XCTAssertEqual(try refusal(title: "Visit", minutes: 0), "Cannot undo: the travel time of the event 'Visit' could not be read after this operation, so undo cannot tell whether it was changed since, and writing it back (30 minutes) could overwrite a later change. Nothing else differs from what the operation left. Nothing was written and this history entry was kept. keep_later_edits refuses for the same reason. To go on, " + giveUp)
        let both = try XCTUnwrap(try refusal(title: "Later", minutes: 0))
        XCTAssertEqual(both, "Cannot undo: the event 'Visit' was changed after this operation (title), in another app, by the calendar server, or by a later operation of this server that has no entry in the undo history now (for example one whose entry was given up with discard_id). Undoing now would overwrite or delete that change, so nothing was written and this history entry was kept; ask the user whether to change it back and run undo again, or to give up this undo; if they agree to give it up, read undo_history and call undo with discard_id set to its id. A change made back through this server is recorded as an entry of its own above this one, and the next undo takes that entry first: give it up with discard_id, then run undo again; a change made back in another app records nothing here."
            + " The travel time could not be read after the update, so undo cannot tell whether the update or a later edit changed it. Besides it, the update changed: none of the fields undo restores. Changed after it: title. Changing these back is not enough, and keep_later_edits refuses for the same reason.")
        XCTAssertNil(try refusal(title: "Visit", minutes: 30), "already at the value undo writes")
    }

    /// Where the pieces are put together: each entry of an undo opens one log, and a move asks about what its own
    /// restore wrote.
    func testWhereAnUndoReportsIt() throws {
        let manager = SourceScan.collapsingWhitespace(try SourcePins.source("EventKit/EventKitManager.swift"))
        let keep = SourceScan.collapsingWhitespace(try SourcePins.source("EventKit/EventKitManager+KeepLaterEdits.swift"))
        XCTAssertTrue(manager.contains("withWriteLease { try await self.reportingTravelTimes { try await self.executeUndo(operation, restoreAvailable: restoreAvailable) } }"))
        XCTAssertTrue(keep.contains("return try await reportingTravelTimes { try await self.undoUpdatedEventKeepingLaterEdits(operation, old: old, saved: saved) }"))
        XCTAssertTrue(manager.contains("withWriteLease { try await self.reportingTravelTimes { try await self.executeUndo(operation) } }"))
        XCTAssertTrue(manager.contains("let travelTimes = TravelTimeRestoreLog.current?.count ?? 0 let undone = try await MoveByCopyUndo.run("))
        XCTAssertTrue(manager.contains("copy: undone.copy, travelTimeMissing: TravelTimeRestoreLog.missing(since: travelTimes))"))
    }
}
