import EventKit
import Foundation

/// #236 — the post-state guard. An undo record used to keep only the state *before* the write
/// (or just an identifier), so undo wrote over whatever was there, including a change made
/// elsewhere after the write. Each record now also keeps the state the write *left*, and before
/// an undo or redo writes, the item is compared with it (diagnosis D1). A field projection rather
/// than `lastModifiedDate`, because undoing a later write restores exactly the state an earlier
/// one left, which a modification stamp never matches again.
///
/// A field blocks the undo only when it changed since the write **and** the undo would change it
/// again: a field already back at the value the undo writes is not overwritten (PR #259 verify
/// #9). A delete (create-undo) has no value to write, so every compared field that changed counts.
///
/// Pure apart from reading EventKit objects, and free of `CheMCPKit`, so a standalone probe can
/// compile this file as is. The field comparisons are in `UndoPostStateFields.swift`; the
/// resolve-and-check step and the errors in `UndoGuardErrors.swift`; the EventKit side in
/// `EventKitManager+UndoGuard.swift`.
enum UndoHistoryVerb: String, Sendable {
    case undo, redo
}

/// What an undo or redo must find before it writes.
enum UndoPostState {
    enum Kind: String, Sendable { case event, reminder }

    /// A reminder's completion as one value: the flag, and the instant when it was observed.
    struct CompletionState: Equatable, Sendable {
        let isCompleted: Bool
        let completionDate: Date?

        /// Equal flags, and for a completed item equal instants (to the second) when both are
        /// known: an instant the record never observed (a write that stamped "now") cannot be
        /// compared.
        func matches(_ other: CompletionState) -> Bool {
            guard isCompleted == other.isCompleted else { return false }
            guard isCompleted, let completionDate, let other = other.completionDate else { return true }
            return UndoPostState.sameInstant(completionDate, other)
        }
    }

    /// The event as the write left it. `restoring` is the snapshot an update-undo writes back;
    /// `nil` when the undo deletes the event.
    case event(id: String, title: String, state: EventSnapshot, restoring: EventSnapshot?)
    /// The calendar an in-place move left the event in, and the one the undo moves it back to;
    /// a move-undo writes only the calendar.
    case eventCalendar(id: String, title: String, calendarIdentifier: String, restoringCalendarIdentifier: String)
    /// The reminder as the write left it; `restoring` as for events.
    case reminder(id: String, title: String, state: ReminderSnapshot, restoring: ReminderSnapshot?)
    /// A completion write: the state it left, and the state the undo (or redo) writes. `restoring`
    /// is nil when reaching that state must not count as "already done": a record of a recurring
    /// reminder without the #204 occurrence snapshot, where after a rollover the identifier points
    /// at the next occurrence, which may look exactly like what the write would produce.
    case reminderCompletion(id: String, title: String, state: CompletionState, restoring: CompletionState?)

    var kind: Kind {
        switch self {
        case .event, .eventCalendar: return .event
        case .reminder, .reminderCompletion: return .reminder
        }
    }

    var itemID: String {
        switch self {
        case .event(let id, _, _, _), .eventCalendar(let id, _, _, _),
             .reminder(let id, _, _, _), .reminderCompletion(let id, _, _, _):
            return id
        }
    }

    var title: String {
        switch self {
        case .event(_, let title, _, _), .eventCalendar(_, let title, _, _),
             .reminder(_, let title, _, _), .reminderCompletion(_, let title, _, _):
            return title
        }
    }

