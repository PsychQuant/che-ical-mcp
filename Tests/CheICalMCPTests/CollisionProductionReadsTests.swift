import EventKit
import XCTest
@testable import CheICalMCP

/// #560 (verify r5 rows 1, 4): the production reads the collision decision depends on, executed on real in-memory `EKEvent`
/// objects through the production store source (`EventKitSeriesExceptionsStore`), not through the fake: whether any rule of
/// the series ends by count (alone, beside an open rule, by date, none), and the host zone the undo expands an all-day or
/// zoneless series in. The closures are never called by these two members.
final class CollisionProductionReadsTests: XCTestCase {
    private func store() -> EventKitSeriesExceptionsStore {
        EventKitSeriesExceptionsStore(eventStore: SharedTestStore.store,
                                      restoreCalendar: { _, _ in throw CancellationError() }, storedEvent: { _ in nil },
                                      markNeedsRefresh: {}, refreshIfNeeded: {}, noteRecreation: { _, _ in }, aliases: { _ in [] },
                                      place: { _ in nil }, recreations: { _ in [] })
    }

    private func series(_ ends: [EKRecurrenceEnd?]) -> EKEvent {
        let event = EKEvent(eventStore: SharedTestStore.store)
        event.startDate = Date(timeIntervalSince1970: 1_800_000_000)
        event.endDate = event.startDate.addingTimeInterval(3600)
        for end in ends { event.addRecurrenceRule(EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, end: end)) }
        return event
    }

    // spec-example: undo-history-discard / #560 a count read through a stand-in refuses
    func testAnyRuleEndsByCountIsReadFromEveryRule() {
        let source = store()
        XCTAssertTrue(source.anyRuleEndsByCount(of: series([EKRecurrenceEnd(occurrenceCount: 6)])))
        XCTAssertTrue(source.anyRuleEndsByCount(of: series([nil, EKRecurrenceEnd(occurrenceCount: 6)])), "a count beside an open rule")
        XCTAssertFalse(source.anyRuleEndsByCount(of: series([EKRecurrenceEnd(end: Date(timeIntervalSince1970: 1_810_000_000))])))
        XCTAssertFalse(source.anyRuleEndsByCount(of: series([nil])))
        XCTAssertFalse(source.anyRuleEndsByCount(of: series([])))
    }

    func testTheHostZoneIsTheProcessZone() {
        XCTAssertEqual(store().hostZone, TimeZone.current)
    }
}
