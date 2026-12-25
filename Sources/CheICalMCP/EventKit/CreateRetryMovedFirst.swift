import EventKit
import Foundation

/// #585: a recurring `create_event` retry whose series' first occurrence was moved on its own off the
/// requested start. The title lookup and the retitled read (#578) both read only the 30-second window
/// around the requested start. Once a timed first occurrence is moved out of that window (later by more
/// than 30 seconds, or earlier by more than its length plus 30 seconds), the window holds no event of the
/// series. An all-day first occurrence moved earlier by no more days than it lasts still overlaps the
/// window, but the title lookup takes only an all-day event that starts on the requested day, and #578's
/// check that the first occurrence was edited in place needs its start to be the requested start; moved
/// earlier by more days than that, or to a later day, it leaves the window too. In each of these cases
/// neither read takes the series, so `main` creates a second series.
///
/// This read runs only after both missed, for a recurring request. It looks at the window around the
/// second slot of the request's own rule, takes the series an event there belongs to (the bare
/// identifier of an occurrence with rules, or the part before `/RID=` of one edited on its own), and
/// refuses only when all of these are shown: the series object is in the request's calendar, reads with
/// rules, the requested title and the request's kind (timed or all-day), shows its first occurrence
/// somewhere other than the requested start, and #503's first-slot proof (`DeletedOccurrenceCheck.firstSlot`
/// through `wholeSeriesBaseline`) puts its first slot at the requested start. Any step not shown, and a
/// thrown lookup failure, keeps `main`'s answer: the event is created. An Objective-C exception in the
/// series lookup (`storedEvent`) takes one of two paths: in the kind check that runs first
/// (`calendarItem(withIdentifier:)`, not wrapped) it ends the process, as for every lookup (#293); in
/// the event lookup that follows, #288 catches it and throws `eventLookupFailed`, which `try?` reads as
/// nil here, so the event is created. Not measured
/// on a device (a release gate in `.claude/rules/mcp-binary-version-testing.md`); on a store whose series
/// object reads detached, or whose moved occurrence has no `/RID=`, the proof fails and the create goes
/// on as on `main`. The object is read without a refresh, so in a long-lived process a series retitled
/// elsewhere may still read with its old title, and be refused (or missed) on it.
///
/// Rules are not compared, as in #578: a same-titled series of another rule whose first slot is the
/// requested start, whose first occurrence was moved and which has an occurrence at the request's second
/// slot is refused too (a daily series retried by a weekly request). For an all-day request the window
/// takes the all-day events that overlap it, which includes those of the day before the slot.
///
/// Not covered (`main`'s answer): a series without an occurrence at the request's second slot (another
/// rule that misses it, a second occurrence also moved or deleted), a request whose own rule reaches no
/// second slot or excludes it (a count of 1, an end before it, `excluded_occurrence_dates` holding it: this
/// read uses the bare rule's second slot, so it then finds nothing of the retried series), a rule the
/// expander does not follow, a first occurrence deleted rather than moved (nothing lists at the object's
/// start).
extension CreateRetryIdentity {
    /// What is read of the series object, without a refresh.
    struct SeriesRead: Equatable {
        /// The identifier of the object's calendar, nil when it has none.
        let calendarIdentifier: String?
        let hasRecurrenceRules: Bool
        let title: String?
        let isAllDay: Bool
        /// Where the object shows its first occurrence (`startDate`).
        let shownStart: Date?
    }

    /// A series with the requested title, kind and first slot whose first occurrence was moved.
    struct MovedFirst: Equatable { let seriesID: String }

    /// The second slot of the request's rule from its start, in `zone`, or nil when the expander does
    /// not follow the rule or the slot is four years or more after the start. The rule's end is not
    /// read: a series that ended before it has no occurrence there, so nothing is found.
    static func secondSlot(of rule: RecurrenceRuleInput, start: Date, zone: TimeZone) -> Date? {
        let calendar = Calendar.gregorian(in: zone)
        let frequency: EKRecurrenceFrequency
        switch rule.frequency {
        case .daily: frequency = .daily
        case .weekly: frequency = .weekly
        case .monthly: frequency = .monthly
        case .yearly: frequency = .yearly
        }
        let expanded = DeletedOccurrenceCheck.Rule(frequency: frequency, interval: rule.interval, daysOfWeek: rule.daysOfWeek ?? [],
                                                   daysOfMonth: rule.daysOfMonth ?? [], endDate: nil, occurrenceCount: 2, hasOtherParts: false)
        guard let until = calendar.date(byAdding: .year, value: 4, to: start),
              let slots = DeletedOccurrenceCheck.expectedSlots(of: expanded, firstStart: start, until: until, calendar: calendar),
              slots.count == 2 else { return nil }
        return slots[1]
    }

    /// The series of a candidate at the second slot whose first occurrence was moved off the requested
    /// start, or nil (`main`'s answer). Each series is read once; the proof (a listing of the series'
    /// calendar) runs only after the object read passed, which requires that calendar to be the request's
    /// (`calendarIdentifier`), so nothing outside it is listed.
    static func movedFirstOccurrence(candidates: [Candidate], isAllDay: Bool, request: ExclusionRetryTarget.Request, calendarIdentifier: String,
                                     series: (String) throws -> SeriesRead?, firstSlot: (String) throws -> Date?) -> MovedFirst? {
        var asked = Set<String>()
        for candidate in candidates where candidate.isAllDay == isAllDay {
            let match = candidate.match
            guard let id = DetachedOccurrenceSpan.seriesIdentifier(of: match.identifier)
                    ?? (match.hasRecurrenceRules && !match.isDetached ? match.identifier : nil),
                  asked.insert(id).inserted else { continue }
            guard let read = (try? series(id)) ?? nil, read.calendarIdentifier == calendarIdentifier, read.hasRecurrenceRules, read.title == request.title,
                  read.isAllDay == isAllDay, let shown = read.shownStart,
                  !UndoPostState.sameInstant(shown, request.start) else { continue }
            guard let slot = (try? firstSlot(id)) ?? nil, UndoPostState.sameInstant(slot, request.start) else { continue }
            return MovedFirst(seriesID: id)
        }
        return nil
    }

    /// The refusal for `MovedFirst`. The series' identifier is written only when it holds no `/RID=`
    /// (one that holds it is not a series' identifier) and `EditedOccurrenceAddress.echoed` would write
    /// an occurrence of it (`/RID=0`): the same characters, and the length with room for the marker.
    /// Here the identifier is read from the store, not passed by the caller, so it can form no words
    /// beyond those characters. Otherwise the text points to `list_events`. No `<`, `>` or `&` (#166).
    static func movedReason(seriesID: String) -> String {
        let marker = DetachedOccurrenceSpan.slotMarker
        let shown = seriesID.contains(marker) ? nil : EditedOccurrenceAddress.echoed(seriesID + marker + "0", seriesID: seriesID).map { _ in seriesID }
        let series = shown.map { "An existing series (event ID \($0))" } ?? "An existing series (list_events shows it)"
        return "\(series) has this title and its first occurrence at this start, and that first occurrence was moved on its own to another time (list_events shows it under its own id), so this server cannot tell whether this request is a retry of that series. Nothing was created or modified; if it is a new series, change its title or start, or create it in Calendar."
    }
}
