import XCTest
@testable import CheICalMCP

/// #553: which listed occurrences `deletedOccurrenceVerdict` passes as reading two ways. It reads `EKEvent`s,
/// which no unit test can build, so these pins read the source; the decision is `DeletedOccurrenceTwoReadingsTests`.
final class DeletedOccurrenceTwoReadingsWiringTests: XCTestCase {
    private func verdictBody() throws -> String {
        let source = SourcePins.code(try SourcePins.source("EventKit/FirstRemainingOccurrence.swift"))
        let body = try XCTUnwrap(SourcePins.body(of: "func deletedOccurrenceVerdict(", in: source))
        return body.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    /// An occurrence edited on its own, with a `/RID=` slot, of a timed series with no zone, whose two
    /// readings are two instants in this Mac's zone: PR #641's helper, not a second one.
    func testTheReadingsAreTheEditedOccurrencesOfAFloatingTimedSeries() throws {
        let body = try verdictBody()
        XCTAssertTrue(body.contains("let twoReadings = series.isAllDay || series.timeZone != nil ? [] : candidates.filter { $0.isDetached && $0.slotFromRID } .map(ruleSlot).filter { UndoPostState.wallClockReading(ofRID: $0, isAllDay: false, zone: .current) != nil }"), body)
        XCTAssertTrue(body.contains("horizon: horizon, twoReadings: twoReadings)"), body)
        XCTAssertEqual(SourcePins.ranges(of: "twoReadings", in: body).count, 3)
    }

    /// The pure verdict picks the cause only inside main's off-rule branch.
    func testTheCauseIsChosenInsideTheOffRuleBranch() throws {
        let source = SourcePins.code(try SourcePins.source("EventKit/DeletedOccurrenceCheck.swift"))
        let body = try XCTUnwrap(SourcePins.body(of: "static func verdict(", in: source))
        let flat = body.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        XCTAssertEqual(SourcePins.ranges(of: ".editedSlotTwoReadings", in: body).count, 1)
        XCTAssertEqual(SourcePins.ranges(of: ".listedOffRule", in: body).count, 1)
        XCTAssertTrue(flat.contains("if observedSlots.contains(where: { $0.timeIntervalSince(firstStart) > -1 && $0 < scannedTo && !isExpected($0) }) { let readsTwoWays = InstantSet(twoReadings), uncounted = InstantSet(expected) let explained = observedSlots.allSatisfy { !($0.timeIntervalSince(firstStart) > -1 && $0 < scannedTo) || uncounted.contains($0) || readsTwoWays.contains($0) } return .unknown(explained ? .editedSlotTwoReadings : .listedOffRule) }"), body)
    }
}