    /// Names of the fields that block the undo: changed since the write and not already at the
    /// value the undo writes. Empty when the undo may write. Field names are the tool parameter
    /// names, author-controlled.
    func changedFields(in item: EKCalendarItem) -> [String] {
        switch self {
        case .event(_, _, let state, let restoring):
            guard let event = item as? EKEvent else { return ["item_type"] }
            return state.changedFields(in: EventSnapshot(from: event), restoring: restoring)
        case .eventCalendar(_, _, let calendarIdentifier, let restoringCalendarIdentifier):
            let current = item.calendar?.calendarIdentifier
            return current == calendarIdentifier || current == restoringCalendarIdentifier ? [] : ["calendar"]
        case .reminder(_, _, let state, let restoring):
            guard let reminder = item as? EKReminder else { return ["item_type"] }
            return state.changedFields(in: ReminderSnapshot(from: reminder), restoring: restoring)
        case .reminderCompletion(_, _, let state, let restoring):
            guard let reminder = item as? EKReminder else { return ["item_type"] }
            let current = CompletionState(isCompleted: reminder.isCompleted, completionDate: reminder.completionDate)
            if state.matches(current) { return [] }
            if let restoring, restoring.matches(current) { return [] }
            return [state.isCompleted == current.isCompleted ? "completion_date" : "completed"]
        }
    }

    /// Instants are compared to the second: a completion instant comes from `now` and carries
    /// sub-second digits a synced store need not keep, and the tools write whole seconds.
    static func sameInstant(_ a: Date?, _ b: Date?) -> Bool {
        switch (a, b) {
        case (nil, nil): return true
        case let (a?, b?): return abs(a.timeIntervalSince(b)) < 1
        default: return false
        }
    }

    // MARK: - Series (PR #259, round 1 finding 1, round 2 findings 3, 4, 15, 27)

    /// Undo of `create_event` on a series deletes every occurrence (`.futureEvents` on the first),
    /// occurrences edited on their own included (checked on device), but `event(withIdentifier:)`
    /// returns only the first occurrence, so the field check alone would miss them. The scan looks
    /// for detached occurrences from a day before the first occurrence to a day after the rule's
    /// end, at most 1460 days in all (EventKit matches at most four years per query).
    ///
    /// Not seen, so not protected: an edited occurrence that was moved outside that window (before
    /// the first occurrence, after the rule's end, or beyond the four years); and anything more
    /// than four years in, which includes the later part of a long count-based rule, scanned as
    /// open-ended because its end has no date.
    static func seriesScanWindow(firstStart: Date, ruleEnd: Date?) -> DateInterval {
        let day: TimeInterval = 86_400
        let from = firstStart.addingTimeInterval(-day)
        let cap = from.addingTimeInterval(1460 * day)
        let to = ruleEnd.map { min($0.addingTimeInterval(day), cap) } ?? cap
        return DateInterval(start: from, end: max(to, from))
    }

    /// The scan window of `event`'s series: from the series' first start to the end of its rules.
    /// Any open-ended (or count-based) rule leaves the series open (`seriesScanWindow`).
    static func seriesScanWindow(of event: EKEvent) -> DateInterval {
        seriesScanWindow(firstStart: event.startDate, ruleEnd: seriesRuleEnd(of: event))
    }

    /// The latest end date of `event`'s rules; nil when any rule is open-ended or count-based. The
    /// end `seriesScanWindow(of:)` cuts at (create-undo, #259). The delete-undo window reads a
    /// series' end through `SeriesExceptionsPlanner.seriesEnd` instead, which bounds a count (#319).
    static func seriesRuleEnd(of event: EKEvent) -> Date? {
        let ruleEnds = (event.recurrenceRules ?? []).map { $0.recurrenceEnd?.endDate }
        return ruleEnds.contains(where: { $0 == nil }) ? nil : ruleEnds.compactMap { $0 }.max()
    }

    /// The identifiers that tie an occurrence to its series.
    struct OccurrenceIDs: Equatable {
        let eventIdentifier: String?
        let externalIdentifier: String?
    }

    /// On device (iCloud, 2026-10-05) an occurrence edited on its own reads back with its own
    /// identifier, the series identifier plus `/RID=<seconds>`, and its external identifier is
    /// the series UID plus the same suffix. Other stores may give it an unrelated identifier but
    /// keep the iCalendar UID, so either identifier, equal or with a `/` suffix, ties it to the
    /// series. Unedited occurrences share the series identifier.
    static func isOccurrence(_ occurrence: OccurrenceIDs, of series: OccurrenceIDs) -> Bool {
        func sameOrSuffixed(_ value: String?, _ base: String?) -> Bool {
            guard let value, let base, !base.isEmpty else { return false }
            return value == base || value.hasPrefix(base + "/")
        }
        return sameOrSuffixed(occurrence.eventIdentifier, series.eventIdentifier)
            || sameOrSuffixed(occurrence.externalIdentifier, series.externalIdentifier)
    }

