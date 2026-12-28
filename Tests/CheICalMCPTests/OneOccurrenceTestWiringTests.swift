import XCTest
@testable import CheICalMCP

/// #710: whether an event is one occurrence of a series is asked in one way, `DetachedOccurrenceSpan.addressesOneOccurrence`
/// (reported as detached, or an identifier with `/RID=`). EventKit cannot be made to hand back an occurrence with a
/// `/RID=` that is not detached, so what the test answers is run and who asks it is read in the source.
final class OneOccurrenceTestWiringTests: XCTestCase {
    private func body(_ declaration: String, _ file: String) throws -> String {
        SourceScan.collapsingWhitespace(try XCTUnwrap(SourcePins.body(of: declaration, in: SourcePins.code(try SourcePins.source(file))), declaration))
    }

    private func count(_ phrase: String, in text: String) -> Int { text.components(separatedBy: phrase).count - 1 }

    // spec-example: edited-occurrence-addressing / an identifier with a recurrence part that is not reported as detached
    func testAnIdentifierWithARecurrencePartIsAnOccurrenceWhetherOrNotItIsReportedAsDetached() {
        for (identifier, detached, expected) in [("S/RID=1000", false, true), ("S/RID=1000", true, true), ("S", true, true), ("S", false, false)] {
            let one = DetachedOccurrenceSpan.addressesOneOccurrence(identifier: identifier, isDetached: detached)
            XCTAssertEqual(one, expected, "\(identifier), \(detached)")
            XCTAssertEqual(EventKitManager.refusesAllDayOnTimedOccurrence(onOccurrence: one, span: .thisEvent, applyToAll: false,
                                                                         storedAllDay: false, resultAllDay: true), expected, identifier)
            XCTAssertEqual(RecurringUpdateKind.of(hadRules: false, hasRulesAfter: false, onOccurrence: one, span: .thisEvent),
                           expected ? .occurrence : nil, identifier)
            XCTAssertEqual(EventRemovalKind.of(hadRules: false, isDetached: one, span: .thisEvent, fromFirstOccurrence: true, seriesResolves: { false }),
                           expected ? .occurrence : .wholeEvent, identifier)
        }
    }

    // spec-example: edited-occurrence-addressing / every place that asks uses the one test
    func testEveryPlaceThatAsksUsesTheOneTest() throws {
        let update = try body("func updateEvent(", "EventKit/EventKitManager.swift")
        XCTAssertEqual(count("let onOccurrence = event !== masterEvent || ownOccurrenceID", in: update), 1)
        XCTAssertEqual(count("onOccurrence: onOccurrence", in: update), 6, "three refusals, the all-day one, and the two undo classifications")
        XCTAssertEqual(count("event !== masterEvent || masterEvent.isDetached", in: update), 0)
        let guarded = SourceScan.collapsingWhitespace(SourcePins.code(try SourcePins.source("EventKit/EventKitManager+UndoGuard.swift")))
        XCTAssertEqual(count("recurringTargetRefusal(hasRecurrenceRules: event.hasRecurrenceRules, isDetached: DetachedOccurrenceSpan.addressesOneOccurrence(identifier: expected.itemID, isDetached: event.isDetached))", in: guarded), 1)
        let deletes = SourceScan.collapsingWhitespace(SourcePins.code(try SourcePins.source("EventKit/DeleteUndo.swift")))
        XCTAssertEqual(count("hadRules = series.hasRecurrenceRules isDetached = DetachedOccurrenceSpan.addressesOneOccurrence(identifier: series.eventIdentifier ?? , isDetached: series.isDetached)", in: deletes), 1)
        XCTAssertEqual(count("let isOccurrence = DetachedOccurrenceSpan.addressesOneOccurrence(identifier: event.eventIdentifier ?? , isDetached: event.isDetached) return !event.hasRecurrenceRules && isOccurrence ? snapshot.withOccurrenceOrigin(OccurrenceOrigin.of(event)) : snapshot", in: deletes), 1)
        XCTAssertEqual(count("let ownOccurrenceID = DetachedOccurrenceSpan.addressesOneOccurrence(identifier: identifier, isDetached: masterEvent.isDetached)", in: update), 1)
    }
}
