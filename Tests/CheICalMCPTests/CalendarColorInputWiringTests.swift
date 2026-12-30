import XCTest
@testable import CheICalMCP

/// #784: the manager sets a color only from the parser that refuses, before it touches the store.
final class CalendarColorInputWiringTests: XCTestCase {
    func testTheManagerReadsAColorOnlyThroughTheParserAndBeforeTheStore() throws {
        let manager = try SourcePins.source("EventKit/EventKitManager.swift")
        XCTAssertFalse(manager.contains("scanHexInt64"))
        for function in ["func createCalendar(", "func updateCalendar("] {
            let body = SourceScan.collapsingWhitespace(try XCTUnwrap(SourcePins.body(of: function, in: manager), function))
            let parse = try XCTUnwrap(body.range(of: "let cgColor = try color.map { try CalendarColorInput.parse($0).cgColor }"), function)
            let access = try XCTUnwrap(body.range(of: "try await ensure"), function)
            XCTAssertLessThan(parse.lowerBound, access.lowerBound, function)
            XCTAssertTrue(body.contains("calendar.cgColor = cgColor"), function)
        }
    }
}