    /// The start the series' rule gave an occurrence, before any edit of its time (#311).
    ///
    /// `EKEvent.occurrenceDate` is not reliable for that in a long-lived store: on device
    /// (2026-10-10) a detached occurrence moved by 30 minutes reported `occurrenceDate` equal to
    /// its new start, so "moved off its slot" never fired and the create-undo deleted the series.
    /// A fresh store reads the original value. The identifier carries it on its own: an edited
    /// occurrence reads back as `<series id>/RID=<seconds since 2001-01-01 UTC>` (iCloud;
    /// `RID=837050400` was 2027-07-12 10:00 +08:00, the slot before the move), on the event
    /// identifier or the external one. That value wins when either identifier has it, otherwise
    /// `occurrenceDate`. Only the reference-date reading of the suffix is known; a store that
    /// writes another unit gives a slot far from the start, which counts as moved, the side that
    /// refuses.
    static func originalSlot(eventIdentifier: String?, externalIdentifier: String?, occurrenceDate: Date?) -> Date? {
        for identifier in [eventIdentifier, externalIdentifier] {
            guard let identifier, let range = identifier.range(of: "/RID=", options: .backwards) else { continue }
            let digits = identifier[range.upperBound...]
            guard !digits.isEmpty, digits.allSatisfy({ $0.isASCII && $0.isNumber }), let seconds = TimeInterval(digits) else { continue }
            return Date(timeIntervalSinceReferenceDate: seconds)
        }
        return occurrenceDate
    }

    /// The slot the series' rule gave an edited occurrence. The `/RID=` of a timed occurrence is an
    /// instant; the `/RID=` of an occurrence of an ALL-DAY series is a floating date, the wall-clock
    /// date read as UTC (device, 2026-10-14: `RID=863049600` is 2028-05-08 00:00 UTC for the all-day
    /// occurrence of 2028-05-08), while the series' slot is local midnight of that day. So an
    /// all-day RID is reinterpreted in `zone`. With no `/RID=`, `occurrenceDate`, already local.
    static func ruleSlot(eventIdentifier: String?, externalIdentifier: String?, occurrenceDate: Date?,
                         isAllDay: Bool, zone: TimeZone = .current) -> Date? {
        guard let rid = originalSlot(eventIdentifier: eventIdentifier, externalIdentifier: externalIdentifier, occurrenceDate: nil) else {
            return occurrenceDate
        }
        guard isAllDay else { return rid }
        var utc = Calendar(identifier: .gregorian); utc.timeZone = TimeZone(identifier: "UTC")!
        let day = utc.dateComponents([.year, .month, .day], from: rid)
        var local = Calendar(identifier: .gregorian); local.timeZone = zone
        return local.date(from: day) ?? rid
    }

    /// #428 verify r5: a listed candidate's slot as the rule gives it. The candidate's `slot` is the
    /// raw `/RID=` instant (`originalSlot`), which for an all-day series is the wall-clock date read
    /// as UTC; reinterpreted in `zone` as `ruleSlot` does. Whether it came from a `/RID=` is carried
    /// in `slotFromRID` (verify r6), set where the candidate is built; otherwise the slot is the
    /// local `occurrenceDate`, or the start.
    static func ruleSlot(of candidate: FirstRemainingOccurrence.Candidate, isAllDay: Bool, zone: TimeZone = .current) -> Date {
        let raw = candidate.slot ?? candidate.start
        guard isAllDay, candidate.slotFromRID else { return raw }
        var utc = Calendar(identifier: .gregorian); utc.timeZone = TimeZone(identifier: "UTC")!
        var local = Calendar(identifier: .gregorian); local.timeZone = zone
        return local.date(from: utc.dateComponents([.year, .month, .day], from: raw)) ?? raw
    }

