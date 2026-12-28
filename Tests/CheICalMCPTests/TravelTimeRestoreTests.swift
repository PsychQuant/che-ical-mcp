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

    /// Both restores note what they write, and only what they write.
    func testBothRestoresNoteWhatTheyWrite() async throws {
        let snapshot = EventSnapshot(from: try event(30)), calendar = EKCalendar(for: .event, eventStore: SharedTestStore.store)
        for restore in [{ (event: EKEvent) in snapshot.apply(to: event, calendar: calendar) },
                        { (event: EKEvent) in snapshot.applyRestoring(["travel_time"], to: event, calendar: calendar) }] {
            let changed = TravelTimeRestoreLog(), same = TravelTimeRestoreLog()
            let without = try event(0), with = try event(30)
            TravelTimeRestoreLog.$current.withValue(changed) { restore(without) }
            TravelTimeRestoreLog.$current.withValue(same) { restore(with) }
            XCTAssertEqual(EventTravelTime.seconds(of: without), 1800, "written back")
            // an event that was never saved does not refresh, so it reads as not confirmed
            XCTAssertEqual(changed.unconfirmed(), [1800])
            XCTAssertEqual(same.unconfirmed(), [], "nothing was written")
        }
    }

    // spec-example: event-travel-time / a batch restored in part
    func testABatchRestoredInPart() async throws {
        let members = ["K", "R"].map { UndoOperation.deleteEvent(id: $0, snapshot: UndoSnapshotFixtures.event(title: $0)) }
        func titles(_ operations: [UndoOperation]) -> [String] {
            operations.map { if case .deleteEvent(_, let snapshot) = $0 { return snapshot.title } else { return "?" } }
        }
        let split = UndoBatchPartialRestore.split(members) { $0.itemTitle == "K" ? .missing : nil }
        do {
            _ = try await TravelTimeRestoreLog.reporting {
                let (message, kept) = try await UndoBatchPartialRestore.run(
                    members, restoreAvailable: true,
                    verify: { throw UndoRestoreDestinationMissingError(findings: split.findings, total: 2) }, split: { split },
                    runMembers: { restored in
                        XCTAssertEqual(titles(restored), ["R"])
                        TravelTimeRestoreLog.current?.wrote(2700) { nil }
                        return "Undone batch (1 operation)"
                    })
                return try UndoBatchPartialRestore.answer(message, kept: kept)
            }
            XCTFail("the partial restore arrives as this error")
        } catch let answer as UndoBatchKeptUnavailable {
            XCTAssertEqual(titles(answer.kept), ["K"]); XCTAssertEqual(titles(answer.restored), ["R"])
            XCTAssertEqual(answer.message, UndoBatchPartialRestore.keptMessage(restored: "Undone batch (1 operation)", kept: split)
                + " The restored event's travel time (45 minutes) did not read back after the save, so it may not be restored: check it in Calendar.")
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
        XCTAssertEqual(gone.answer, MoveByCopyUndo.message(restore: .written("Undone: restored event 'Visit' (new ID: N)"), title: "Visit", copyID: "COPY", copy: .notFound) + check)
        XCTAssertTrue(gone.answer.hasPrefix(restored + "was not found under its recorded identifier ("), gone.answer)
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
        XCTAssertEqual(both, UndoTargetChangedError(verb: .undo, kind: .event, title: "Visit", changedFields: ["title"]).message
            + " The update changed: travel_time. Changed after it: title. The travel time could not be read after the update, so undo cannot tell whether it was changed since: changing the other fields back is not enough, and keep_later_edits refuses for the same reason.")
        XCTAssertTrue(both.hasPrefix("Cannot undo: the event 'Visit' was changed after this operation (title), "), both)
        XCTAssertEqual(both.components(separatedBy: "keep_later_edits").count, 2, "named once, as refusing")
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
