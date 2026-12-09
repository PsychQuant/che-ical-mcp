import EventKit
import XCTest
@testable import CheICalMCP

/// #660: an occurrence edited on its own keeps its `/RID=` at its old slot when the whole series is moved by
/// whole periods (measured on iCloud for a daily +24 h move, #560). Deleted through its own identifier, its
/// record's slot is then the moved series' first slot, which the series' own plain first occurrence holds.
/// `main`'s #321 check found that occurrence and answered that the series already holds the deleted
/// occurrence, writing nothing while the occurrence's own day stayed empty. Now, where the only holder at the
/// recorded slot belongs to the recorded series itself (no recreation of it noted by this server) and the
/// occurrence did not start at that slot, the check cannot decide: the undo is refused, nothing is written and
/// the entry is kept. Store-level, in three host zones, on the in-memory store.
final class StaleSlotUndoTests: XCTestCase {
    private let day: TimeInterval = 86_400
    private let zones = [TimeZone(identifier: "Asia/Taipei")!, TimeZone(identifier: "America/Los_Angeles")!, TimeZone(identifier: "UTC")!]

    private func rid(_ slot: Date) -> String { "/RID=\(Int(slot.timeIntervalSinceReferenceDate))" }

    /// Slots of a daily (1) or weekly (7) rule at 06:00 local time in `zone` from 2027-03-01.
    private func slots(stepDays: Int, count: Int, in zone: TimeZone) -> [Date] {
        let first = Calendar.gregorian(in: zone).date(from: DateComponents(year: 2027, month: 3, day: 1, hour: 6))!
        return (0..<count).map { Calendar.gregorian(in: zone).date(byAdding: .day, value: $0 * stepDays, to: first)! }
    }

    /// A series of six whose second occurrence was retitled, then the whole series moved one period later: the
    /// second occurrence's `/RID=` is its old slot, the moved series' first slot. The second occurrence is then
    /// deleted through its own identifier. Returns the store (the series without that occurrence), its record,
    /// and the moved slots.
    private func staleShape(stepDays: Int, zone: TimeZone, edited index: Int = 1) throws -> (FakeSeriesExceptionsStore, EventSnapshot, [Date]) {
        let all = slots(stepDays: stepDays, count: 7, in: zone)
        let original = Array(all[0..<6]), moved = Array(all[1..<7])
        let store = FakeSeriesExceptionsStore()
        store.zone = zone
        let occurrences = store.addSeries(id: "S", calendar: "C", title: "Standup", slots: moved)
        let edited = occurrences[index]
        edited.id = "S" + rid(original[index])
        edited.external = "X-S" + rid(original[index])
        edited.detached = true
        edited.title = "Edited"
        let origin = try XCTUnwrap(OccurrenceOrigin.of(eventIdentifier: edited.id, externalIdentifier: edited.external,
                                                       occurrenceDate: edited.occurrenceDate, isAllDay: false, isDetached: true, zone: zone))
        XCTAssertTrue(UndoPostState.sameInstant(origin.slot, moved[index - 1]), "the stale /RID= names the slot before it")
        store.drop(edited)
        let record = UndoSnapshotFixtures.event(title: "Edited", startDate: edited.start).withOccurrenceOrigin(origin)
        return (store, record, moved)
    }

    private func assertRefusedWritingNothing(_ body: () throws -> Void, store: FakeSeriesExceptionsStore, _ label: String) {
        let before = store.events.count
        XCTAssertThrowsError(try body(), label) { error in
            XCTAssertFalse(error is UnrecoverableUndoError, "the entry is kept, \(label)")
            XCTAssertTrue(error.localizedDescription.contains("cannot decide"), "\(label): \(error.localizedDescription)")
        }
        XCTAssertEqual(store.events.count, before, "nothing written, \(label)")
        XCTAssertFalse(store.log.contains { $0.hasPrefix("save") || $0.hasPrefix("remove") }, "\(label): \(store.log)")
    }