    /// What the scan compares a detached occurrence by (PR #259 round 3 finding 7, round 4
    /// decision): its slot, and the occurrence as an `EventSnapshot` without rules.
    struct OccurrenceFace {
        /// The start the rule gives this occurrence: its `/RID=`, else `occurrenceDate` (#311).
        let slot: Date?
        let event: EventSnapshot
        /// #563: the slot came from `/RID=` digits (not `occurrenceDate`), so for an occurrence of an
        /// all-day series it may be a floating date (`onItsSlot`).
        var slotFromRID: Bool = false
    }

    /// A detached occurrence is an edit when it differs from the series' first occurrence in any
    /// field the guard compares: moved off the start its rule gives it (its slot, `onItsSlot`; read in
    /// `zone`, the host's, for an all-day occurrence, #563), or a different
    /// title, notes, location, URL, all-day flag, duration, alarms, time zone, place or
    /// availability (#245; not when either side reports none). The
    /// guard's tolerances apply: an alarm sound, and coordinates added to a place the series has
    /// without them, are not edits; nil and empty text are the same; instants compare to the
    /// second; time zones by their offset at the occurrence's start and at the next daylight-saving
    /// transition (`sameTimeZone`). Place coordinates compare
    /// exactly (`samePlace`): a store that rounded them would make a place look moved, which can
    /// only refuse more. An occurrence back at the series' values stays detached (EventKit cannot
    /// re-attach it) and is not an edit. No slot to compare with counts as moved, the side that
    /// refuses.
    static func differsFromSeries(_ occurrence: OccurrenceFace, series: OccurrenceFace, zone: TimeZone = .current) -> Bool {
        let (one, all) = (occurrence.event, series.event)
        guard let slot = occurrence.slot,
              onItsSlot(start: one.startDate, slot: slot, slotFromRID: occurrence.slotFromRID,
                        allDay: one.isAllDay && all.isAllDay, zone: zone),
              keepsSeriesTimeOfDay(start: one.startDate, seriesStart: all.startDate, slotFromRID: occurrence.slotFromRID,
                                   timed: !one.isAllDay && !all.isAllDay, zone: all.timeZone ?? zone) else { return true }
        func text(_ value: String?) -> String { value ?? "" }
        func duration(_ event: EventSnapshot) -> TimeInterval { event.endDate.timeIntervalSince(event.startDate) }

        return text(one.title) != text(all.title)
            || text(one.notes) != text(all.notes)
            || text(one.location) != text(all.location)
            || text(one.url?.absoluteString) != text(all.url?.absoluteString)
            || one.isAllDay != all.isAllDay
            || abs(duration(one) - duration(all)) >= 1
            || !sameAlarms(all.alarms, one.alarms)
            || !sameTimeZone(one.timeZone, all.timeZone, at: one.startDate)
            || !EventSnapshot.samePlace(recorded: all, current: one)
            || !sameOccurrenceAvailability(one.availability, all.availability)
            || !EventTravelTime.same(one.travelTime, all.travelTime)   // #628
    }

    /// #563: whether an occurrence starting at `start` is on `slot`. The instant comparison, as
    /// before #563, and one more case. The `/RID=` digits of an occurrence edited on its own while its
    /// series was all-day are a floating date, the day at 00:00 read as UTC (device, 2026-10-14), and
    /// its start is midnight of that day in the host `zone`. Digits at exactly 00:00 UTC can also be
    /// the instant of a timed slot of a series later made all-day, and which one they are cannot be
    /// read later (#543, PR #565). So the floating reading is taken only where the two readings name
    /// one day in `zone`: occurrence and series all-day (`allDay`), digits from `/RID=` at exactly
    /// 00:00 UTC, their instant on that same date in `zone`
    /// (a zone at or east of UTC at 00:00 UTC of that day), and the start at the first instant of that
    /// date there. West of UTC the readings name different days, and an occurrence there is compared
    /// by the instant alone, as before.
    static func onItsSlot(start: Date, slot: Date, slotFromRID: Bool, allDay: Bool, zone: TimeZone) -> Bool {
        if sameInstant(start, slot) { return true }
        guard allDay, slotFromRID, let utc = TimeZone(identifier: "UTC") else { return false }
        let utcCalendar = Calendar.gregorian(in: utc), host = Calendar.gregorian(in: zone)
        guard utcCalendar.startOfDay(for: slot) == slot else { return false }
        let day: Set<Calendar.Component> = [.year, .month, .day]
        guard host.dateComponents(day, from: slot) == utcCalendar.dateComponents(day, from: slot) else { return false }
        return sameInstant(start, host.startOfDay(for: slot))
    }

