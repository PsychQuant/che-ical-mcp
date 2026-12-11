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

    func testAValueTheWriteFoundUnsupportedIsNotedEvenWhenTheEventAlreadyHadIt() {
        let other = EventAvailabilityInput.responseFields(requested: "tentative", saved: "busy", skipped: false, supported: false)
        XCTAssertEqual(other["availability"] as? String, "busy")
        XCTAssertTrue((other["availability_note"] as? String)?.contains("does not support tentative") == true)
        // An event moved to a calendar without tentative reads its old tentative back: still not written.
        let kept = EventAvailabilityInput.responseFields(requested: "tentative", saved: "tentative", skipped: false, supported: false)
        XCTAssertTrue((kept["availability_note"] as? String)?.contains("does not support tentative") == true)
    }

    func testAWrittenValueThatReadsBackAsAnotherIsNotBlamedOnTheCalendar() {
        for supported: Bool? in [true, nil] {
            let fields = EventAvailabilityInput.responseFields(requested: "free", saved: "busy", skipped: false, supported: supported)
            let note = fields["availability_note"] as? String
            XCTAssertTrue(note?.contains("read back as busy") == true, "\(String(describing: supported)): \(String(describing: note))")
            XCTAssertFalse(note?.contains("does not support") == true)
        }
        XCTAssertNil(EventAvailabilityInput.responseFields(requested: "free", saved: "free", skipped: false, supported: true)["availability_note"])
    }

    func testACalendarWithoutAvailabilityIsNoted() {
        let fields = EventAvailabilityInput.responseFields(requested: "free", saved: nil, skipped: false, supported: false)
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
