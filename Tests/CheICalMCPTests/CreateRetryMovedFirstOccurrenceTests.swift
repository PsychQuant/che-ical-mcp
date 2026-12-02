import XCTest
@testable import CheICalMCP

/// #585: a recurring `create_event` retry whose series' first occurrence was moved on its own off the
/// requested start. Pure: the decision, the second slot it reads at, the first-slot proof it reuses
/// (`DeletedOccurrenceCheck.firstSlot`) on the moved shapes, and the refusal's text.
final class CreateRetryMovedFirstOccurrenceTests: XCTestCase {
    private let taipei = TimeZone(identifier: "Asia/Taipei")!
    /// 2026-12-07 10:00 +08:00 (a Monday).
    private let requested = Date(timeIntervalSinceReferenceDate: 818_301_600)
    private let week: TimeInterval = 7 * 86_400
    private let title = "#585 weekly"
    private struct Raised: Error {}

    private var request: ExclusionRetryTarget.Request {
        ExclusionRetryTarget.Request(title: title, start: requested, host: taipei)
    }
    private func candidate(_ id: String, detached: Bool = false, rules: Bool = true, allDay: Bool = false) -> CreateRetryIdentity.Candidate {
        CreateRetryIdentity.Candidate(match: ExclusionRetryTarget.Match(identifier: id, isDetached: detached, hasRecurrenceRules: rules,
                                                                        timeZone: nil, start: requested.addingTimeInterval(week)),
                                      isAllDay: allDay)
    }
    private func read(title: String? = "#585 weekly", rules: Bool = true, allDay: Bool = false,
                      shown: Date?? = .none, calendar: String? = "C") -> CreateRetryIdentity.SeriesRead {
        CreateRetryIdentity.SeriesRead(calendarIdentifier: calendar, hasRecurrenceRules: rules, title: title, isAllDay: allDay,
                                       shownStart: shown ?? requested.addingTimeInterval(29 * 3_600))
    }
    private func find(_ candidates: [CreateRetryIdentity.Candidate], allDay: Bool = false,
                      series: @escaping (String) throws -> CreateRetryIdentity.SeriesRead?,
                      firstSlot: @escaping (String) throws -> Date?) -> CreateRetryIdentity.MovedFirst? {
        CreateRetryIdentity.movedFirstOccurrence(candidates: candidates, isAllDay: allDay, request: request, calendarIdentifier: "C",
                                                 series: series, firstSlot: firstSlot)
    }

    // MARK: - The decision

    // spec-example: create-retry-edited-first-occurrence / moved first occurrence
    /// The second slot lists an occurrence of `S` (the bare identifier, with rules); `S` reads with rules,
    /// the requested title and kind, shows its first occurrence at the moved time, and its first slot is
    /// proven at the requested start.
    func testASeriesWhoseFirstOccurrenceWasMovedIsFound() {
        XCTAssertEqual(find([candidate("S")], series: { _ in self.read() }, firstSlot: { _ in self.requested }),
                       CreateRetryIdentity.MovedFirst(seriesID: "S"))
    }

    /// An occurrence at the second slot edited on its own (`S/RID=` and digits) names its series too.
    func testAnEditedOccurrenceAtTheSecondSlotNamesItsSeries() {
        var asked: [String] = []
        let found = find([candidate("S/RID=\(818_301_600 + 604_800)", detached: true, rules: false)],
                         series: { id in asked.append(id); return self.read() }, firstSlot: { _ in self.requested })
        XCTAssertEqual(found, CreateRetryIdentity.MovedFirst(seriesID: "S"))
        XCTAssertEqual(asked, ["S"])
    }

    /// Every unproven step keeps `main`'s answer (nil: the event is created): no series object, an object in
    /// another calendar or in none (`testAnotherCalendarIsNotTakenAndNotListed`), an object without rules, another title, no title, another kind, a shown start still at the requested start or
    /// none, no proven first slot (a detached object, no `/RID=` read, nothing listed at its start), a
    /// proven first slot elsewhere, a raise in either read.
    func testEveryUnprovenStepKeepsMainsAnswer() {
        let moved = { (_: String) -> Date? in self.requested }
        let cases: [(String, (String) throws -> CreateRetryIdentity.SeriesRead?, (String) throws -> Date?)] = [
            ("no object", { _ in nil }, moved),
            ("no rules", { _ in self.read(rules: false) }, moved),
            ("another title", { _ in self.read(title: "Other") }, moved),
            ("title unknown", { _ in self.read(title: nil) }, moved),
            ("all-day series", { _ in self.read(allDay: true) }, moved),
            ("not moved", { _ in self.read(shown: .some(self.requested)) }, moved),
            ("no shown start", { _ in self.read(shown: .some(nil)) }, moved),
            ("first slot not proven", { _ in self.read() }, { _ in nil }),
            ("first slot elsewhere", { _ in self.read() }, { _ in self.requested.addingTimeInterval(-self.week) }),
            ("series read raised", { _ in throw Raised() }, moved),
            ("first slot read raised", { _ in self.read() }, { _ in throw Raised() }),
        ]
        for (name, series, firstSlot) in cases {
            XCTAssertNil(find([candidate("S")], series: series, firstSlot: firstSlot), name)
        }
    }

