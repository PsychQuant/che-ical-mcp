import EventKit
import XCTest
@testable import CheICalMCP

/// #660 verify round 1: the holder at a stale recorded slot proves nothing about the deleted occurrence,
/// whichever name the series has: the recorded one, one an undo recreated from it, or one a rename gave
/// it. What tells it is whether an occurrence of the series is at the deleted occurrence's own start.
/// Store-level, on the in-memory store, in three host zones.
final class StaleSlotRecreatedTests: XCTestCase {
    private let zones = [TimeZone(identifier: "Asia/Taipei")!, TimeZone(identifier: "America/Los_Angeles")!, TimeZone(identifier: "UTC")!]
    private let series = UndoPostState.OccurrenceIDs(eventIdentifier: "S", externalIdentifier: "X-S")

    private func rid(_ slot: Date) -> String { "/RID=\(Int(slot.timeIntervalSinceReferenceDate))" }

    /// Seven daily 06:00 slots in `zone` from 2027-03-01; the series was moved one day later, so it runs
    /// on slots 1…6, and its occurrence on slot 2 was retitled before the move (its `/RID=` is slot 1).
    private func slots(_ zone: TimeZone) -> [Date] {
        let calendar = Calendar.gregorian(in: zone)
        let first = calendar.date(from: DateComponents(year: 2027, month: 3, day: 1, hour: 6))!
        return (0..<7).map { calendar.date(byAdding: .day, value: $0, to: first)! }
    }

    /// The occurrence's own-delete record: its origin is slot 1 (stale), its start slot 2.
    private func ownDeleteRecord(_ zone: TimeZone, all: [Date]) -> EventSnapshot {
        let origin = OccurrenceOrigin(series: series, slot: all[1], edited: true)
        return UndoSnapshotFixtures.event(title: "Edited", startDate: all[2], timeZone: zone).withOccurrenceOrigin(origin)
    }

    /// The whole-series delete of the moved series, recorded after the occurrence's own delete: its
    /// exceptions keep every slot but the deleted one (slot 2), as the capture records it.
    private func seriesDelete(_ zone: TimeZone, all: [Date]) -> EventSnapshot {
        let moved = Array(all[1...6])
        let exceptions = SeriesExceptions(window: DateInterval(start: all[0], end: all[6].addingTimeInterval(86_400)),
                                          keptSlots: moved.filter { $0 != all[2] }, detached: [])
        return UndoSnapshotFixtures.event(title: "Standup", weeklyOccurrences: 6, startDate: moved[0], timeZone: zone)
            .withSeriesIdentity(series).withExceptions(exceptions)
    }

    private func assertRefused(_ body: () throws -> Void, store: FakeSeriesExceptionsStore, _ label: String,
                               file: StaticString = #filePath, line: UInt = #line) {
        let saves = store.log.filter { $0.hasPrefix("save") }
        XCTAssertThrowsError(try body(), label, file: file, line: line) { error in
            XCTAssertFalse(error is UnrecoverableUndoError, "kept, \(label)", file: file, line: line)
            XCTAssertTrue(error.localizedDescription.contains("cannot decide"), "\(label): \(error.localizedDescription)", file: file, line: line)
        }
        XCTAssertEqual(store.log.filter { $0.hasPrefix("save") }, saves, "nothing written, \(label)", file: file, line: line)
    }

    /// Variant A (verify r1, logic): the occurrence's own delete, then the whole-series delete, then their
    /// undos in turn. The series' undo recreates it (a new identifier, noted) and keeps slot 2 deleted, as
    /// its exceptions say; the recreated series' plain occurrence holds the stale slot 1. `main` and the
    /// first #660 change answered "already held" there while slot 2 stayed empty.
    // spec-example: undo-history-discard / #660 a recreated series at the stale slot does not show the occurrence back
    func testARecreatedSeriesAtTheStaleSlotDoesNotShowTheOccurrenceBack() throws {
        for zone in zones {
            let all = slots(zone)
            let store = FakeSeriesExceptionsStore()
            store.zone = zone
            store.seriesSlots = Array(all[1...6])
            let whole = seriesDelete(zone, all: all)
            _ = try SeriesExceptionsUndo.recreateDeletedEvent(whole, calendar: whole.calendarIdentifier, in: store)
            XCTAssertFalse(store.events.contains { UndoPostState.sameInstant($0.start, all[2]) }, "slot 2 stays deleted, \(zone.identifier)")
            let own = ownDeleteRecord(zone, all: all)
            assertRefused({ _ = try SeriesExceptionsUndo.undoDeleteOccurrence(own, notCarriedOver: [], calendar: whole.calendarIdentifier, in: store) },
                          store: store, "occurrence record, \(zone.identifier)")
            // The same occurrence recorded as an event (`delete_events_batch` with [its own id, the series' id],
            // span all; the batch undoes the series first): `recreateDeletedEvent`.
            assertRefused({ _ = try SeriesExceptionsUndo.recreateDeletedEvent(own, calendar: whole.calendarIdentifier, in: store) },
                          store: store, "event record, \(zone.identifier)")
        }
    }

