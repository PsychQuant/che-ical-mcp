import EventKit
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
        let ask = "DetachedOccurrenceSpan.addressesOneOccurrence(identifier: identifier, isDetached: masterEvent.isDetached)"
        // Each call whole, up to its closing parenthesis.
        for call in ["let ownOccurrenceID = \(ask) let onOccurrence = event !== masterEvent || ownOccurrenceID",
                     "Self.refusesOccurrenceEditAcrossAccounts( onOccurrence: onOccurrence, span: span, crossesAccounts: crossesAccounts)",
                     "Self.refusesCalendarOnOccurrence( onOccurrence: onOccurrence, span: span, applyToAll: applyToAll, changesCalendar: changesCalendar)",
                     "Self.refusesRecurrenceChangeOnOccurrence( onOccurrence: onOccurrence, span: span, changesRecurrence: clearRecurrence || recurrenceRule != nil)",
                     "Self.recurrenceChangeAddress(identifier: identifier, ownOccurrence: ownOccurrenceID, viaStandIn: resolved.viaStandIn)",
                     "Self.refusesAllDayOnTimedOccurrence( onOccurrence: onOccurrence, span: span, applyToAll: applyToAll, storedAllDay: event.isAllDay, resultAllDay: datePlan.isAllDay)",
                     "kind: RecurringUpdateKind.of(hadRules: hadRules, hasRulesAfter: clearRecurrence ? false : (recurrenceRule != nil || hadRules), onOccurrence: onOccurrence, span: span)",
                     "let recurringKind = RecurringUpdateKind.of( hadRules: hadRules, hasRulesAfter: clearRecurrence ? false : (recurrenceRule != nil || hadRules), onOccurrence: event !== masterEvent || \(ask), span: span)"] {
            XCTAssertEqual(count(call, in: update), 1, call)
        }
        XCTAssertEqual(count("onOccurrence:", in: update), 6)
        // The last one stands after the save: the calendar's report is read again there.
        let save = try XCTUnwrap(update.range(of: "try eventStore.save(event, span: span)")).upperBound
        XCTAssertEqual(count("let recurringKind = RecurringUpdateKind.of(", in: String(update[save...])), 1)
        let guarded = SourceScan.collapsingWhitespace(SourcePins.code(try SourcePins.source("EventKit/EventKitManager+UndoGuard.swift")))
        XCTAssertEqual(count("recurringTargetRefusal(hasRecurrenceRules: event.hasRecurrenceRules, isDetached: DetachedOccurrenceSpan.addressesOneOccurrence(identifier: expected.itemID, isDetached: event.isDetached))", in: guarded), 1)
        let deletes = SourceScan.collapsingWhitespace(SourcePins.code(try SourcePins.source("EventKit/DeleteUndo.swift")))
        XCTAssertEqual(count("isDetached = DetachedOccurrenceSpan.addressesOneOccurrence(identifier: id, isDetached: series.isDetached)", in: deletes), 1)
        XCTAssertEqual(count("let isOccurrence = DetachedOccurrenceSpan.addressesOneOccurrence(identifier: id, isDetached: event.isDetached) return !event.hasRecurrenceRules && isOccurrence ? snapshot.withOccurrenceOrigin(OccurrenceOrigin.of(event)) : snapshot", in: deletes), 1)
        // Every delete gives the records the identifier its event was found by.
        let manager = SourceScan.collapsingWhitespace(SourcePins.code(try SourcePins.source("EventKit/EventKitManager.swift")))
        for (call, times) in [("DeletedEventSnapshots(series: masterEvent, id: identifier, removed:", 2), ("DeletedEventSnapshots(series: masterEvent, id: item.identifier, removed:", 2),
                              ("DeletedEventSnapshots(series: occurrence, id: first.id, removed:", 1), ("DeletedEventSnapshots(", 5),
                              ("recordingSeriesDelete(of: event, id: identifier, capture:", 1), ("recordingSeriesDelete(of: event, id: id, capture:", 1), ("recordingSeriesDelete(", 2)] {
            XCTAssertEqual(count(call, in: manager), times, call)
        }
    }

    // spec-example: edited-occurrence-addressing / the delete record asks with the identifier the caller gave
    func testTheDeleteRecordsAskWithTheIdentifierTheEventWasFoundBy() {
        let event = EKEvent(eventStore: SharedTestStore.store)
        event.title = "Standup"; event.startDate = Date(timeIntervalSince1970: 1_800_000_000); event.endDate = event.startDate.addingTimeInterval(3600)
        event.calendar = EKCalendar(for: .event, eventStore: SharedTestStore.store)
        // The object reads back neither a `/RID=` nor the detached flag.
        XCTAssertFalse(event.isDetached)
        for (id, occurrence) in [("S/RID=1000", true), ("S", false)] {
            let one = DeletedEventSnapshots(series: event, id: id, removed: event)
            XCTAssertEqual(one.isDetached, occurrence, id)
            XCTAssertEqual(one.kind(span: .thisEvent, seriesResolves: { false }), occurrence ? .occurrence : .wholeEvent, id)
        }
    }

    // spec-example: edited-occurrence-addressing / the refusal of a rule change names the address that was used
    func testTheRefusalOfARuleChangeNamesTheAddressThatWasUsed() {
        for detached in [true, false] {
            let own = DetachedOccurrenceSpan.addressesOneOccurrence(identifier: "S/RID=1000", isDetached: detached)
            guard case .occurrenceOwnId(let series) = EventKitManager.recurrenceChangeAddress(identifier: "S/RID=1000", ownOccurrence: own, viaStandIn: false) else { return XCTFail("\(detached)") }
            XCTAssertEqual(series, "S")
        }
        guard case .seriesId = EventKitManager.recurrenceChangeAddress(identifier: "S", ownOccurrence: false, viaStandIn: false) else { return XCTFail("the series' identifier") }
    }
}
