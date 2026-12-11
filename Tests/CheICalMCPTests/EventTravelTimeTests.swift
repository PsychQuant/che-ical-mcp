import EventKit
import MCP
import XCTest
@testable import CheICalMCP

/// #628: `travel_time_minutes`'s parsing and response fields, and the read and write of the
/// undocumented key on an in-memory event.
final class EventTravelTimeTests: XCTestCase {
    func testWholeMinutesFromZeroToADayParse() throws {
        XCTAssertEqual(try EventTravelTime.parse(["travel_time_minutes": .int(0)]), 0)
        XCTAssertEqual(try EventTravelTime.parse(["travel_time_minutes": .int(45)]), 45)
        XCTAssertEqual(try EventTravelTime.parse(["travel_time_minutes": .int(1440)]), 1440)
        XCTAssertEqual(try EventTravelTime.parse(["travel_time_minutes": .double(30)]), 30)
        XCTAssertNil(try EventTravelTime.parse([:]))
        XCTAssertNil(try EventTravelTime.parse(["travel_time_minutes": .null]))
    }

    func testOtherValuesAreRefused() {
        for value: Value in [.int(-1), .int(1441), .double(12.5), .bool(true)] {
            XCTAssertThrowsError(try EventTravelTime.parse(["travel_time_minutes": value]), "\(value)")
        }
        XCTAssertThrowsError(try EventTravelTime.parse(["travel_time_minutes": .int(2000)])) { error in
            XCTAssertTrue(error.localizedDescription.contains("from 0 to 1440"), "\(error)")
        }
    }

    func testResponseFields() {
        XCTAssertTrue(EventTravelTime.responseFields(requested: nil, saved: 30, skipped: false).isEmpty)
        let kept = EventTravelTime.responseFields(requested: 30, saved: 30, skipped: false)
        XCTAssertEqual(kept["travel_time_minutes"] as? Int, 30)
        XCTAssertNil(kept["travel_time_note"])
        let other = EventTravelTime.responseFields(requested: 30, saved: nil, skipped: false)
        XCTAssertNil(other["travel_time_minutes"])
        XCTAssertEqual(other["travel_time_note"] as? String, "The event read back with no travel time after the save, not 30 minutes.")
        let skipped = EventTravelTime.responseFields(requested: 30, saved: 15, skipped: true)
        XCTAssertEqual(skipped["travel_time_minutes"] as? Int, 15)
        XCTAssertTrue((skipped["travel_time_note"] as? String)?.contains("wrote nothing") == true)
    }

    func testMinutesRound() {
        XCTAssertEqual(EventTravelTime.minutes(1800), 30)
        XCTAssertEqual(EventTravelTime.minutes(89), 1)
        XCTAssertNil(EventTravelTime.minutes(nil))
        XCTAssertNil(EventTravelTime.minutes(.nan))
        XCTAssertNil(EventTravelTime.minutes(.infinity))
    }

    /// Review round 2: the exemption for a field already back at the undo's target needs the target read.
    func testAnUnknownTargetDoesNotExemptALaterValue() throws {
        func snap(_ seconds: Double?) throws -> EventSnapshot {
            let event = EKEvent(eventStore: SharedTestStore.store)
            event.title = "Visit"
            event.startDate = Date(timeIntervalSince1970: 1_810_000_000)
            event.endDate = event.startDate.addingTimeInterval(3600)
            guard EventTravelTime.canWrite(event) else { throw XCTSkip("this EventKit has no travelTime key") }
            if let seconds { XCTAssertTrue(EventTravelTime.write(seconds, to: event)) }
            var snapshot = EventSnapshot(from: event)
            if seconds == nil { snapshot.travelTime = nil }
            return snapshot
        }
        let target = try snap(nil), saved = try snap(2700), now = try snap(3600)
        XCTAssertEqual(saved.changedFields(in: now, restoring: target), ["travel_time"])
        XCTAssertEqual(saved.changedFields(in: now, restoring: try snap(3600)), [])
        // Review round 5: the target exemption is exact, and an unseen write with a value to restore refuses.
        XCTAssertEqual(try snap(1800).changedFields(in: try snap(30.4), restoring: try snap(29.6)), ["travel_time"])
        XCTAssertEqual(target.changedFields(in: try snap(3600), restoring: try snap(1800)), ["travel_time"])
        XCTAssertEqual(target.changedFields(in: try snap(1800), restoring: try snap(1800)), [])
        XCTAssertEqual(target.changedFields(in: try snap(3600), restoring: nil), [])
        // keep_later_edits: read before, unread after the update — its group is restored.
        XCTAssertEqual(UndoKeepLaterEdits.changedByUpdate(old: try snap(1800), saved: target), ["travel_time"])
        XCTAssertEqual(UndoKeepLaterEdits.changedByUpdate(old: target, saved: target), [])
        // Review round 3: nothing read before the update is nothing to restore.
        XCTAssertEqual(UndoKeepLaterEdits.changedByUpdate(old: target, saved: try snap(2700)), [])
        // An update whose travel time did not read back: a later value that is not the restore target overlaps.
        let old = try snap(1800)
        XCTAssertEqual(UndoKeepLaterEdits.withUnseenTravelTime([], changedByUpdate: ["travel_time"], saved: target, old: old, current: 3600), ["travel_time"])
        XCTAssertEqual(UndoKeepLaterEdits.withUnseenTravelTime([], changedByUpdate: ["travel_time"], saved: target, old: old, current: nil), ["travel_time"])
        XCTAssertEqual(UndoKeepLaterEdits.withUnseenTravelTime([], changedByUpdate: ["travel_time"], saved: target, old: old, current: 1800), [])
        // Review round 4: equal to the whole second is not enough.
        XCTAssertEqual(UndoKeepLaterEdits.withUnseenTravelTime([], changedByUpdate: ["travel_time"], saved: target, old: try snap(29.6), current: 30.4), ["travel_time"])
        XCTAssertEqual(UndoKeepLaterEdits.withUnseenTravelTime([], changedByUpdate: ["travel_time"], saved: try snap(2700), old: old, current: 3600), [])
    }

