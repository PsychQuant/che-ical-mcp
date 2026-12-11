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
    }

    /// The key on this Mac's EventKit, in memory: written, read back, kept by the undo snapshot
    /// and written back by its `apply`. Skipped where the key is missing (TRAVEL_TIME_UNSUPPORTED).
    // spec-example: event-travel-time / the snapshot writes 30 minutes back
    func testTheKeyRoundTripsInMemoryAndTheSnapshotRestoresIt() throws {
        let event = EKEvent(eventStore: SharedTestStore.store)
        event.title = "Visit"
        event.startDate = Date(timeIntervalSince1970: 1_810_000_000)
        event.endDate = event.startDate.addingTimeInterval(3600)
        guard EventTravelTime.isAvailable(on: event) else { throw XCTSkip("this EventKit has no travelTime key") }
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

    func testACopyThatLostTheTravelTimeSaysSo() {
        XCTAssertEqual(EventKitManager.lostFields(hasCoordinates: false, sourceAvailability: .notSupported, copyAvailability: .notSupported,
                                                  sourceTravelTime: 1800, copyTravelTime: nil), ["travel_time"])
        XCTAssertEqual(EventKitManager.lostFields(hasCoordinates: false, sourceAvailability: .notSupported, copyAvailability: .notSupported,
                                                  sourceTravelTime: 1800, copyTravelTime: 1800), [])
        XCTAssertEqual(EventKitManager.lostFields(hasCoordinates: false, sourceAvailability: .notSupported, copyAvailability: .notSupported,
                                                  sourceTravelTime: 0, copyTravelTime: nil), [])
    }
}
