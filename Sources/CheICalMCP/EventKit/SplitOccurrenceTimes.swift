import EventKit
import Foundation

/// #570: the times of one occurrence of an all-day series that is made timed on its own (span this).
///
/// EventKit splits the occurrence off and makes it timed in one save, and stored it later than asked
/// by the process zone's offset from UTC: 10:00 in Asia/Taipei came back as 18:00 (device, iCloud and
/// an Exchange account, 2026-12-27; no shift in a UTC process). An occurrence that is already split
/// off, a one-off event, and a second write of the same times were stored right on iCloud. So the
/// occurrence is read after the save and, where its times are not the ones asked for, written once
/// more. The Exchange account refused that second write (EKErrorDomain 69), which the caller is told.
enum SplitOccurrenceTimes {
    typealias Times = (start: Date, end: Date)

    /// The times to look for after the save, or nil when the save is not of that kind.
    static func wanted(onOccurrence: Bool, span: EKSpan, applyToAll: Bool, wasDetached: Bool, wasAllDay: Bool,
                       start: Date, end: Date, isAllDay: Bool) -> Times? {
        onOccurrence && span == .thisEvent && !applyToAll && !wasDetached && wasAllDay && !isAllDay ? (start, end) : nil
    }

    /// Whether an event that was read is an occurrence of its own (not the whole series) and timed.
    static func isTimedOccurrence(isDetached: Bool, isAllDay: Bool) -> Bool { isDetached && !isAllDay }

    /// Reads the occurrence again after the save, by the identifier `saved` has then, writes `wanted`
    /// where it shows other times, and reads it once more by the identifier the written object has then.
    /// Does nothing without `wanted`. `confirmed` is the occurrence that was read with the times asked
    /// for. `failure` is set when nothing is read under that identifier, what is read is not a
    /// timed occurrence of its own (the whole series must not be given these times, and one that is
    /// all-day still was not converted), the write fails, or the times are still others.
    static func lookAgain<Event>(at saved: Event, wanted: Times?, identifier: (Event) -> String?, reread: (String) throws -> Event?,
                                 isTimedOccurrence: (Event) -> Bool, times: (Event) -> Times,
                                 write: (Event, Times) throws -> Void) -> (confirmed: Event?, failure: Error?) {
        guard let wanted else { return (nil, nil) }
        func own(_ previous: Event) throws -> Event {
            guard let id = identifier(previous), let found = try reread(id), identifier(found) == id, isTimedOccurrence(found)
            else { throw EventKitError.occurrenceTimesNotSettled }
            return found
        }
        func isSettled(_ event: Event) -> Bool { times(event).start == wanted.start && times(event).end == wanted.end }
        do {
            let first = try own(saved)
            if isSettled(first) { return (first, nil) }
            try write(first, wanted)
            let second = try own(first)
            return isSettled(second) ? (second, nil) : (nil, EventKitError.occurrenceTimesNotSettled)
        } catch { return (nil, EventKitError.occurrenceTimesNotSettled) }
    }
}
