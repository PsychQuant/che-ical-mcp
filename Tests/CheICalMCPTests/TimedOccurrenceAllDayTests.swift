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

    /// Every row of the Example.
    // spec-example: timed-occurrence-all-day / shapes
    func testTheShapes() {
        // (one occurrence, span, span all, all-day before, all-day after, refused)
        let rows: [(String, Bool, EKSpan, Bool, Bool, Bool, Bool)] = [
            ("one occurrence, timed to all-day", true, .thisEvent, false, false, true, true),
            ("one occurrence, all-day stays (the issue's control, #543 steps 1-2)", true, .thisEvent, false, true, true, false),
            ("one occurrence, timed stays", true, .thisEvent, false, false, false, false),
            ("one occurrence, all-day to timed (#570's direction)", true, .thisEvent, false, true, false, false),
            ("one-off event, timed to all-day (#364 T1/T2)", false, .thisEvent, false, false, true, false),
            ("span all through the first occurrence's own id (#428 h: span future plus applyToAll)", true, .futureEvents, true, false, true, false),
            ("span future from an occurrence", true, .futureEvents, false, false, true, false),
        ]
        for (name, occurrence, span, all, before, after, refused) in rows {
            XCTAssertEqual(refuses(onOccurrence: occurrence, span: span, applyToAll: all, storedAllDay: before, resultAllDay: after), refused, name)
        }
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
