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
        log.wrote(0) { nil }   // cleared, on a Mac that cannot read the key
        XCTAssertEqual(answer(), "Undone: X")
        log.wrote(2700) { nil }
        let one = "The restored event's travel time (45 minutes) did not read back after the save, so it may not be restored: check it in Calendar."
        XCTAssertEqual(answer(), "Undone: X. " + one)
        XCTAssertEqual(answer("Undone: X."), "Undone: X. " + one)
        log.wrote(30.4) { 29.6 }   // the same whole second, and 1 minute against 0 in the tools
        XCTAssertEqual(answer(), "Undone: X. The travel times of 2 restored events (45, 1 minutes) did not read back after the save, so they may not be restored: check them in Calendar.")
        XCTAssertEqual(log.unconfirmed(since: 3), [30.4], "a member of a batch asks about its own")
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
        let kept = UndoOperation.deleteEvent(id: "K", snapshot: EventSnapshot(from: try event(nil)))
        let back = UndoOperation.deleteEvent(id: "R", snapshot: EventSnapshot(from: try event(45)))
        do {
            _ = try await TravelTimeRestoreLog.reporting {
                TravelTimeRestoreLog.current?.wrote(2700) { nil }
                throw UndoBatchKeptUnavailable(kept: [kept], restored: [back], message: "Undone batch (1 operation).")
            }
            XCTFail("the partial restore arrives as this error")
        } catch let answer as UndoBatchKeptUnavailable {
            XCTAssertEqual(answer.kept.count, 1); XCTAssertEqual(answer.restored.count, 1)
            XCTAssertEqual(answer.message, "Undone batch (1 operation). The restored event's travel time (45 minutes) did not read back after the save, so it may not be restored: check it in Calendar.")
        }
    }

    // spec-example: event-travel-time / the undo of a move by copy keeps the copy
    func testTheUndoOfAMoveByCopyKeepsTheCopy() async throws {
        let restored = "Undone: restored event 'Visit' (new ID: N). The copy the move made (id COPY) "
        let end = "and the event is now in both calendars: remove the copy there if it should go. This history entry is used up: running undo again undoes the operation before it, not this copy. The copy may be the only event with the travel time: check it before removing it."
        for (changed, words) in [([String](), "was not removed, since the restored event's travel time did not read back; it was left in the calendar it was moved to, "),
                                 (["title"], "was changed after the move (title), so it was left in the calendar it was moved to, ")] {
            let removals = NSMutableArray()
            let answer = try await TravelTimeRestoreLog.$current.withValue(TravelTimeRestoreLog()) {
                let undone = try await MoveByCopyUndo.run(copyID: "COPY", restoreOriginal: {
                    TravelTimeRestoreLog.current?.wrote(1800) { 0 }
                    return .written("Undone: restored event 'Visit' (new ID: N)")
                }, checkAndRemove: {
                    if !changed.isEmpty { throw UndoTargetChangedError(verb: .undo, kind: .event, title: "Visit", changedFields: changed) }
                    try MoveByCopyUndo.keepCopy(whenTravelTimeMissing: TravelTimeRestoreLog.missing(since: 0))
                    removals.add("COPY")
                })
                return MoveByCopyUndo.message(restore: undone.restore, title: "Visit", copyID: "COPY", copy: undone.copy,
                                              travelTimeMissing: TravelTimeRestoreLog.missing(since: 0))
            }
            XCTAssertEqual(answer, restored + words + end)
            XCTAssertEqual(removals.count, 0)
        }
        // nothing to add once the copy is gone, or when the travel time read back
        for (copy, missing) in [(MoveByCopyUndo.Copy.removed, true), (.hasAttendees, false)] {
            XCTAssertEqual(MoveByCopyUndo.message(restore: .written("R"), title: "Visit", copyID: "COPY", copy: copy, travelTimeMissing: missing),
                           MoveByCopyUndo.message(restore: .written("R"), title: "Visit", copyID: "COPY", copy: copy))
        }
    }

    // spec-example: event-travel-time / a refusal for a travel time that was not seen
    func testARefusalForATravelTimeThatWasNotSeen() throws {
        let old = EventSnapshot(from: try event(30))
        var saved = old
        saved.travelTime = nil
        let update = UndoOperation.updateEvent(id: "E", oldSnapshot: old, saved: saved)
        func text(title: String) throws -> String {
            let current = try event(0)
            current.title = title
            let changed = saved.changedFields(in: EventSnapshot(from: current), restoring: old)
            XCTAssertEqual(changed, title == "Visit" ? ["travel_time"] : ["title", "travel_time"])
            return update.postStateRefusal(verb: .undo, changedFields: changed, current: current).localizedDescription
        }
        let giveUp = "ask the user whether to give up this undo; if they agree, read undo_history and call undo with discard_id set to its id."
        XCTAssertEqual(try text(title: "Visit"), "Cannot undo: the travel time of the event 'Visit' could not be read after this operation, so undo cannot tell whether it was changed since, and writing it back (30 minutes) could overwrite a later change. Nothing else differs from what the operation left. Nothing was written and this history entry was kept. keep_later_edits refuses for the same reason. To go on, " + giveUp)
        let both = try text(title: "Later")
        XCTAssertTrue(both.hasPrefix("Cannot undo: the event 'Visit' was changed after this operation (title), "), both)
        XCTAssertTrue(both.hasSuffix(" The update changed: travel_time. Changed after it: title. The travel time could not be read after the update, so undo cannot tell whether it was changed since: changing the other fields back is not enough, and keep_later_edits refuses for the same reason."), both)
    }

    /// Where the pieces are put together: each entry of an undo opens one log, and the copy is checked against it after
    /// the attendees and before it is removed.
    func testWhereAnUndoReportsIt() throws {
        let manager = SourceScan.collapsingWhitespace(try SourcePins.source("EventKit/EventKitManager.swift"))
        let keep = SourceScan.collapsingWhitespace(try SourcePins.source("EventKit/EventKitManager+KeepLaterEdits.swift"))
        XCTAssertTrue(manager.contains("withWriteLease { try await self.reportingTravelTimes { try await self.executeUndo(operation, restoreAvailable: restoreAvailable) } }"))
        XCTAssertTrue(keep.contains("return try await reportingTravelTimes { try await self.undoUpdatedEventKeepingLaterEdits(operation, old: old, saved: saved) }"))
        XCTAssertTrue(manager.contains("withWriteLease { try await self.reportingTravelTimes { try await self.executeUndo(operation) } }"))
        let order = ["throw MoveByCopyUndo.CopyHasAttendees()", "try MoveByCopyUndo.keepCopy(whenTravelTimeMissing: TravelTimeRestoreLog.missing(since: travelTimes))", "try self.removeMoveCopy(event)"]
        let found = order.compactMap { manager.range(of: $0)?.lowerBound }
        XCTAssertEqual(found.count, 3)
        XCTAssertTrue(manager.contains("let travelTimes = TravelTimeRestoreLog.current?.count ?? 0 let undone = try await MoveByCopyUndo.run("))
        XCTAssertTrue(manager.contains("copy: undone.copy, travelTimeMissing: TravelTimeRestoreLog.missing(since: travelTimes))"))
        XCTAssertEqual(found, found.sorted())
    }
}
