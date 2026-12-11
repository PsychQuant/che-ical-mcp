import EventKit
import MCP
import XCTest
@testable import CheICalMCP

/// #657: the `availability` argument's parsing and the response fields, as pure functions.
final class EventAvailabilityInputTests: XCTestCase {
    func testEachNameParsesAndMapsBackToItself() throws {
        for name in EventAvailabilityInput.names {
            XCTAssertEqual(try EventAvailabilityInput.parse(["availability": .string(name)]), name)
            let value = try XCTUnwrap(EventAvailabilityInput.availability(named: name))
            XCTAssertEqual(EventAvailabilityInput.name(of: value), name)
        }
        XCTAssertEqual(EventAvailabilityInput.names, ["busy", "free", "tentative", "unavailable"])
    }

    func testAbsentAndNullMeanNoValue() throws {
        XCTAssertNil(try EventAvailabilityInput.parse([:]))
        XCTAssertNil(try EventAvailabilityInput.parse(["availability": .null]))
    }

    func testAnyOtherValueIsRefused() {
        for value: Value in [.string("Free"), .string("notSupported"), .string(""), .bool(true), .int(1)] {
            XCTAssertThrowsError(try EventAvailabilityInput.parse(["availability": value]), "\(value)") { error in
                XCTAssertTrue(error.localizedDescription.contains("busy, free, tentative, unavailable"), "\(error)")
            }
        }
    }

    func testNotSupportedHasNoName() {
        XCTAssertNil(EventAvailabilityInput.name(of: .notSupported))
    }

    func testNoFieldsWithoutTheArgument() {
        XCTAssertTrue(EventAvailabilityInput.responseFields(requested: nil, saved: "busy", skipped: false).isEmpty)
    }

    func testTheValueAskedForGivesNoNote() {
        let fields = EventAvailabilityInput.responseFields(requested: "free", saved: "free", skipped: false)
        XCTAssertEqual(fields["availability"] as? String, "free")
        XCTAssertNil(fields["availability_note"])
    }

    func testAnotherValueAfterTheSaveIsNoted() {
        let fields = EventAvailabilityInput.responseFields(requested: "tentative", saved: "busy", skipped: false)
        XCTAssertEqual(fields["availability"] as? String, "busy")
        XCTAssertTrue((fields["availability_note"] as? String)?.contains("does not support tentative") == true)
    }

    func testACalendarWithoutAvailabilityIsNoted() {
        let fields = EventAvailabilityInput.responseFields(requested: "free", saved: nil, skipped: false)
        XCTAssertNil(fields["availability"])
        XCTAssertTrue((fields["availability_note"] as? String)?.contains("keeps no availability") == true)
    }

    func testASkippedDuplicateSaysNothingWasWritten() {
        let differs = EventAvailabilityInput.responseFields(requested: "free", saved: "busy", skipped: true)
        XCTAssertEqual(differs["availability"] as? String, "busy")
        XCTAssertTrue((differs["availability_note"] as? String)?.contains("wrote nothing") == true)
        XCTAssertNil(EventAvailabilityInput.responseFields(requested: "free", saved: "free", skipped: true)["availability_note"])
    }
}