    /// #557: a timed occurrence whose slot came from `/RID=` is on its slot only at the series' time of
    /// day too. The digits are an instant when the occurrence was first edited while its series had a
    /// time zone, and the slot's wall-clock time written as UTC when it had none (#539, iCloud); which
    /// one cannot be read later, as one series can hold both (#539 R2). Read as an instant, wall-clock
    /// digits put the slot the host's UTC offset away, so an occurrence moved by exactly that offset
    /// matched it and the create-undo deleted it with the series. A rule's slots all start at the
    /// series' time of day in its zone (EventKit rules carry no time of day), and an occurrence moved by
    /// an offset that is not a whole number of days does not, so this condition only adds refusals: an
    /// occurrence on a day whose wall-clock time the zone skips is counted as moved too. All-day
    /// occurrences, and slots from `occurrenceDate`, are compared as before.
    static func keepsSeriesTimeOfDay(start: Date, seriesStart: Date, slotFromRID: Bool, timed: Bool, zone: TimeZone) -> Bool {
        guard slotFromRID, timed else { return true }
        let calendar = Calendar.gregorian(in: zone)
        let clock: Set<Calendar.Component> = [.hour, .minute, .second]
        return calendar.dateComponents(clock, from: start) == calendar.dateComponents(clock, from: seriesStart)
    }

    /// #557, #569: the other reading of a timed occurrence's `/RID=` digits: the digits' civil time in
    /// UTC taken as wall-clock time in `zone`, which is the slot when the occurrence was first edited
    /// while its series had no time zone (#539: F1-F3, L1, R2's fourth occurrence). nil for an all-day
    /// occurrence (its date reading is `ruleSlot`'s), and where the two readings are the same instant
    /// (a zone at UTC offset 0 then). A wall-clock time the zone skips gives Foundation's instant, or
    /// the digits moved by the zone's offset at them; either is only one more value the caller must
    /// also accept, so it can only refuse more.
    static func wallClockReading(ofRID rid: Date, isAllDay: Bool, zone: TimeZone) -> Date? {
        guard !isAllDay else { return nil }
        let utc = Calendar.gregorian(in: TimeZone(identifier: "UTC") ?? zone)
        let parts = utc.dateComponents([.era, .year, .month, .day, .hour, .minute, .second, .nanosecond], from: rid)
        let wall = Calendar.gregorian(in: zone).date(from: parts)
            ?? rid.addingTimeInterval(-TimeInterval(zone.secondsFromGMT(for: rid)))
        return sameInstant(wall, rid) ? nil : wall
    }

