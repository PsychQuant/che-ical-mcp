import EventKit
import Foundation

/// #566: the end EventKit lists for a timed event that runs over a change to summer time.
///
/// Measured on iCloud, 2026-12-27: an event with no recurrence rules (a one-off, or an occurrence
/// edited on its own) that starts before its zone moves the clock forward and ends later that day is
/// listed with an end that is short by the skipped time: 22:00 to 05:00 reads 22:00 to 04:00. The same
/// event looked up by its identifier has the right end, so the store holds it. Occurrences that follow
/// a rule, events that end on a later day, and the change back in autumn were listed right.
enum ListedEventEnd {
    /// The time the clock skips after `start`, when it does so at most 27 hours (the longest day) before
    /// `end` or no later than that time after it (a listed end can be short by it), or nil. Looked for
    /// from the end, as a long event can run over the change back before it.
    static func skipped(start: Date, end: Date, isAllDay: Bool, hasRules: Bool, zone: TimeZone) -> TimeInterval? {
        guard !isAllDay, !hasRules else { return nil }
        let earliest = end.addingTimeInterval(-27 * 3_600)
        return changes(after: max(start, earliest.addingTimeInterval(-1)), in: { zone.nextDaylightSavingTimeTransition(after: $0) },
                       offset: { zone.secondsFromGMT(for: $0) }).first { $0.at >= earliest && $0.at <= end.addingTimeInterval($0.skipped) }?.skipped
    }

    /// The next two changes after `date` that move the clock forward or back, those forward only. Two,
    /// as a change back can come first; no zone has three in 27 hours.
    static func changes(after date: Date, in next: (Date) -> Date?, offset: (Date) -> Int) -> [(at: Date, skipped: TimeInterval)] {
        guard let first = next(date) else { return [] }
        return ([first] + [next(first)].compactMap { $0 }).compactMap { change in
            let skipped = TimeInterval(offset(change) - offset(change.addingTimeInterval(-1)))
            return skipped > 0 ? (change, skipped) : nil
        }
    }

    /// `listed`, or the event stored under its identifier when that one has the same start and an end
    /// later by exactly the skipped time. `stored` is asked only for an event that can be affected.
    static func corrected<Event>(_ listed: Event, dates: (Event) -> (start: Date, end: Date), skipped: TimeInterval?,
                                 stored: () -> Event?) -> Event {
        guard let skipped, let own = stored() else { return listed }
        let (shown, held) = (dates(listed), dates(own))
        return held.start == shown.start && held.end == shown.end.addingTimeInterval(skipped) ? own : listed
    }

    /// `corrected` for an event of a store: `stored` looks an event up by its identifier. One that is
    /// in another calendar by now is not used, as the caller listed this calendar.
    static func corrected(_ listed: EKEvent, stored: (String) throws -> EKEvent?) -> EKEvent {
        guard let id = listed.eventIdentifier else { return listed }
        return corrected(listed, dates: { ($0.startDate, $0.endDate) },
                         skipped: skipped(start: listed.startDate, end: listed.endDate, isAllDay: listed.isAllDay,
                                          hasRules: listed.hasRecurrenceRules, zone: listed.timeZone ?? .current),
                         stored: { (try? stored(id)).flatMap { sameCalendar($0.calendar?.calendarIdentifier, listed.calendar?.calendarIdentifier) ? $0 : nil } })
    }

    /// Two identifiers that could not be read are not the same calendar.
    static func sameCalendar(_ one: String?, _ other: String?) -> Bool { one != nil && one == other }
}
