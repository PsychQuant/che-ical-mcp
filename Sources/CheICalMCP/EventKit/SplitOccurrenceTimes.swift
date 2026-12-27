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

    /// Reads the saved occurrence, writes `wanted` where it shows other times, and reads it again.
    /// Returns an error when the occurrence cannot be read, the write fails, or the times are still others.
    static func settle<Event>(_ wanted: Times, stored: () throws -> Event?, times: (Event) -> Times,
                              write: (Event, Times) throws -> Void) -> Error? {
        func isSettled(_ event: Event) -> Bool { times(event).start == wanted.start && times(event).end == wanted.end }
        do {
            guard let first = try stored() else { return EventKitError.occurrenceTimesNotSettled }
            if isSettled(first) { return nil }
            try write(first, wanted)
            guard let second = try stored(), isSettled(second) else { return EventKitError.occurrenceTimesNotSettled }
            return nil
        } catch { return EventKitError.occurrenceTimesNotSettled }
    }
}