    /// #416: what `occurrence` holds of its own that a new series started from it would carry.
    /// Compared with an occurrence not edited on its own, as the series object may not refresh
    /// (#326); with none listed, everything counts, the side that refuses. Title, notes, time and
    /// URL are left out: they were measured not to carry. A place with coordinates of its own counts
    /// as `other`: a written `location` replaces the text and was not shown to replace them. Under
    /// the series' place name they are a geocode, not an edit (`samePlace`).
    static func ownValues(one: EventSnapshot, slot: Date, firstStart: Date, series: EventSnapshot?) -> DetachedOccurrenceSpan.OwnValues {
        let firstSlotGone = !sameInstant(slot, firstStart)
        guard let all = series else { return .init(firstSlotGone: firstSlotGone, location: true, other: true, time: true, alarms: true) }
        let ownAlarms = !sameAlarms(all.alarms, one.alarms)
        let ownPlace = one.structuredLocationLat != nil && !EventSnapshot.samePlace(recorded: all, current: one)
        let ownZone = !sameTimeZone(one.timeZone, all.timeZone, at: one.startDate)
        let ownAvailability = !sameOccurrenceAvailability(one.availability, all.availability)
            || !EventTravelTime.same(one.travelTime, all.travelTime)   // #628: carried to a new series like availability
        return .init(firstSlotGone: firstSlotGone,
                     location: (one.location ?? "") != (all.location ?? "") || !EventSnapshot.samePlace(recorded: all, current: one),
                     other: ownAlarms || one.isAllDay != all.isAllDay || ownPlace || ownZone || ownAvailability,
                     time: !sameInstant(one.startDate, slot) || one.isAllDay != all.isAllDay || ownZone || ownPlace || ownAvailability
                         || (one.url?.absoluteString ?? "") != (all.url?.absoluteString ?? "")
                         || !sameWallClock(one, all, zone: one.timeZone ?? all.timeZone ?? .current),
                     alarms: ownAlarms)
    }

    /// #428 verify: the time of day, day of the week and length of two events, read in `zone`, so
    /// that a DST change between them is no difference, while a series moved to another time or day
    /// after the occurrence was edited is one.
    static func sameWallClock(_ a: EventSnapshot, _ b: EventSnapshot, zone: TimeZone) -> Bool {
        let calendar = Calendar.gregorian(in: zone)
        func clock(_ date: Date) -> DateComponents { calendar.dateComponents([.weekday, .hour, .minute, .second], from: date) }
        // The wall-clock readings rebuilt in UTC, so that their difference is the length the
        // clock shows, not the elapsed time.
        let utc = Calendar.gregorian(in: TimeZone(identifier: "UTC") ?? zone)
        func wall(_ date: Date) -> Date? {
            utc.date(from: calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date))
        }
        func length(_ event: EventSnapshot) -> TimeInterval? {
            guard let start = wall(event.startDate), let end = wall(event.endDate) else { return nil }
            return end.timeIntervalSince(start)
        }
        return clock(a.startDate) == clock(b.startDate) && length(a) == length(b)
    }

    /// `ownValues` of an occurrence `occurrence_date` found, against the series it was found in.
    /// nil without the dates to compare (#416 `resolvedOccurrenceRefusal`).
    static func ownValues(ofResolved occurrence: EKEvent, series: EKEvent) -> DetachedOccurrenceSpan.OwnValues? {
        let slot: Date? = occurrence.occurrenceDate, first: Date? = series.startDate
        guard let slot, let first else { return nil }
        return ownValues(of: occurrence, slot: slot, firstStart: first, series: series)
    }

    /// `ownValues` for the events themselves.
    static func ownValues(of occurrence: EKEvent, slot: Date, firstStart: Date, series: EKEvent?) -> DetachedOccurrenceSpan.OwnValues {
        ownValues(one: EventSnapshot(from: occurrence, includeRecurrence: false), slot: slot, firstStart: firstStart,
                  series: series.map { EventSnapshot(from: $0, includeRecurrence: false) })
    }

    /// #245, verify round 1 findings 4/8/14/16: a side that reports no availability
    /// (`.notSupported`) is not compared, so a store that leaves it unreported on occurrences (or
    /// on the series object) cannot make every create-undo of a series refuse. iCloud reports the
    /// same value for both (checked on device 2026-10-07: an untouched series undid, one occurrence
    /// made free refused).
    static func sameOccurrenceAvailability(_ a: EKEventAvailability, _ b: EKEventAvailability) -> Bool {
        a == .notSupported || b == .notSupported || a == b
    }

    /// What the scan result adds to a create-undo check of a series: nil means the scan could not
    /// run (no identifier or calendar), which refuses rather than passing as "no edits".
    static func seriesConflicts(modifiedOccurrences: Int?) -> [String] {
        guard let modifiedOccurrences else { return ["unchecked_occurrences"] }
        return modifiedOccurrences > 0 ? ["modified_occurrences"] : []
    }

    /// The number of detached occurrences of `event`'s series in the scan window that differ from
    /// the series (`differsFromSeries`), or nil when the scan cannot run. Reads only the series'
    /// own calendar.
    static func modifiedOccurrenceCount(of event: EKEvent, in store: EKEventStore) -> Int? {
        guard let id = event.eventIdentifier, !id.isEmpty, let calendar = event.calendar else { return nil }
        let series = OccurrenceIDs(eventIdentifier: id, externalIdentifier: event.calendarItemExternalIdentifier)
        let seriesFace = OccurrenceFace(event)
        let window = seriesScanWindow(of: event)
        let predicate = store.predicateForEvents(withStart: window.start, end: window.end, calendars: [calendar])
        var edited: [EKEvent] = []
        store.enumerateEvents(matching: predicate) { occurrence, _ in
            let ids = OccurrenceIDs(eventIdentifier: occurrence.eventIdentifier,
                                    externalIdentifier: occurrence.calendarItemExternalIdentifier)
            if occurrence.isDetached, isOccurrence(ids, of: series) { edited.append(occurrence) }
        }
        // #566: a listed end that is short by the skipped hour could hide an edit of the length. A lookup
        // that fails or finds nothing is no answer, so the scan has none either and the undo is refused.
        return try? edited.filter { occurrence in
            let stored = try ListedEventEnd.corrected(occurrence, stored: { id in
                guard let own = try EventLookup.event(identifier: id, in: store) else { throw EventKitError.eventNotFound(identifier: id) }
                return own
            })
            return differsFromSeries(OccurrenceFace(stored), series: seriesFace)
        }.count
    }
}

