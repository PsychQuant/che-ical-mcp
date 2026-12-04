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
        XCTAssertEqual(text, "This delete goes with span 'future' through an occurrence of a recurring series that was edited on its own, is timed and has no time zone of its own, and whose /RID= reads as two different times on this Mac (as an instant, or as its original wall-clock time written as UTC, #539). In that shape such a delete answered deleted while that occurrence itself stayed (#549, measured on iCloud for an occurrence edited in place and for one moved later), so it is refused. To delete this occurrence only, use delete_event with span 'this' through its identifier; an undo brings it back as a one-off event. To delete the series, or the part of it from an occurrence on, use Calendar. Nothing was deleted.")
        // PR #648 verify r3: no route through the series' identifier, no date to work out.
        XCTAssertFalse(text.contains(DetachedOccurrenceSpan.laterOccurrencesRoute))
        XCTAssertFalse(text.contains(DetachedOccurrenceSpan.ifThatIdIsRefused))
        for metacharacter in ["<", ">", "&"] { XCTAssertFalse(text.contains(metacharacter)) }
        XCTAssertFalse(text.contains("To delete the whole series"), "not seriesDeleteRoute, which sends a caller here")
    }

    /// PR #648 verify (LOW 4): through the series' identifier with span 'all' the text names the first
    /// occurrence and the way through it; a batch row ends as the other rows do.
    func testTheSeriesRouteTextNamesTheFirstOccurrence() {
        let common = "so span 'all' through the series' identifier would delete the series with span 'future' from that occurrence; that occurrence is timed, has no time zone of its own, and its /RID= reads as two different times on this Mac (as an instant, or as its original wall-clock time written as UTC, #539). In that shape such a delete answered deleted while that occurrence itself stayed (#549, measured on iCloud for an occurrence edited in place and for one moved later), so it is refused. To delete one occurrence, use delete_event with span 'this' (through its own identifier, the id list_events shows for it, for one edited on its own; through the series' identifier with its occurrence_date for the others); an undo brings it back as a one-off event. To delete the series, use Calendar."
        XCTAssertEqual(DetachedOccurrenceSpan.floatingThroughSeriesDeleteReason(batch: false, firstDeleted: false),
                       "This series' first occurrence was edited on its own, \(common) Nothing was deleted.")
        // r2: after the first occurrence was deleted, the text names the earliest one left.
        XCTAssertEqual(DetachedOccurrenceSpan.floatingThroughSeriesDeleteReason(batch: true, firstDeleted: true),
                       "This series' first occurrence was deleted and the earliest one left was edited on its own, \(common) This row deleted nothing.")
        for deleted in [false, true] {
            for batch in [false, true] {
                let text = DetachedOccurrenceSpan.floatingThroughSeriesDeleteReason(batch: batch, firstDeleted: deleted)
                // r2: no route back through the series' identifier, which can reach this refusal again.
                XCTAssertFalse(text.contains("then the rest with span 'all'"), text)
                // r3: the tool is named, also on a batch row, which takes no occurrence_date.
                XCTAssertTrue(text.contains("use delete_event with span 'this'"), text)
                XCTAssertFalse(text.contains(DetachedOccurrenceSpan.ifThatIdIsRefused), text)
                for metacharacter in ["<", ">", "&"] { XCTAssertFalse(text.contains(metacharacter)) }
            }
        }
    }

    /// PR #648 verify (LOW 3): the #416 texts that name span 'future' through an edited occurrence
    /// say where that call is refused.
    func testTheOlderRoutesSayWhereSpanFutureIsRefused() {
        // r2: true of the call and of a batch row, whose span future is not refused yet (#647).
        // r3: the unguarded batch call is a limit, not a way to delete the whole series.
        // r4: the guard's condition, read on the occurrence, not the series' zone.
        let caveat = "(a delete with span 'future' from an edited occurrence cannot be undone). Where that occurrence is timed, has no time zone of its own and its /RID= reads as two different times on this Mac, delete_event refuses that span 'future' delete (#549), and delete_events_batch with span 'future' has no such guard yet, so do not use it there (#647); use Calendar for that series. To delete this occurrence only"
        XCTAssertTrue(DetachedOccurrenceSpan.seriesDeleteReason.contains(caveat))
        XCTAssertTrue(DetachedOccurrenceSpan.seriesDeleteBatchReason.contains(caveat))
        XCTAssertTrue(DetachedOccurrenceSpan.updateReason.contains("starts a new one with a new identifier (refused where this occurrence is timed, has no time zone of its own and its /RID= reads as two different times on this Mac, #550; use Calendar there)."))
        // r4: span 'all' through that first occurrence is the same save, not checked and not measured.
        XCTAssertTrue(DetachedOccurrenceSpan.updateReason.contains("Where that first occurrence is timed, has no time zone of its own and its /RID= reads as two different times on this Mac, span 'all' through it makes the save that #550 refuses with span 'future'; this check does not refuse it, and that was not measured, so use Calendar for that series."))
        XCTAssertFalse(DetachedOccurrenceSpan.seriesDeleteReason.contains("In a timed series with no time zone, delete_event refuses"))
    }
}