    /// Variant B (verify r1, logic and requirements): the series only renamed by this server (a move gave
    /// it new identifiers); it is the recorded series under another name.
    // spec-example: undo-history-discard / #660 a renamed series at the stale slot does not show the occurrence back
    func testARenamedSeriesAtTheStaleSlotDoesNotShowTheOccurrenceBack() throws {
        for zone in zones {
            let all = slots(zone)
            let store = FakeSeriesExceptionsStore()
            store.zone = zone
            let own = ownDeleteRecord(zone, all: all)
            let occurrences = store.addSeries(id: "G7", calendar: own.calendarIdentifier, title: "Standup", slots: Array(all[1...6]))
            store.drop(occurrences[1])
            store.noteRename(from: "S", to: "G7", externalIdentifier: "X-G7", calendar: own.calendarIdentifier)
            assertRefused({ _ = try SeriesExceptionsUndo.undoDeleteOccurrence(own, notCarriedOver: [], calendar: own.calendarIdentifier, in: store) },
                          store: store, zone.identifier)
            // Under the renamed name a plain occurrence at the start shows it back, as under the recorded one.
            store.add(.init(id: "G7", external: "X-G7", calendar: own.calendarIdentifier, title: "Standup", start: all[2], occurrenceDate: all[2], hasRules: true))
            XCTAssertEqual(try SeriesExceptionsUndo.undoDeleteOccurrence(own, notCarriedOver: [], calendar: own.calendarIdentifier, in: store).outcome,
                           .editedOccurrenceAlreadyHeld, "back at its start, \(zone.identifier)")
        }
    }

    /// A series recreated from its rules alone brings the occurrence back at its own start: held, as on `main`.
    // spec-example: undo-history-discard / #660 an occurrence of the series at the deleted one's start keeps the held answer
    func testAnOccurrenceOfTheSeriesAtTheDeletedOnesStartKeepsTheHeldAnswer() throws {
        for zone in zones {
            let all = slots(zone)
            let store = FakeSeriesExceptionsStore()
            store.zone = zone
            store.seriesSlots = Array(all[1...6])
            let rulesOnly = UndoSnapshotFixtures.event(title: "Standup", weeklyOccurrences: 6, startDate: all[1], timeZone: zone).withSeriesIdentity(series)
            _ = try SeriesExceptionsUndo.recreateDeletedEvent(rulesOnly, calendar: rulesOnly.calendarIdentifier, in: store)
            let own = ownDeleteRecord(zone, all: all)
            XCTAssertEqual(try SeriesExceptionsUndo.undoDeleteOccurrence(own, notCarriedOver: [], calendar: rulesOnly.calendarIdentifier, in: store).outcome,
                           .editedOccurrenceAlreadyHeld, zone.identifier)
        }
    }

    /// The accepted cost of verify round 3's decision (2026-12-10): an occurrence moved two hours on its own
    /// and deleted by its own identifier, whose slot a later write brought back as a plain occurrence. Its
    /// `/RID=` is its true slot here and `main`'s held answer was right, but the record cannot tell it from a
    /// stale slot: no occurrence that follows the rule starts at its start, so it is refused. The text says to
    /// look at the start and the slot and judge, and to give the entry up before recreating by hand.
    // spec-example: undo-history-discard / #660 an occurrence moved within its day whose slot is back is refused, the accepted cost
    func testAnOccurrenceMovedWithinItsDayWhoseSlotIsBackIsRefused() throws {
        for zone in zones {
            let all = slots(zone)
            let store = FakeSeriesExceptionsStore()
            store.zone = zone
            let origin = OccurrenceOrigin(series: series, slot: all[3], edited: true)
            let own = UndoSnapshotFixtures.event(title: "Edited", startDate: all[3].addingTimeInterval(7_200), timeZone: zone).withOccurrenceOrigin(origin)
            store.addSeries(id: "S", calendar: own.calendarIdentifier, title: "Standup", slots: all)
            assertRefused({ _ = try SeriesExceptionsUndo.undoDeleteOccurrence(own, notCarriedOver: [], calendar: own.calendarIdentifier, in: store) },
                          store: store, zone.identifier)
        }
    }

    /// The accepted cost, the other kind: an occurrence moved by two days on its own, its true slot brought
    /// back by a later write. No occurrence that follows the rule starts at its start, so it is refused (`main`
    /// answered held there, rightly); the text says to look at both places and to give the entry up before recreating.
    // spec-example: undo-history-discard / #660 an occurrence moved by days on its own whose slot is back is refused, the accepted cost
    func testAnOccurrenceMovedByWholeDaysCannotBeToldFromAStaleSlot() throws {
        let zone = zones[0]
        let all = slots(zone)
        let store = FakeSeriesExceptionsStore()
        store.zone = zone
        let origin = OccurrenceOrigin(series: series, slot: all[3], edited: true)
        let own = UndoSnapshotFixtures.event(title: "Edited", startDate: all[3].addingTimeInterval(86_400 * 2), timeZone: zone)
            .withOccurrenceOrigin(origin)
        store.addSeries(id: "S", calendar: own.calendarIdentifier, title: "Standup", slots: [all[0], all[1], all[2], all[3], all[4], all[6]])
        assertRefused({ _ = try SeriesExceptionsUndo.undoDeleteOccurrence(own, notCarriedOver: [], calendar: own.calendarIdentifier, in: store) },
                      store: store, "whole days")
    }
}
