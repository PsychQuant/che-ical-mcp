import Foundation

/// #364 / #348: one meaning for the dates of an all-day event, whichever way it is written.
///
/// EventKit reads an all-day `endDate` differently depending on whether the event is already
/// all-day when the date is assigned (device, iCloud): on a new or still-timed event a midnight end
/// excludes that day; on an event that is already all-day it includes it. The all-day writes of
/// `create_event`, `create_events_batch` and `update_event` are therefore normalized first to (start
/// of the start day, last day at 23:59:59), the one value that reads the same in both states and the
/// one the tools return when they read the event back. Copy paths refuse the recognized
/// skipped-midnight pairs until a copy can keep their dates. Undo still writes the stored pair.
/// Preserving the intended days on restore remains open (#568).
///
/// The rule (the exclusive boundary, the iCal `DTEND` reading): an end exactly at a midnight of a
/// day later than the start day excludes that day; any other end includes its day; start = end is
/// one day. Days are taken in `calendar`'s zone (the host zone for EventKit writes, #190: all-day
/// events are floating days), so an end written with another offset is converted first.
enum AllDayRange {
    /// - Returns: the start of the first day, and the last second of the last day.
    /// - Throws: `EventKitError.invalidTimeRange` when the last day falls before the first day.
    static func normalize(start: Date, end: Date, calendar: Calendar) throws -> (start: Date, end: Date) {
        let firstDay = calendar.startOfDay(for: start)
        var lastDay = calendar.startOfDay(for: end)
        if end == lastDay, lastDay > firstDay {
            // An exact midnight after the first day is a boundary: the day before it is the last one.
            lastDay = calendar.date(byAdding: .day, value: -1, to: lastDay) ?? lastDay
        }
        guard lastDay >= firstDay else {
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withFullDate]
            formatter.timeZone = calendar.timeZone
            throw EventKitError.invalidTimeRange(message:
                "The all-day event would end on \(formatter.string(from: lastDay)), before its first day \(formatter.string(from: firstDay)). "
                + "Pass the day after the last day as end_time (an exclusive end), or the first day itself for a one-day event.")
        }
        return (firstDay, lastSecond(of: lastDay, calendar: calendar))
    }

    /// #546: recognize the measured iCloud and Google all-day shapes in the process zone.
    /// iCloud starts at the first instant of the gap day and ends one second before a later
    /// day's first instant plus the gap. Google's pair has both boundaries an hour early.
    /// The gap is counted in seconds, from 1 s (#572: a day whose local mean time ends at
    /// 23:59:59 and resumes at 00:00:12, America/Whitehorse 1900-08-20) to three hours; a day that
    /// begins at 00:00:00 has no gap. Only the one-hour shape was measured; the others carry it over.
    static func storedDays(start: Date, end: Date, eventZone: TimeZone? = nil,
                           calendar: Calendar) -> (start: Date, end: Date) {
        let raw = (start: start, end: end)
        // A pair with its own zone can be a normal all-day range there even when it looks shifted
        // in the process zone. Floating events are materialized in the process zone.
        guard matchesProcessZone(eventZone, calendar.timeZone) else { return raw }
        let start = Date(timeIntervalSinceReferenceDate: start.timeIntervalSinceReferenceDate.rounded(.down))
        let end = Date(timeIntervalSinceReferenceDate: end.timeIntervalSinceReferenceDate.rounded(.down))
        guard end > start else { return raw }

        let day = calendar.startOfDay(for: start)
        let gap = secondsAfterMidnight(day, calendar: calendar)
        if start == day, (1...10_800).contains(gap) {
            let boundary = end.addingTimeInterval(1 - TimeInterval(gap))
            if boundary > day, boundary == calendar.startOfDay(for: boundary) {
                return (day, boundary.addingTimeInterval(-1))
            }
        }

        // Google's measured start is at 23:00 before a one-hour midnight gap.
        let hour = 3600
        guard secondsAfterMidnight(start, calendar: calendar) == 23 * hour else { return raw }
        let correctedStart = start.addingTimeInterval(TimeInterval(hour))
        let correctedEnd = end.addingTimeInterval(TimeInterval(hour))
        let lastDay = calendar.startOfDay(for: correctedEnd)
        guard correctedStart == calendar.startOfDay(for: correctedStart),
              secondsAfterMidnight(correctedStart, calendar: calendar) == hour,
              correctedEnd == lastSecond(of: lastDay, calendar: calendar) else { return raw }
        return (correctedStart, correctedEnd)
    }

    /// #568: a copy writes the raw dates, so it can turn a recognized shifted pair into extra days.
    static func validateCopy(start: Date?, end: Date?, isAllDay: Bool, eventZone: TimeZone?,
                             calendar: Calendar) throws {
        guard isAllDay, let start, let end else { return }
        let dates = storedDays(start: start, end: end, eventZone: eventZone, calendar: calendar)
        guard dates.start == start, dates.end == end else {
            throw EventKitError.skippedMidnightCopyRefused
        }
    }

    private static func secondsAfterMidnight(_ date: Date, calendar: Calendar) -> Int {
        let time = calendar.dateComponents([.hour, .minute, .second], from: date)
        return (time.hour ?? 0) * 3600 + (time.minute ?? 0) * 60 + (time.second ?? 0)
    }

    private static func matchesProcessZone(_ zone: TimeZone?, _ processZone: TimeZone) -> Bool {
        guard let zone, zone != processZone else { return true }
        // Foundation compares identifiers. IANA aliases have the same complete zone data,
        // including historical and future transitions.
        let data = (zone as NSTimeZone).data
        return !data.isEmpty && data == (processZone as NSTimeZone).data
    }

    /// What `update_event` writes for the dates, decided from the state the event will be in after
    /// the update (the requested `all_day`, else the stored one), not the state before it. #364 T3:
    /// the range used to be checked with the stored flag, so turning a timed event into a one-day
    /// all-day event with start = end was refused.
    struct UpdatePlan {
        let start: Date
        let end: Date
        let isAllDay: Bool
        /// The dates to assign, or nil when the request leaves them as they are.
        let datesToWrite: (start: Date, end: Date)?
    }

    static func planUpdate(
        storedStart: Date, storedEnd: Date, storedAllDay: Bool,
        newStart: Date?, newEnd: Date?, requestedAllDay: Bool?,
        calendar: Calendar, storedZone: TimeZone? = nil, skippedMidnightEndpoint: String? = nil
    ) throws -> UpdatePlan {
        let isAllDay = requestedAllDay ?? storedAllDay
        if let skippedMidnightEndpoint,
           !isAllDay || (storedAllDay && !matchesProcessZone(storedZone, calendar.timeZone)) {
            throw FlexibleDate.invalidDate(skippedMidnightEndpoint)
        }
        // #546: only an all-day result inherits corrected days from a stored all-day pair.
        let (storedStart, storedEnd) = storedAllDay && isAllDay
            ? storedDays(start: storedStart, end: storedEnd, eventZone: storedZone, calendar: calendar) : (storedStart, storedEnd)
        // A flip of the flag in either direction re-reads the stored pair under the new state
        // (#364 verify round 2: a flag-only `all_day: false` used to skip the timed check).
        let flipsFlag = isAllDay != storedAllDay
        guard newStart != nil || newEnd != nil || flipsFlag else {
            return UpdatePlan(start: storedStart, end: storedEnd, isAllDay: isAllDay, datesToWrite: nil)
        }

        // #373: turning an all-day event into a timed one needs both times. With one of them the
        // other came from the stored all-day pair: a start-only call kept the stored length (a
        // one-day event became a timed event of 23 h 59 min 59 s), an end-only call kept 00:00.
        let toTimedHalfGiven = flipsFlag && !isAllDay && ((newStart == nil) != (newEnd == nil))
        if toTimedHalfGiven {
            throw EventKitError.invalidTimeRange(message:
                "Only \(newStart != nil ? "start_time" : "end_time") was given. " + allDayToTimedHint)
        }

        let start = newStart ?? storedStart
        let end: Date
        if let newEnd {
            end = newEnd
        } else if let newStart, isAllDay {
            // An event that is all-day after the update and is moved by its start keeps the number of
            // days its stored range touches, timed or not (#374: a timed event turned all-day used
            // to keep its elapsed time and then round, so the day count depended on the new start's
            // time of day; the flag-only call already counted the days the timed range touched). The
            // stored pair is read with the same rule (#364 verify round 1): an end stored as an exact
            // next midnight is a boundary, not a day. A timed pair is read in `calendar`'s zone
            // (the host zone), like the flag-only path (#190 floating days).
            let stored = (try? normalize(start: storedStart, end: storedEnd, calendar: calendar))
                ?? (start: calendar.startOfDay(for: storedStart), end: storedEnd)
            // Counted from calendar dates, not elapsed time: a day that starts at 01:00 (DST at
            // midnight) is 23 h to the next midnight and would count as zero (#364 verify round 3).
            let days = calendar.dateComponents([.day], from: noon(of: stored.start, calendar: calendar),
                                               to: noon(of: stored.end, calendar: calendar)).day ?? 0
            let firstDay = calendar.startOfDay(for: newStart)
            end = lastSecond(of: calendar.date(byAdding: .day, value: days, to: firstDay) ?? firstDay, calendar: calendar)
        } else if let newStart {
            // Preserve the original duration when only the start changes.
            end = newStart.addingTimeInterval(storedEnd.timeIntervalSince(storedStart))
        } else {
            end = storedEnd
        }

        if isAllDay {
            let days = try normalize(start: start, end: end, calendar: calendar)
            return UpdatePlan(start: days.start, end: days.end, isAllDay: true, datesToWrite: days)
        }
        let datesGiven = newStart != nil || newEnd != nil
        try EventKitManager.validateTimeRange(
            start: start, end: end, isAllDay: false,
            hint: datesGiven
                ? "When changing the date, provide both start_time and end_time."
                : allDayToTimedHint)
        // A flag-only `all_day: false` writes no dates (#364 verify round 3): it has no new dates to
        // write, and writing the stored ones back while the event is still all-day is the order in
        // which EventKit read a midnight end as one more day. A call that brings timed dates still
        // writes them before the flag; that order predates #364 (see the device check on PR #371).
        return UpdatePlan(start: start, end: end, isAllDay: false, datesToWrite: datesGiven ? (start, end) : nil)
    }

    /// #566: the days of an all-day event as a timed range, for a call that makes it timed with
    /// `all_day: false` alone: from the first instant of the first day to the last second of the last.
    /// The store turned a day whose midnight is skipped into 01:00 to 00:59:59 of the next day (device,
    /// iCloud, 2026-12-27). nil when the call is not that one, or when the event has a zone of its own
    /// that is not the process zone, in which its days cannot be told.
    static func daysAsTimed(storedStart: Date, storedEnd: Date, storedAllDay: Bool, newStart: Date?, newEnd: Date?,
                            requestedAllDay: Bool?, calendar: Calendar, storedZone: TimeZone?) -> (start: Date, end: Date)? {
        guard storedAllDay, requestedAllDay == false, newStart == nil, newEnd == nil,
              matchesProcessZone(storedZone, calendar.timeZone) else { return nil }
        let days = storedDays(start: storedStart, end: storedEnd, eventZone: storedZone, calendar: calendar)
        return try? normalize(start: days.start, end: days.end, calendar: calendar)
    }

    /// #566: writes `days` over the times an event shows once the flag made it timed, where they differ.
    /// `current` is read after the flag, as the store converts the pair only then.
    static func writeDays(_ days: (start: Date, end: Date)?, over current: (start: Date, end: Date), write: ((start: Date, end: Date)) -> Void) {
        guard let days, days.start != current.start || days.end != current.end else { return }
        write(days)
    }

    private static let allDayToTimedHint =
        "Turning an all-day event into a timed one needs start_time and end_time for the timed event."

    /// Noon of the day `date` falls on: two noons are whole days apart however long the days in
    /// between are. If the zone skips noon, fall back to the original instant.
    private static func noon(of date: Date, calendar: Calendar) -> Date {
        calendar.date(bySettingHour: 12, minute: 0, second: 0, of: date) ?? date
    }

    /// The last second of `day`, taken from the start of the next day: in a zone that starts DST at
    /// midnight the day itself begins at 01:00, and "one day later, minus a second" would land on
    /// 00:59:59 of the next day (#364 verify round 2).
    private static func lastSecond(of day: Date, calendar: Calendar) -> Date {
        let dayAfter = calendar.date(byAdding: .day, value: 1, to: day) ?? day.addingTimeInterval(86_400)
        return calendar.startOfDay(for: dayAfter).addingTimeInterval(-1)
    }
}
