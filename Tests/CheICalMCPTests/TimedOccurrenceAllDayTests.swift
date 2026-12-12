import EventKit
import XCTest
@testable import CheICalMCP

/// #564: one timed occurrence of a series made all-day on its own (span this) was stored on other days
/// than the ones asked for (iCloud: asked for 2026-12-30, saved over 2026-12-29 and 2026-12-30, answered
/// `updated`). The cause is not separated, so `update_event` refuses that shape and writes nothing.
final class TimedOccurrenceAllDayTests: XCTestCase {
    private func refuses(onOccurrence: Bool = true, span: EKSpan = .thisEvent, applyToAll: Bool = false,
                         storedAllDay: Bool = false, resultAllDay: Bool = true) -> Bool {
        EventKitManager.refusesAllDayOnTimedOccurrence(onOccurrence: onOccurrence, span: span, applyToAll: applyToAll,
                                                       storedAllDay: storedAllDay, resultAllDay: resultAllDay)
    }

    /// The measured shape: the series' identifier with occurrence_date, span this, `all_day: true` on a
    /// timed occurrence. The same with only `all_day: true` (no dates) plans an all-day result as well.
    func testATimedOccurrenceMadeAllDayOnItsOwnIsRefused() {
        XCTAssertTrue(refuses())
    }

    /// Each condition on its own lifts the refusal.
    func testEachConditionIsNeeded() {
        XCTAssertFalse(refuses(onOccurrence: false), "a one-off timed event made all-day (#364 T1/T2, #374)")
        XCTAssertFalse(refuses(span: .futureEvents), "span future is not this check")
        XCTAssertFalse(refuses(applyToAll: true), "span all saves the series")
        XCTAssertFalse(refuses(storedAllDay: true), "an all-day occurrence moved with all_day: true (the issue's control, #543 steps 1-2)")
        XCTAssertFalse(refuses(resultAllDay: false), "a timed occurrence that stays timed")
    }

    /// The shapes measured to pass are not refused.
    // spec-example: timed-occurrence-all-day / shapes
    func testTheShapesMeasuredToPassAreNotRefused() {
        // #428 (h): all_day: true through the first occurrence's own id with span all (span future plus applyToAll).
        XCTAssertFalse(refuses(onOccurrence: true, span: .futureEvents, applyToAll: true, storedAllDay: false, resultAllDay: true))
        // #364 T1/T2: a timed one-off event turned all-day in the same call.
        XCTAssertFalse(refuses(onOccurrence: false, span: .thisEvent, applyToAll: false, storedAllDay: false, resultAllDay: true))
        // The issue's control and #543 steps 1-2: an occurrence of an all-day series moved with all_day: true.
        XCTAssertFalse(refuses(onOccurrence: true, span: .thisEvent, applyToAll: false, storedAllDay: true, resultAllDay: true))
        // #570's direction (all-day occurrence made timed) is not this check.
        XCTAssertFalse(refuses(onOccurrence: true, span: .thisEvent, applyToAll: false, storedAllDay: true, resultAllDay: false))
    }

    /// The text says what was measured, that nothing was written, and points to no route that was not measured.
    func testTheReasonSaysWhatWasMeasuredAndNamesNoOtherRoute() {
        let reason = EventKitManager.timedOccurrenceAllDayReason
        for phrase in ["one occurrence of a recurring event all-day on its own", "#564",
                       "saved over 2026-12-29 and 2026-12-30", "the answer was updated",
                       "The cause is not known yet", "Nothing was written."] {
            XCTAssertTrue(reason.contains(phrase), phrase)
        }
        for route in ["clear_timezone", "span 'all'", "span \"all\"", "span 'future'", "Calendar app", "move_events_batch", "copy_event"] {
            XCTAssertFalse(reason.contains(route), route)
        }
    }
}
