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
    /// The changes of a zone's clock after a date, one after the other.
    struct Clock {
        let nextChange: (Date) -> Date?
        let offset: (Date) -> Int

        init(nextChange: @escaping (Date) -> Date?, offset: @escaping (Date) -> Int) {
            self.nextChange = nextChange
            self.offset = offset
        }

        init(_ zone: TimeZone) {
            self.init(nextChange: { zone.nextDaylightSavingTimeTransition(after: $0) }, offset: { zone.secondsFromGMT(for: $0) })
        }
    }

    /// The times the clock skips after `start`, at most 27 hours (the longest day) before `end` or no
    /// later than the skipped time after it, a day at most: a listed end can be short by one of them. Looked for from
    /// the end, as a long event can run over the change back before it.
    static func skipped(start: Date, end: Date, isAllDay: Bool, hasRules: Bool, clock: Clock) -> [TimeInterval] {
        guard !isAllDay, !hasRules else { return [] }
        let earliest = end.addingTimeInterval(-27 * 3_600), latest = end.addingTimeInterval(24 * 3_600)
        var found: [TimeInterval] = []
        var from = max(start, earliest.addingTimeInterval(-1))
        while let change = clock.nextChange(from), change > from, change <= latest {
            let skipped = TimeInterval(clock.offset(change) - clock.offset(change.addingTimeInterval(-1)))
            if skipped > 0, change >= earliest, change <= end.addingTimeInterval(skipped) { found.append(skipped) }
            from = change
        }
        return found
    }

    /// `listed`, or the event stored under its identifier when that one has the same start and an end
    /// later by exactly a skipped time. `stored` is asked only for an event that can be affected.
    static func corrected<Event>(_ listed: Event, dates: (Event) -> (start: Date, end: Date), skipped: [TimeInterval],
                                 stored: () throws -> Event?) rethrows -> Event {
        guard !skipped.isEmpty, let own = try stored() else { return listed }
        let (shown, held) = (dates(listed), dates(own))
        return held.start == shown.start && skipped.contains(held.end.timeIntervalSince(shown.end)) ? own : listed
    }

    /// `corrected` for an event of a store: `stored` looks an event up by its identifier, and an error
    /// of it goes on. One that is in another calendar by now is not used, as the caller listed this one.
    static func corrected(_ listed: EKEvent, stored: (String) throws -> EKEvent?) rethrows -> EKEvent {
        // An event without an identifier is looked up under none, which finds nothing: no answer for the undo.
        let id = listed.eventIdentifier ?? ""
        return try corrected(listed, dates: { ($0.startDate, $0.endDate) },
                             skipped: skipped(start: listed.startDate, end: listed.endDate, isAllDay: listed.isAllDay,
                                              hasRules: listed.hasRecurrenceRules, clock: Clock(listed.timeZone ?? .current)),
                             stored: { try stored(id).flatMap { sameCalendar($0.calendar?.calendarIdentifier, listed.calendar?.calendarIdentifier) ? $0 : nil } })
    }

    /// The events of a read: one whose lookup fails is given as listed.
    static func correctedForReading(_ listed: EKEvent, stored: (String) throws -> EKEvent?) -> EKEvent {
        (try? corrected(listed, stored: stored)) ?? listed
    }

    /// Two identifiers that could not be read are not the same calendar.
    static func sameCalendar(_ one: String?, _ other: String?) -> Bool { one != nil && one == other }
}
