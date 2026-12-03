import XCTest
@testable import CheICalMCP

/// #549: a span 'future' delete through an occurrence edited on its own, in a timed series with no
/// time zone, answered deleted and left that occurrence (measured on iCloud). Such a delete is refused
/// where the occurrence's `/RID=` reads as two instants on this Mac (the rule of #557, PR #641).
final class FloatingFollowingDeleteTests: XCTestCase {
    private let taipei = TimeZone(identifier: "Asia/Taipei")!
    private let utc = TimeZone(identifier: "UTC")!
    private let london = TimeZone(identifier: "Europe/London")!
    private let series = "ABCDEF12-3456-7890-ABCD-EF1234567890"
    /// 18:00 on 2026-12-17 written as UTC (#550's identifier, the shape #549 measured at 18:00 Thursdays).
    private var december: String { "\(series)/RID=819223200" }
    /// 18:00 on 2027-07-15 written as UTC: London is at +01:00 then.
    private var july: String { "\(series)/RID=837367200" }

    private func refusal(_ identifier: String, isDetached: Bool = true, isAllDay: Bool = false, ownZone: TimeZone? = nil,
                         eventIdentifier: String? = nil, external: String? = nil, host: TimeZone) -> String? {
        DetachedOccurrenceSpan.floatingFollowingDeleteRefusal(
            identifier: identifier, isDetached: isDetached, isAllDay: isAllDay, ownZone: ownZone,
            eventIdentifier: eventIdentifier ?? identifier, externalIdentifier: external, zone: host)
    }

    // spec-example: edited-occurrence-addressing / A span future delete whose recurrence ID reads two ways
    func testTheMeasuredShapeIsRefused() {
        XCTAssertEqual(UndoPostState.originalSlot(eventIdentifier: december, externalIdentifier: nil, occurrenceDate: nil),
                       ISO8601DateFormatter().date(from: "2026-12-17T18:00:00Z"))
        XCTAssertEqual(refusal(december, host: taipei), DetachedOccurrenceSpan.floatingFollowingDeleteReason)
        XCTAssertEqual(refusal(december, isDetached: false, host: taipei), DetachedOccurrenceSpan.floatingFollowingDeleteReason,
                       "the /RID= part alone names one occurrence")
    }

    func testWhatMainDidStaysWhereTheReadingsAgreeOrTheShapeIsAnother() {
        XCTAssertNil(refusal(december, ownZone: taipei, host: taipei), "a zone of its own: the digits are an instant (row 4)")
        XCTAssertNil(refusal(december, isAllDay: true, host: taipei), "all-day")
        XCTAssertNil(refusal(december, host: utc), "offset 0: one instant")
        XCTAssertNil(refusal(december, host: london), "London in December is at offset 0")
        XCTAssertEqual(refusal(july, host: london), DetachedOccurrenceSpan.floatingFollowingDeleteReason, "London in July is not")
        XCTAssertNil(refusal(series, isDetached: false, host: taipei), "the series' own identifier")
        XCTAssertNil(refusal(series, isDetached: true, host: taipei), "detached with no /RID= anywhere: nothing to read")
        XCTAssertNil(refusal(series, isDetached: false, eventIdentifier: december, host: taipei),
                     "neither detached nor addressed by a /RID= identifier: not one occurrence")
        XCTAssertNil(refusal("\(series)/RID=", host: taipei), "no digits")
    }

    func testTheResolvedEventsIdentifiersAreRead() {
        XCTAssertEqual(refusal(series, eventIdentifier: december, host: taipei), DetachedOccurrenceSpan.floatingFollowingDeleteReason,
                       "the digits are read from the object removed, not from the identifier the caller passed")
        XCTAssertEqual(refusal(series, eventIdentifier: series, external: december, host: taipei),
                       DetachedOccurrenceSpan.floatingFollowingDeleteReason, "the external identifier, as originalSlot reads it")
    }

    /// The text names the cause and a way that is not this call, and none of the texts that send a
    /// caller here: no loop.
    func testTheTextNamesTheCauseAndAnotherWay() {
        let text = DetachedOccurrenceSpan.floatingFollowingDeleteReason
        XCTAssertEqual(text, "This delete goes with span 'future' through an occurrence of a recurring series that was edited on its own, is timed and has no time zone of its own, and whose /RID= reads as two different times on this Mac (as an instant, or as its original wall-clock time written as UTC, #539). In that shape such a delete answered deleted while that occurrence itself stayed (#549, measured on iCloud for an occurrence edited in place and for one moved later), so it is refused. Use span 'this' on that occurrence (the id list_events shows for it), and for the later ones the id list_events shows for the next occurrence that was not edited on its own, with its occurrence_date and span 'future'. If that id is refused, this shape has no tested way yet. Nothing was deleted.")
        XCTAssertTrue(text.contains(DetachedOccurrenceSpan.laterOccurrencesRoute))
        XCTAssertTrue(text.contains(DetachedOccurrenceSpan.ifThatIdIsRefused))
        for metacharacter in ["<", ">", "&"] { XCTAssertFalse(text.contains(metacharacter)) }
        XCTAssertFalse(text.contains("To delete the whole series"), "not seriesDeleteRoute, which sends a caller here")
    }
}