extension UndoPostState.OccurrenceFace {
    /// The slot is `originalSlot`'s (`/RID=`, else `occurrenceDate`); #563 records which one it was.
    init(_ event: EKEvent) {
        let fromRID = UndoPostState.originalSlot(eventIdentifier: event.eventIdentifier,
                                                 externalIdentifier: event.calendarItemExternalIdentifier,
                                                 occurrenceDate: nil)
        self.init(slot: fromRID ?? event.occurrenceDate,
                  event: EventSnapshot(from: event, includeRecurrence: false),
                  slotFromRID: fromRID != nil)
    }
}

extension UndoOperation {
    /// What an undo of this record must find before it writes: the state the recorded write
    /// left, and what the undo writes back. `nil` for the delete records (undo recreates; there
    /// is no item to overwrite, #247) and for a batch, whose sub-operations are checked one by
    /// one before any of them runs.
    var undoPostState: UndoPostState? {
        switch self {
        case .createEvent(let id, let title, let created):
            return .event(id: id, title: title, state: created, restoring: nil)
        case .updateEvent(let id, let oldSnapshot, let saved):
            return .event(id: id, title: saved.title, state: saved, restoring: oldSnapshot)
        case .updateSeries(let record):
            // #263: the series object as the update left it; the rule and the exceptions are
            // compared by the arm (`SeriesUpdateUndo.refusal`).
            // #628 review round 6: this restore writes title, notes and location only, so the travel
            // time is not a value it writes back; without it the field compares as a create-undo's would.
            var restoring = record.old
            restoring.travelTime = nil
            return .event(id: record.id, title: record.saved.title, state: record.saved, restoring: restoring)
        case .moveEvent(let id, let fromCalendarIdentifier, let toCalendarIdentifier, let title, _):
            return .eventCalendar(id: id, title: title, calendarIdentifier: toCalendarIdentifier,
                                  restoringCalendarIdentifier: fromCalendarIdentifier)
        case .createReminder(let id, let title, let created):
            return .reminder(id: id, title: title, state: created, restoring: nil)
        case .updateReminder(let id, let oldSnapshot, let saved):
            return .reminder(id: id, title: saved.title, state: saved, restoring: oldSnapshot)
        case .completeReminder, .completeRecurringReminder:
            guard let completion = completionStates else { return nil }
            return .reminderCompletion(id: completion.id, title: completion.title, state: completion.written,
                                       restoring: completion.identityConfirmed ? completion.undoWrites : nil)
        case .deleteEvent, .deleteOccurrence, .deleteFollowingOccurrences, .deleteReminder, .batch, .updateRecurringEvent:
            return nil
        case .calendarOperation:
            // #273: a marker; its undo is refused before anything is looked up.
            return nil
        case .moveByCopy:
            // #466: the source is recreated; the copy is checked inside the undo arm, through its
            // create record, after the source is back, and a failed check leaves the copy instead
            // of refusing.
            return nil
        }
    }