    func testUndoComparesToTheWholeSecondAndUnknownIsNoChange() {
        XCTAssertTrue(EventTravelTime.same(1800, 1800.0004))
        XCTAssertFalse(EventTravelTime.same(1800, 2700))
        XCTAssertFalse(EventTravelTime.same(0, 1800))
        XCTAssertTrue(EventTravelTime.same(nil, 1800))
        XCTAssertTrue(EventTravelTime.same(1800, nil))
    }

    /// The key on this Mac's EventKit, in memory: written, read back, kept by the undo snapshot
    /// and written back by its `apply`. Skipped where the key is missing (TRAVEL_TIME_UNSUPPORTED).
    // spec-example: event-travel-time / the snapshot writes 30 minutes back
    func testTheKeyRoundTripsInMemoryAndTheSnapshotRestoresIt() throws {
        let event = EKEvent(eventStore: SharedTestStore.store)
        event.title = "Visit"
        event.startDate = Date(timeIntervalSince1970: 1_810_000_000)
        event.endDate = event.startDate.addingTimeInterval(3600)
        guard EventTravelTime.canWrite(event) else { throw XCTSkip("this EventKit has no travelTime key") }
        XCTAssertTrue(EventTravelTime.write(1800, to: event))
        XCTAssertEqual(EventTravelTime.seconds(of: event), 1800)
        let snapshot = EventSnapshot(from: event)
        XCTAssertEqual(snapshot.travelTime, 1800)
        XCTAssertTrue(EventTravelTime.write(0, to: event))
        XCTAssertEqual(EventTravelTime.seconds(of: event), 0)
        let calendar = EKCalendar(for: .event, eventStore: SharedTestStore.store)
        snapshot.apply(to: event, calendar: calendar)
        XCTAssertEqual(EventTravelTime.seconds(of: event), 1800)
    }

    /// Review round 1: an occurrence edited on its own only in travel time is edited, for the
    /// create-undo of its series and for #416's carried values.
    func testAnOccurrenceEditedOnlyInTravelTimeDiffersFromItsSeries() throws {
        func event(_ seconds: Double) throws -> EventSnapshot {
            let event = EKEvent(eventStore: SharedTestStore.store)
            event.title = "Weekly"
            event.startDate = Date(timeIntervalSince1970: 1_810_000_000)
            event.endDate = event.startDate.addingTimeInterval(3600)
            guard EventTravelTime.canWrite(event) else { throw XCTSkip("this EventKit has no travelTime key") }
            XCTAssertTrue(EventTravelTime.write(seconds, to: event))
            return EventSnapshot(from: event)
        }
        let series = try event(1200), same = try event(1200), other = try event(2700)
        let slot = series.startDate
        XCTAssertFalse(UndoPostState.differsFromSeries(.init(slot: slot, event: same), series: .init(slot: slot, event: series)))
        XCTAssertTrue(UndoPostState.differsFromSeries(.init(slot: slot, event: other), series: .init(slot: slot, event: series)))
        XCTAssertFalse(UndoPostState.ownValues(one: same, slot: slot, firstStart: slot, series: series).other)
        XCTAssertTrue(UndoPostState.ownValues(one: other, slot: slot, firstStart: slot, series: series).other)
    }

    func testACopyThatLostTheTravelTimeSaysSo() {
        XCTAssertEqual(EventKitManager.lostFields(hasCoordinates: false, sourceAvailability: .notSupported, copyAvailability: .notSupported,
                                                  sourceTravelTime: 1800, copyTravelTime: nil), ["travel_time"])
        XCTAssertEqual(EventKitManager.lostFields(hasCoordinates: false, sourceAvailability: .notSupported, copyAvailability: .notSupported,
                                                  sourceTravelTime: 1800, copyTravelTime: 1800), [])
        XCTAssertEqual(EventKitManager.lostFields(hasCoordinates: false, sourceAvailability: .notSupported, copyAvailability: .notSupported,
                                                  sourceTravelTime: 1800, copyTravelTime: 1800.0003), [])
        XCTAssertEqual(EventKitManager.lostFields(hasCoordinates: false, sourceAvailability: .notSupported, copyAvailability: .notSupported,
                                                  sourceTravelTime: 30.4, copyTravelTime: 29.6), ["travel_time"])
        XCTAssertEqual(EventKitManager.lostFields(hasCoordinates: false, sourceAvailability: .notSupported, copyAvailability: .notSupported,
                                                  sourceTravelTime: 0, copyTravelTime: nil), [])
    }
}
