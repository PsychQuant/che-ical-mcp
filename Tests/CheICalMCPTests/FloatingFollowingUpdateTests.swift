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
        XCTAssertNil(DetachedOccurrenceSpan.floatingFollowingUpdateRefusal(
            identifier: edited, isDetached: true, isAllDay: false, ownZone: nil, eventIdentifier: edited,
            externalIdentifier: nil, hasRecurrenceRules: true, zone: taipei), "rules of its own: main's path (PR #648 verify)")
        XCTAssertNil(refusal(edited, host: utc), "offset 0")
    }

    func testTheTextNamesTheCauseAndAnotherWay() {
        let text = DetachedOccurrenceSpan.floatingFollowingUpdateReason
        XCTAssertEqual(text, "This update goes with span 'future' through an occurrence of a recurring series that was edited on its own, is timed and has no time zone of its own, and whose /RID= reads as two different times on this Mac (as an instant, or as its original wall-clock time written as UTC, #539). Through such an identifier, whose digits were the wall-clock time written as UTC, a span 'future' update moved the later occurrences of the series to another day (#550, measured on iCloud), so it is refused. Use span 'this' on that occurrence (the id list_events shows for it), and for the later ones the id list_events shows for the next occurrence that was not edited on its own, with its occurrence_date and span 'future'. That next occurrence is the first one not edited on its own whose date comes after this occurrence's original date, the date the rule gave it, not a date it was moved to: when it was moved earlier, the occurrences between its new date and its original date are not later ones. Later occurrences edited on their own have identifiers of their own, and whether that call reaches them was not measured. If that id is refused, this shape has no tested way yet. That way leaves out all_day, clear_recurrence and calendar_name, which do not stay within the later occurrences, and clear_timezone, which was not tried. Nothing was written.")
        for part in [DetachedOccurrenceSpan.laterOccurrencesRoute, DetachedOccurrenceSpan.ifThatIdIsRefused, DetachedOccurrenceSpan.laterOccurrencesLimits] {
            XCTAssertTrue(text.contains(part))
        }
        for metacharacter in ["<", ">", "&"] { XCTAssertFalse(text.contains(metacharacter)) }
    }
}
