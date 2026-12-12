import XCTest

/// #657: the manager's writes of `availability`, which an in-memory EKEvent cannot run (it ignores
/// `availability`, `EventAvailabilityWrite.swift`), pinned by reading `Sources/`.
final class EventAvailabilityWiringTests: XCTestCase {
    func testCreateWritesOnlyASupportedValueAfterTheCalendarIsSet() throws {
        let manager = SourcePins.code(try SourcePins.source("EventKit/EventKitManager.swift"))
        let body = try XCTUnwrap(SourcePins.body(of: "func createEvent(", in: manager))
        let calendar = try XCTUnwrap(body.range(of: "event.calendar = calendar"))
        let check = try XCTUnwrap(body.range(of: "EventSnapshot.availabilityForCopy(source: wanted, supported: calendar.supportedEventAvailabilities)"))
        let write = try XCTUnwrap(body.range(of: "event.availability = value"))
        let save = try XCTUnwrap(body.range(of: "try eventStore.save(event, span: .thisEvent)"))
        XCTAssertLessThan(calendar.lowerBound, check.lowerBound)
        XCTAssertLessThan(check.lowerBound, write.lowerBound)
        XCTAssertLessThan(write.lowerBound, save.lowerBound)
    }

    func testUpdateWritesOnlyASupportedValueAfterTheNewCalendarAndPassesItOnThroughTheFirstOccurrence() throws {
        let manager = SourcePins.code(try SourcePins.source("EventKit/EventKitManager.swift"))
        let body = try XCTUnwrap(SourcePins.body(of: "func updateEvent(", in: manager))
        let newCalendar = try XCTUnwrap(body.range(of: "event.calendar = newCalendar"))
        let check = try XCTUnwrap(body.range(of: "EventSnapshot.availabilityToWrite(recorded: wanted, supported: target.supportedEventAvailabilities"))
        let write = try XCTUnwrap(body.range(of: "event.availability = value"))
        let save = try XCTUnwrap(body.range(of: "try eventStore.save(event, span: span)"))
        XCTAssertLessThan(newCalendar.lowerBound, check.lowerBound)
        XCTAssertLessThan(check.lowerBound, write.lowerBound)
        XCTAssertLessThan(write.lowerBound, save.lowerBound)
        // #428: the call through the first occurrence edited on its own carries the value too.
        XCTAssertTrue(body.contains("skippedMidnightEndpoint: skippedMidnightEndpoint, availability: availability,"))
    }

    func testTheSeamPassesTheValueBothWaysAndReadsItBackAfterTheSave() throws {
        let seam = SourcePins.code(try SourcePins.source("EventWriteSource.swift"))
        XCTAssertTrue(seam.contains("skippedMidnightEndpoint: request.skippedMidnightEndpoint, availability: request.availability,"))
        XCTAssertTrue(seam.contains("timezone: request.timezone, availability: request.availability,"))
        XCTAssertTrue(seam.contains("availability: EventAvailabilityInput.name(of: event.availability),"))
        // The note uses the write's own check, carried back from the manager, not one made again.
        XCTAssertTrue(seam.contains("value.availabilitySupported = saved.availabilitySupported"))
        XCTAssertTrue(seam.contains("event.availabilitySupported = result.availabilitySupported"))
        XCTAssertFalse(seam.contains("supportedEventAvailabilities"))
    }
}