    /// PR #611 verify round 2: a series object in another calendar than the request's, or in none, is
    /// not taken, and its proof (a listing of its calendar) never runs, so nothing outside the
    /// request's calendar is listed.
    func testAnotherCalendarIsNotTakenAndNotListed() {
        for (name, calendar) in [("another calendar", "D"), ("no calendar", nil) as (String, String?)] {
            var proofs: [String] = []
            let found = find([candidate("S")], series: { _ in self.read(calendar: calendar) },
                             firstSlot: { id in proofs.append(id); return self.requested })
            XCTAssertNil(found, name)
            XCTAssertEqual(proofs, [], name)
        }
    }

    /// Nothing is read for a window event of another kind, or for one that is neither an occurrence of a
    /// series (rules, or `/RID=`) nor anything else that names one.
    func testOtherEventsAreNotRead() {
        var asked = 0
        let series: (String) throws -> CreateRetryIdentity.SeriesRead? = { _ in asked += 1; return self.read() }
        XCTAssertNil(find([candidate("S", allDay: true)], series: series, firstSlot: { _ in self.requested }))
        XCTAssertNil(find([candidate("ONE", rules: false)], series: series, firstSlot: { _ in self.requested }))
        XCTAssertNil(find([], series: series, firstSlot: { _ in self.requested }))
        XCTAssertEqual(asked, 0)
    }

    /// The first-slot proof (a series listing) runs only once the cheap read passed, and once per series.
    func testTheProofRunsOnlyAfterTheCheapReadAndOncePerSeries() {
        var proofs: [String] = []
        let found = find([candidate("A"), candidate("B"), candidate("B/RID=1", detached: true, rules: false)],
                         series: { id in id == "A" ? self.read(title: "Other") : self.read() },
                         firstSlot: { id in proofs.append(id); return id == "B" ? self.requested.addingTimeInterval(60) : nil })
        XCTAssertNil(found)
        XCTAssertEqual(proofs, ["B"])
    }

    /// An all-day request takes an all-day series, read with all-day candidates.
    func testAnAllDayRequestTakesAnAllDaySeries() {
        let found = find([candidate("S", allDay: true)], allDay: true,
                         series: { _ in self.read(allDay: true, shown: .some(self.requested.addingTimeInterval(2 * 86_400))) },
                         firstSlot: { _ in self.requested })
        XCTAssertEqual(found, CreateRetryIdentity.MovedFirst(seriesID: "S"))
        XCTAssertNil(find([candidate("S", allDay: true)], allDay: true, series: { _ in self.read() }, firstSlot: { _ in self.requested }))
    }

    // MARK: - The second slot

    private func rule(_ frequency: RecurrenceRuleInput.Frequency, interval: Int = 1, count: Int? = 6, end: Date? = nil,
                      days: [Int]? = nil, monthDays: [Int]? = nil) -> RecurrenceRuleInput {
        RecurrenceRuleInput(frequency: frequency, interval: interval, endDate: end, occurrenceCount: count,
                            daysOfWeek: days, daysOfMonth: monthDays, excludedOccurrenceDates: nil)
    }