    /// The undo of the occurrence's own delete (`undoDeleteOccurrence`), daily +24 h and weekly +7 d.
    // spec-example: undo-history-discard / #660 the own delete of a stale occurrence is refused
    func testTheOwnDeleteOfAStaleOccurrenceAfterAMoveByOnePeriodIsRefused() throws {
        for zone in zones {
            for stepDays in [1, 7] {
                let label = "\(zone.identifier), step \(stepDays) d"
                let (store, record, _) = try staleShape(stepDays: stepDays, zone: zone)
                assertRefusedWritingNothing({ _ = try SeriesExceptionsUndo.undoDeleteOccurrence(record, notCarriedOver: [], calendar: "C", in: store) },
                                            store: store, label)
            }
        }
    }

    /// An occurrence edited on its own deleted by its own identifier as an event (`recordingSeriesDelete`
    /// gives that `.deleteEvent` record the occurrence's origin), undone through `recreateDeletedEvent`:
    /// the same refusal, before anything is written. A split move's source goes through
    /// `undoDeleteOccurrence` (`StaleSlotUndoHandlerTests`).
    // spec-example: undo-history-discard / #660 an edited occurrence deleted as an event in the same shape is refused
    func testAnEditedOccurrenceDeletedAsAnEventInTheSameShapeIsRefused() throws {
        for zone in zones {
            let label = zone.identifier
            let (store, record, _) = try staleShape(stepDays: 1, zone: zone)
            XCTAssertFalse(record.restoresFromRules)
            assertRefusedWritingNothing({ _ = try SeriesExceptionsUndo.recreateDeletedEvent(record, calendar: "C", in: store) }, store: store, label)
        }
    }

    /// The same mechanism reaches a later slot: the third occurrence edited, its `/RID=` the moved series'
    /// second slot. The rule names no slot, so it is refused too.
    // spec-example: undo-history-discard / #660 a stale record on a later slot is refused too
    func testAStaleRecordOnALaterSlotIsRefusedToo() throws {
        for zone in zones {
            let (store, record, _) = try staleShape(stepDays: 7, zone: zone, edited: 2)
            assertRefusedWritingNothing({ _ = try SeriesExceptionsUndo.undoDeleteOccurrence(record, notCarriedOver: [], calendar: "C", in: store) },
                                        store: store, zone.identifier)
        }
    }

    /// Controls: each of the three conditions false on its own keeps `main`'s held answer.
    // spec-example: undo-history-discard / #660 shapes outside the three conditions keep the held answer
    func testShapesOutsideTheThreeConditionsKeepTheHeldAnswer() throws {
        for zone in zones {
            // Condition 2: an occurrence edited in place starts at its slot.
            let slots = slots(stepDays: 7, count: 3, in: zone)
            let inPlace = FakeSeriesExceptionsStore()
            inPlace.zone = zone
            _ = inPlace.addSeries(id: "S", calendar: "C", title: "Standup", slots: slots)
            let inPlaceOrigin = OccurrenceOrigin(series: .init(eventIdentifier: "S", externalIdentifier: "X-S"), slot: slots[1], edited: true)
            let inPlaceRecord = UndoSnapshotFixtures.event(title: "Edited", startDate: slots[1]).withOccurrenceOrigin(inPlaceOrigin)
            XCTAssertEqual(try SeriesExceptionsUndo.undoDeleteOccurrence(inPlaceRecord, notCarriedOver: [], calendar: "C", in: inPlace).outcome,
                           .editedOccurrenceAlreadyHeld, zone.identifier)

            // Condition 1: a record not edited on its own.
            let plain = FakeSeriesExceptionsStore()
            plain.zone = zone
            _ = plain.addSeries(id: "S", calendar: "C", title: "Standup", slots: slots)
            let plainOrigin = OccurrenceOrigin(series: .init(eventIdentifier: "S", externalIdentifier: "X-S"), slot: slots[1])
            let plainRecord = UndoSnapshotFixtures.event(title: "Standup", startDate: slots[2]).withOccurrenceOrigin(plainOrigin)
            XCTAssertEqual(try SeriesExceptionsUndo.undoDeleteOccurrence(plainRecord, notCarriedOver: [], calendar: "C", in: plain).outcome,
                           .occurrenceAlreadyHeld, zone.identifier)

            // Condition 3: the holder is a series this server recreated from the recorded one (#321's case).
            let (recreated, record, _) = try staleShape(stepDays: 1, zone: zone)
            for event in recreated.events { event.id = "S2"; event.external = "X-S2" }
            recreated.noteRecreation(of: .init(eventIdentifier: "S", externalIdentifier: "X-S"),
                                     as: .init(eventIdentifier: "S2", externalIdentifier: "X-S2"))
            XCTAssertEqual(try SeriesExceptionsUndo.undoDeleteOccurrence(record, notCarriedOver: [], calendar: "C", in: recreated).outcome,
                           .editedOccurrenceAlreadyHeld, zone.identifier)
        }
    }