    /// What a redo must find: the state the undo left, and the request it writes again. Only the
    /// completion records write on redo; the others return an instruction (#247).
    var redoPostState: UndoPostState? {
        guard let completion = completionStates else { return nil }
        return .reminderCompletion(id: completion.id, title: completion.title, state: completion.undoWrites,
                                   restoring: completion.identityConfirmed ? completion.written : nil)
    }

    /// A completion record's two states: what the completion wrote, and what undo writes back.
    /// `identityConfirmed` is false for a record of a recurring reminder kept without the #204
    /// occurrence snapshot (PR #259 round 2, finding 2).
    private var completionStates: (id: String, title: String, written: UndoPostState.CompletionState,
                                   undoWrites: UndoPostState.CompletionState, identityConfirmed: Bool)? {
        switch self {
        case .completeReminder(let id, let wasCompleted, let requestedCompleted, let completionDate, let title, let redoCompletionDate, let wasRecurring):
            return (id, title,
                    .init(isCompleted: requestedCompleted, completionDate: requestedCompleted ? redoCompletionDate : nil),
                    .init(isCompleted: wasCompleted, completionDate: wasCompleted ? completionDate : nil),
                    !wasRecurring)
        case .completeRecurringReminder(let before, let requestedCompleted, let redoCompletionDate):
            return (before.id, before.title,
                    .init(isCompleted: requestedCompleted, completionDate: requestedCompleted ? redoCompletionDate : nil),
                    .init(isCompleted: before.isCompleted, completionDate: before.isCompleted ? before.completionDate : nil),
                    true)
        default:
            return nil
        }
    }
}

/// D4: a batch is checked whole before its first write, so a refusal never leaves it half undone.
/// A write that still fails is reported with how many writes succeeded before it (`Interrupted`),
/// so the caller can keep only what was not written (#248 A). Generic over the operation so the
/// ordering is unit-tested without EventKit (the closure-seam variant, like `ExclusionExecutor`).
///
/// Only batch records reach this: lists of event delete records (`.deleteEvent`, and since #244
/// `.deleteOccurrence` and the `.deleteFollowingOccurrences` marker, from multi-event and series
/// deletes) and of `.deleteReminder` (reminder batch deletes, #243). Their undo writes to no
/// existing item, so the post-state part has nothing to compare (PR #259 verify #12 / #25 / #28).
/// Before the runner, the batch arm refuses a member that can never be restored (#244 D3,
/// `verifyBatchMemberRestorable`), then checks, once per batch, that the calendar or list each is
/// recreated in exists (#248 B, `verifyRestoreDestinations`). It assumes the members touch different
/// items: two members on one item would both be checked against the state before either is
/// undone. It is not atomic: each member re-checks when it runs, and a store change in between
/// can still stop the batch half way, which `Interrupted` reports.
enum UndoBatchRunner {
    /// A write failed after `completed` writes succeeded (0: nothing was written). A refusal from
    /// `check` is not wrapped: it comes before any write.
    struct Interrupted: Error {
        let completed: Int
        let underlying: Error
    }

    nonisolated(nonsending) static func run<Operation: Sendable>(_ operations: [Operation],
                               check: (Operation) async throws -> Void,
                               execute: (Operation) async throws -> String) async rethrows -> [String] {
        for operation in operations {
            try await check(operation)
        }
        var results: [String] = []
        for operation in operations {
            do {
                results.append(try await execute(operation))
            } catch {
                throw Interrupted(completed: results.count, underlying: error)
            }
        }
        return results
    }
}
