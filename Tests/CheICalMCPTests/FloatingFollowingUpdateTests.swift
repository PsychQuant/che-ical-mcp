import XCTest
@testable import CheICalMCP

/// #550: a span 'future' update through an occurrence edited on its own whose `/RID=` digits were its
/// slot's wall-clock time written as UTC moved the later occurrences of the series to another day
/// (measured on iCloud, a Mac in Asia/Taipei). The maintainer chose a refusal where the two readings of
/// those digits disagree (Decision on #550), the same condition as #549's delete.
final class FloatingFollowingUpdateTests: XCTestCase {
    private let taipei = TimeZone(identifier: "Asia/Taipei")!
    private let utc = TimeZone(identifier: "UTC")!
    private let series = "ABCDEF12-3456-7890-ABCD-EF1234567890"
    /// #550's identifier: 18:00 on 2026-12-17 written as UTC.
    private var edited: String { "\(series)/RID=819223200" }
    /// #550's moved occurrence: 18:00 on 2026-12-31 written as UTC.
    private var moved: String { "\(series)/RID=820432800" }

    private func refusal(_ identifier: String, isDetached: Bool = true, isAllDay: Bool = false, ownZone: TimeZone? = nil,
                         host: TimeZone) -> String? {
        DetachedOccurrenceSpan.floatingFollowingUpdateRefusal(
            identifier: identifier, isDetached: isDetached, isAllDay: isAllDay, ownZone: ownZone,
            eventIdentifier: identifier, externalIdentifier: nil, zone: host)
    }

    // spec-example: edited-occurrence-addressing / A span future update whose recurrence ID reads two ways
    func testTheMeasuredIdentifiersAreRefusedWhereTheirOccurrenceHasNoZone() {
        XCTAssertEqual(refusal(edited, host: taipei), DetachedOccurrenceSpan.floatingFollowingUpdateReason)
        XCTAssertEqual(refusal(moved, host: taipei), DetachedOccurrenceSpan.floatingFollowingUpdateReason)
        XCTAssertEqual(refusal(edited, isDetached: false, host: taipei), DetachedOccurrenceSpan.floatingFollowingUpdateReason,
                       "the /RID= part alone names one occurrence")
    }

    /// Where the delete's condition does not hold, the update goes ahead as on main: the two refusals
    /// read one condition.
    func testTheUpdateAndTheDeleteReadOneCondition() {
        let hosts = [taipei, utc, TimeZone(identifier: "Europe/London")!, TimeZone(identifier: "America/Los_Angeles")!]
        for host in hosts {
            for zone in [nil, taipei] {
                for allDay in [false, true] {
                    for (id, detached) in [(edited, true), (edited, false), (series, false), (series, true)] {
                        let update = refusal(id, isDetached: detached, isAllDay: allDay, ownZone: zone, host: host)
                        let delete = DetachedOccurrenceSpan.floatingFollowingDeleteRefusal(
                            identifier: id, isDetached: detached, isAllDay: allDay, ownZone: zone,
                            eventIdentifier: id, externalIdentifier: nil, zone: host)
                        XCTAssertEqual(update == nil, delete == nil, "\(host.identifier) \(String(describing: zone)) \(allDay) \(id)")
                    }
                }
            }
        }
        XCTAssertNil(refusal(edited, ownZone: taipei, host: taipei), "a zone of its own: placement would be needed (#557)")
        XCTAssertNil(refusal(edited, host: utc), "offset 0")
    }

    func testTheTextNamesTheCauseAndAnotherWay() {
        let text = DetachedOccurrenceSpan.floatingFollowingUpdateReason
        XCTAssertEqual(text, "This update goes with span 'future' through an occurrence of a recurring series that was edited on its own, is timed and has no time zone of its own, and whose /RID= reads as two different times on this Mac (as an instant, or as its original wall-clock time written as UTC, #539), so this server cannot tell from which occurrence that update would start. Through such an identifier, in a series that got its time zone after the occurrence was edited, a span 'future' update moved the later occurrences of the series to another day (#550, measured on iCloud), so it is refused. To change this occurrence only, use update_event with span 'this' through its identifier (span 'this' here takes no recurrence rule or clear_recurrence and refuses to make this timed occurrence all-day (#564), so use Calendar for those, and it refuses a calendar_name other than this occurrence's current calendar with an answer that names what to use instead). To change the series, or the part of it from an occurrence on, use Calendar. Nothing was written.")
        // #652: what span 'this' refuses on one occurrence, with no dated call in the text.
        XCTAssertFalse(text.contains("takes no recurrence rule, calendar_name or all_day"))
        for dated in ["occurrence_dates", "move_events_batch", "occurrence_date"] { XCTAssertFalse(text.contains(dated), dated) }
        // PR #648 verify r3: no route through the series' identifier.
        for part in [DetachedOccurrenceSpan.laterOccurrencesRoute, DetachedOccurrenceSpan.ifThatIdIsRefused, DetachedOccurrenceSpan.laterOccurrencesLimits] {
            XCTAssertFalse(text.contains(part))
        }
        for metacharacter in ["<", ">", "&"] { XCTAssertFalse(text.contains(metacharacter)) }
    }
}