    /// The request's rule from its own start, in the request's zone.
    func testTheSecondSlotOfTheRequestsRule() {
        func second(_ r: RecurrenceRuleInput) -> Date? { CreateRetryIdentity.secondSlot(of: r, start: requested, zone: taipei) }
        XCTAssertEqual(second(rule(.weekly)), requested.addingTimeInterval(week))
        XCTAssertEqual(second(rule(.daily, interval: 2)), requested.addingTimeInterval(2 * 86_400))
        XCTAssertEqual(second(rule(.weekly, days: [2, 4])), requested.addingTimeInterval(2 * 86_400)) // Monday, Wednesday
        XCTAssertEqual(second(rule(.monthly)), Date(timeIntervalSinceReferenceDate: 818_301_600 + 31 * 86_400))
        XCTAssertEqual(second(rule(.yearly)), Date(timeIntervalSinceReferenceDate: 818_301_600 + 365 * 86_400))
        // The rule's end does not stop the read: a series that ended has no occurrence there anyway.
        XCTAssertEqual(second(rule(.weekly, count: nil, end: requested.addingTimeInterval(86_400))), requested.addingTimeInterval(week))
    }

    /// A rule the expander does not follow gives no slot (no read, `main`'s answer); so does a second slot
    /// beyond the read's four-year bound.
    func testNoSlotForARuleNotFollowedOrTooFar() {
        func second(_ r: RecurrenceRuleInput) -> Date? { CreateRetryIdentity.secondSlot(of: r, start: requested, zone: taipei) }
        XCTAssertNil(second(rule(.monthly, monthDays: [31])))
        XCTAssertNil(second(rule(.weekly, interval: 2, days: [2, 4])))
        XCTAssertNil(second(rule(.weekly, days: [3])))   // the start is not on the rule's day
        XCTAssertNil(second(rule(.yearly, interval: 5)))
    }

    /// Across a daylight-saving change the wall-clock time keeps in the request's zone.
    func testTheSecondSlotKeepsTheWallClockAcrossADaylightSavingChange() {
        let la = TimeZone(identifier: "America/Los_Angeles")!
        let start = ISO8601DateFormatter().date(from: "2027-03-08T10:00:00-08:00")!
        XCTAssertEqual(CreateRetryIdentity.secondSlot(of: rule(.weekly), start: start, zone: la),
                       ISO8601DateFormatter().date(from: "2027-03-15T10:00:00-07:00")!)
    }

    // MARK: - The first-slot proof on the moved shapes (`DeletedOccurrenceCheck.firstSlot`, reused unchanged)

    /// The series object shows its first occurrence at the moved time; exactly one occurrence lists there,
    /// whose `/RID=` slot is the requested start. Proven whether the object's `occurrenceDate` reads the
    /// moved time (a long-lived store, 2026-10-10) or the original slot. A detached object, no `/RID=`, or
    /// nothing listed at its start (a deleted first occurrence) proves nothing at the requested start.
    func testTheProofOnTheMovedShapes() {
        let shown = requested.addingTimeInterval(29 * 3_600)
        func slot(occurrence: Date?, matches: Int = 1, rid: Date? = nil, detached: Bool = false) -> Date? {
            DeletedOccurrenceCheck.firstSlot(occurrenceDate: occurrence, startDate: shown, startMatches: matches,
                                             startRIDSlot: rid, earliestListedSlot: rid, viaStandIn: false, isDetached: detached)
        }
        XCTAssertEqual(slot(occurrence: shown, rid: requested), requested)
        XCTAssertEqual(slot(occurrence: requested, rid: requested), requested)
        XCTAssertNil(slot(occurrence: shown, rid: requested, detached: true))
        XCTAssertNil(slot(occurrence: shown, matches: 0, rid: requested))
        XCTAssertEqual(slot(occurrence: shown), shown)   // no /RID= read: the shown time, which is not the requested start
    }

    // MARK: - The refusal

    /// The text names the series only after the echo check, says nothing was written, and carries no
    /// `<`, `>` or `&` (#166).
    func testTheMovedText() {
        let text = CreateRetryIdentity.movedReason(seriesID: "6F2A:9B1C")
        XCTAssertEqual(text, "An existing series (event ID 6F2A:9B1C) has this title and its first occurrence at this start, and that first occurrence was moved on its own to another time (list_events shows it under its own id), so this server cannot tell whether this request is a retry of that series. Nothing was created or modified; if it is a new series, change its title or start, or create it in Calendar.")
        for hidden in ["S <b>", "S/RID=1", "", String(repeating: "A", count: 201)] {
            let other = CreateRetryIdentity.movedReason(seriesID: hidden)
            XCTAssertTrue(other.hasPrefix("An existing series (list_events shows it) has this title"), other)
            XCTAssertFalse(other.contains("<") || other.contains(">") || other.contains("&"))
        }
        XCTAssertEqual(EventKitError.createRetryMovedFirstOccurrence(seriesId: "6F2A:9B1C").errorDescription, text)
    }
}