    /// The limit: a store that recreates a series under the removed identifier. `SeriesRecreations` keeps no
    /// link from a series to itself, so its occurrences read as the recorded series' own and the stale
    /// shape is refused there too, where an undo of a whole-series delete may have brought the slot back
    /// (`main` answered "held" and also wrote nothing).
    // spec-example: undo-history-discard / #660 a recreation under the same identifier is refused, writing nothing
    func testARecreationUnderTheSameIdentifierIsRefusedWritingNothing() throws {
        let (store, record, _) = try staleShape(stepDays: 1, zone: zones[0])
        let same = UndoPostState.OccurrenceIDs(eventIdentifier: "S", externalIdentifier: "X-S")
        store.noteRecreation(of: same, as: same)
        XCTAssertTrue(store.recreations(of: same).isEmpty, "no link from a series to itself")
        assertRefusedWritingNothing({ _ = try SeriesExceptionsUndo.undoDeleteOccurrence(record, notCarriedOver: [], calendar: "C", in: store) },
                                    store: store, "same identifier")
    }

    /// Condition 3 never refuses a slot `isHeld` calls free: refused records are a subset of `main`'s held ones.
    func testTheConditionImpliesTheGuardsHeldAnswer() {
        let slot = Date(timeIntervalSince1970: 1_900_000_000)
        let series = UndoPostState.OccurrenceIDs(eventIdentifier: "S", externalIdentifier: "X-S")
        let other = UndoPostState.OccurrenceIDs(eventIdentifier: "S2", externalIdentifier: "X-S2")
        let origin = OccurrenceOrigin(series: series, slot: slot, edited: true)
        let holders: [[OccurrenceSlotGuard.SeriesHolder]] = [
            [], [.init(ids: series, slot: slot)], [.init(ids: other, slot: slot)],
            [.init(ids: series, slot: slot), .init(ids: other, slot: slot)],
            [.init(ids: series, slot: slot.addingTimeInterval(3600))]]
        for recreated in [[], [other], [series]] {
            for list in holders {
                let refused = StaleSlotCheck.heldOnlyByTheRecordedSeries(origin, recreatedAs: recreated, by: list)
                if refused { XCTAssertTrue(OccurrenceSlotGuard.isHeld(origin, recreatedAs: recreated, by: list)) }
                XCTAssertEqual(refused, recreated.isEmpty && list.contains { UndoPostState.sameInstant($0.slot, slot) && $0.ids == series }
                                          || (recreated == [other] && list == [.init(ids: series, slot: slot)]),
                               "\(recreated) \(list)")
            }
        }
        XCTAssertFalse(StaleSlotCheck.mayBeStale(origin, recordedStart: slot.addingTimeInterval(0.5)), "within the guard's one second")
        XCTAssertTrue(StaleSlotCheck.mayBeStale(origin, recordedStart: slot.addingTimeInterval(1)))
        XCTAssertFalse(StaleSlotCheck.mayBeStale(OccurrenceOrigin(series: series, slot: slot), recordedStart: slot.addingTimeInterval(86_400)))
    }
}
