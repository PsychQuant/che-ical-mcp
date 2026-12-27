import Foundation

/// #285: the exceptions of a recurring series that a whole-series delete would otherwise lose:
/// occurrences deleted on their own (their slot is simply absent) and occurrences edited on their
/// own (detached). EventKit has no API to read either as such, so they are recorded as the set of
/// slots that existed, read from the occurrences themselves before the delete removes anything.
struct SeriesExceptions {
    /// The window the occurrences were listed over (`SeriesExceptionsPlanner.deleteWindow`, #319).
    /// Nothing outside it was seen, so nothing outside it is restored or removed.
    let window: DateInterval
    /// Slots, inside `window`, of the occurrences that existed and were not edited on their own.
    let keptSlots: [Date]
    /// Occurrences edited on their own, inside `window`, each with the slot its rule gave it.
    let detached: [DetachedOccurrence]
    /// #319: the series has occurrences before `window` (its first occurrence is before the
    /// window's start: it began more than three years before the delete, or its window was moved
    /// to reach the end of its rule), which come back from the rules alone.
    var seriesStartsBeforeWindow: Bool = false
    /// #319: the series has occurrences after `window`: an open-ended rule, or an end date at or
    /// past the window's end. They come back from the rules alone.
    var seriesContinuesAfterWindow: Bool = false
    /// #319 (PR #494 round 1): the series may have occurrences after `window`: a count whose last
    /// possible slot is at or past the window's end (an upper bound), or a count whose end cannot
    /// be shown. Never set together with `seriesContinuesAfterWindow`.
    var seriesMayContinueAfterWindow: Bool = false
    /// PR #494 rounds 4-5: further windows the occurrences were listed over, each one EventKit query
    /// long. A count whose window around the delete starts after its first occurrence records the
    /// window from its first occurrence here (the window before #319) beside `window`, always (round 7).
    /// Empty for every other series.
    var extraWindows: [DateInterval] = []

    /// #560 fix round 1: the delete reached the series through a stand-in (#326: its object no longer refreshed and
    /// its first remaining occurrence stood in). Set at capture from the delete's own resolution; never derived.
    var readThroughStandIn: Bool = false
    /// #560 fix round 4: some rule of the series ends by count (`SeriesExceptionsStoreSource.anyRuleEndsByCount`), as the
    /// capture read it; an open rule beside it does not change this (fix round 3 read the aggregate `SeriesEnd.isCount`,
    /// which is open then). Set at capture.
    var anyRuleEndsByCount: Bool = false

    /// #665 (a): occurrences edited on their own that the listing found, whose recorded slot is OUTSIDE the windows while
    /// they start inside them. After a whole-series move later by enough periods (the window starts one day before the first
    /// occurrence: a weekly series moved two weeks, a daily one three days) the stale `/RID=` of an edited occurrence
    /// falls before the windows; judged by that slot alone it was left out of the record, its own slot was removed on undo
    /// as unaccounted and the occurrence was lost. Kept apart from `detached`, whose slots are all inside the windows and
    /// are compared with the recreated series: a stray's recorded slot is compared with nothing. Empty in every record
    /// made before #665.
    var strays: [DetachedOccurrence] = []

    /// `window` and `extraWindows`: every slot judged, kept or removed is inside one of them.
    var windows: [DateInterval] { [window] + extraWindows }

    /// #560: a plain occurrence (`keptSlots`) and an occurrence edited on its own (`detached`) are both recorded at the
    /// series' first slot, inside the windows (to the second). A series holds one occurrence per slot, so the edited
    /// record's true slot is elsewhere: when an edited occurrence's `/RID=` stays at its old slot while the whole series
    /// is moved later by n whole periods, the (n+1)-th occurrence's recorded slot is the moved series' first slot. The
    /// recorded slot need not come from a `/RID=` (`ruleSlot(of:)` falls back to the occurrence date or start). The
    /// first slot only (a later plain slot claimed twice is #659). An edit of the first occurrence itself is detached at
    /// the first slot without that slot being kept, so it does not collide. What the undo does is `CollisionYield`'s.
    func collidesAtFirstSlot(seriesStart: Date) -> Bool {
        SeriesExceptionsPlanner.inWindows(seriesStart, windows)
            && keptSlots.contains { UndoPostState.sameInstant($0, seriesStart) }
            && detached.contains { UndoPostState.sameInstant($0.slot, seriesStart) }
    }

    /// #560: the edited records at the series' first slot (empty unless `collidesAtFirstSlot`).
    func claimingFirstSlot(seriesStart: Date) -> [DetachedOccurrence] {
        guard collidesAtFirstSlot(seriesStart: seriesStart) else { return [] }
        return detached.filter { UndoPostState.sameInstant($0.slot, seriesStart) }
    }
}

/// An occurrence edited on its own: undo recreates it as a one-off event (EventKit cannot put an
/// edited occurrence back into its series; #244 D1 precedent).
struct DetachedOccurrence {
    /// The start the series' rule gave this occurrence, from the `/RID=` of its identifier (#311).
    let slot: Date
    /// The occurrence's own fields, without recurrence rules.
    let snapshot: EventSnapshot
}

/// The two decisions of the restore, as pure functions over values read from EventKit.
enum SeriesExceptionsPlanner {
    /// #319: the window a whole-series delete lists the series' exceptions over, and whether the
    /// series reaches past it on either side.
    struct DeleteWindow: Equatable {
        let window: DateInterval
        let seriesStartsBefore: Bool
        let seriesContinuesAfter: Bool
        /// #319 r1: the series may have occurrences after the window (a count bound past it, or a
        /// count whose end cannot be shown); false when `seriesContinuesAfter`.
        var seriesMayContinueAfter: Bool = false
    }

    /// #319 r1: how a series ends, as far as its rules show.
    enum SeriesEnd: Equatable {
        /// An open-ended rule: the series goes on.
        case open
        /// Every rule has an end date; the latest.
        case endsAt(Date)
        /// A count rule (with or without end dates beside it): the latest slot it can reach
        /// (`DetachedOccurrenceSpan.lastPossibleSlot`), an upper bound.
        case endsBy(Date)
        /// A count rule whose end cannot be shown (a filter, a day after the 28th).
        case unknown

        /// A rule that ends after a count of occurrences (`endsBy` or `unknown`).
        var isCount: Bool {
            switch self {
            case .endsBy, .unknown: return true
            case .open, .endsAt: return false
            }
        }
    }

    /// How `rules` end, from `firstStart` (`calendar` in the event's zone): any open-ended rule
    /// makes the series open; else any count whose end cannot be shown makes it unknown; else the
    /// latest of the end dates and the counts' last possible slots
    /// (`DetachedOccurrenceSpan.lastPossibleSlot`, an upper bound), `endsBy` when a count is among
    /// them. Before PR #494 round 1 a count was read as open-ended (`UndoPostState.seriesRuleEnd`),
    /// which placed the window of a count series that ended long ago after its last occurrence.
    static func seriesEnd(rules: [DetachedOccurrenceSpan.RuleExtent], firstStart: Date, calendar: Calendar) -> SeriesEnd {
        guard !rules.isEmpty else { return .open }
        if rules.contains(where: { $0.endDate == nil && $0.occurrenceCount <= 0 }) { return .open }
        var latest: Date?
        var counted = false
        for rule in rules {
            guard let last = windowLastSlot(of: rule, firstStart: firstStart, calendar: calendar) else { return .unknown }
            if rule.endDate == nil { counted = true }
            latest = latest.map { max($0, last) } ?? last
        }
        guard let latest else { return .open }
        return counted ? .endsBy(latest) : .endsAt(latest)
    }

    /// The latest slot a rule can reach, for the delete window only: `lastPossibleSlot`, except that a
    /// weekly count on k > 1 weekdays (no other filter) is bounded by ceil(count / k) weeks of its
    /// interval plus the first week, since each week it runs holds k occurrences (the first week may
    /// hold fewer). PR #494 round 2: `lastPossibleSlot` gives count weeks there, about k times too
    /// late, which put the window of such a series that ended long ago after its last occurrence.
    /// `lastPossibleSlot` itself is not changed: the #442 and #455 refusals read it, and a looser
    /// bound keeps them refusing.
    static func windowLastSlot(of rule: DetachedOccurrenceSpan.RuleExtent, firstStart: Date, calendar: Calendar) -> Date? {
        if rule.endDate == nil, rule.frequency == .weekly, rule.occurrenceCount > 0, !rule.hasFilter, rule.weekdayCount > 1 {
            let weeks = (rule.occurrenceCount + rule.weekdayCount - 1) / rule.weekdayCount
            return calendar.date(byAdding: .day, value: 7 * weeks * rule.interval + 7, to: firstStart)
        }
        return DetachedOccurrenceSpan.lastPossibleSlot(of: rule, firstStart: firstStart, calendar: calendar)
    }

    /// #319: the window of a whole-series delete. It is one EventKit query long (1460 days), as
    /// the restore lists it in one query, and placed around the time of the delete: from three
    /// years (1094 days) before the delete, or from one day before the series' first occurrence
    /// when that is later, and moved earlier when the rule ends sooner, so that it reaches one day
    /// after the rule's end (an end date also cuts it there; a count's last possible slot only moves
    /// it). It so reaches at least a year past the delete; a series begun within about three years
    /// of the delete gets the window it had before #319. A series that ended long before the delete
    /// is listed toward its end: for an end date, over its last four years up to that date; for a
    /// count, the window from its first occurrence when its last possible slot is within 1459 days
    /// of the first occurrence, else the 1460 days before that slot (not cut at it). A count whose
    /// end cannot be shown is placed as open-ended here; for every count the capture adds the window
    /// from its first occurrence when this one starts later (PR #494 rounds 4-7).
    ///
    /// Before #319 this was the create-undo window (`UndoPostState.seriesScanWindow`, #259),
    /// anchored at the first occurrence; for a series begun more than about four years before the
    /// delete it lay entirely in the past, so the exceptions that mattered were never listed. The
    /// create-undo window is unchanged: a series it checks was just created. PR #494 round 1: the
    /// look-back was one year, which lost the older exceptions of a series begun one to four years
    /// before the delete that the old window held.
    static func deleteWindow(firstStart: Date, end: SeriesEnd, deletedAt: Date) -> DeleteWindow {
        let day: TimeInterval = 86_400
        let length = 1460 * day
        let fromFirst = firstStart.addingTimeInterval(-day)
        let lastSlot: Date?
        switch end {
        case .endsAt(let date), .endsBy(let date): lastSlot = date
        case .open, .unknown: lastSlot = nil
        }
        let ruleLimit = lastSlot.map { $0.addingTimeInterval(day) }
        var anchor = deletedAt.addingTimeInterval(-1094 * day)
        if let ruleLimit { anchor = min(anchor, ruleLimit.addingTimeInterval(-length)) }
        let start = max(fromFirst, anchor)
        let cap = start.addingTimeInterval(length)
        // An end date cuts the window (as `seriesScanWindow` does); a count's bound only moves it
        // earlier (round 2): it is an upper bound, and the old window, not cut, also saw an edited
        // occurrence moved past the series' end.
        let cutAt: Date? = { if case .endsAt = end { return ruleLimit } else { return nil } }()
        let windowEnd = max(start, cutAt.map { min($0, cap) } ?? cap)
        // Round 2 (LOW): an occurrence after the window starts at or after its end, so only a last
        // slot at or past the end leaves one there.
        let past = lastSlot.map { $0 >= windowEnd } ?? false
        let continues: Bool, may: Bool
        switch end {
        case .open: (continues, may) = (true, false)
        case .unknown: (continues, may) = (false, true)
        case .endsAt: (continues, may) = (past, false)
        case .endsBy: (continues, may) = (false, past)
        }
        // Round 1 (LOW): occurrences before the window are those before the first occurrence.
        return DeleteWindow(window: DateInterval(start: start, end: windowEnd),
                            seriesStartsBefore: start.timeIntervalSince(firstStart) >= 1,
                            seriesContinuesAfter: continues, seriesMayContinueAfter: may)
    }

    /// One occurrence as the enumeration of the series' window reports it.
    struct ObservedOccurrence {
        let ids: UndoPostState.OccurrenceIDs
        let isDetached: Bool
        let occurrenceDate: Date?
        let startDate: Date
        /// The occurrence as an `EventSnapshot` without rules (used for a detached one).
        let snapshot: EventSnapshot
    }

    /// `UndoPostState.ruleSlot` of an occurrence. Compared as an instant, an all-day RID never
    /// matched, which made the consistency guard apply nothing for every all-day series with an edit.
    static func ruleSlot(of occurrence: ObservedOccurrence) -> Date {
        UndoPostState.ruleSlot(eventIdentifier: occurrence.ids.eventIdentifier, externalIdentifier: occurrence.ids.externalIdentifier,
                               occurrenceDate: occurrence.occurrenceDate, isAllDay: occurrence.snapshot.isAllDay) ?? occurrence.startDate
    }

    /// Whether a rule slot is inside the window: start inclusive, end EXCLUSIVE, like an EventKit
    /// query, which does not return an event that starts exactly at the end of its range (checked
    /// on device 2026-10-13). A closed end made an occurrence starting at the window end recorded
    /// but never listed on undo, which disabled the restore for open-ended daily series (PR #318
    /// verify round 3).
    static func inWindow(_ slot: Date, _ window: DateInterval) -> Bool {
        slot >= window.start && slot < window.end
    }

    /// Round 4: inside any of `windows` (`inWindow`).
    static func inWindows(_ slot: Date, _ windows: [DateInterval]) -> Bool {
        windows.contains { inWindow(slot, $0) }
    }

    /// Round 4: `capture(_:of:window:)` over several windows: a slot counts when it is inside any
    /// of them. The first is the record's `window`, the rest its `extraWindows`. Nil when none of
    /// the series' occurrences was listed inside any.
    static func capture(_ observed: [ObservedOccurrence], of series: UndoPostState.OccurrenceIDs,
                        windows: [DateInterval]) -> SeriesExceptions? {
        guard let first = windows.first else { return nil }
        var kept: [Date] = []
        var detached: [DetachedOccurrence] = []
        var strays: [DetachedOccurrence] = []
        for occurrence in observed where UndoPostState.isOccurrence(occurrence.ids, of: series) {
            if occurrence.isDetached {
                let slot = Self.ruleSlot(of: occurrence)
                if Self.inWindows(slot, windows) {
                    detached.append(DetachedOccurrence(slot: slot, snapshot: occurrence.snapshot))
                } else if Self.inWindows(occurrence.startDate, windows) {
                    // #665 (a): recorded outside the windows, starting inside them.
                    strays.append(DetachedOccurrence(slot: slot, snapshot: occurrence.snapshot))
                }
            } else {
                let slot = occurrence.occurrenceDate ?? occurrence.startDate
                if Self.inWindows(slot, windows) { kept.append(slot) }
            }
        }
        // Strays alone do not make a record (#665, known limit): with no kept and no recorded slot inside the windows the
        // record cannot tell a series whose other occurrences there were all deleted on their own from a listing that
        // missed them, and applying it would remove every slot the rule gives there.
        guard !kept.isEmpty || !detached.isEmpty else { return nil }
        var exceptions = SeriesExceptions(window: first, keptSlots: kept.sorted(), detached: detached.sorted { $0.slot < $1.slot },
                                          extraWindows: Array(windows.dropFirst()))
        exceptions.strays = strays.sorted { $0.snapshot.startDate < $1.snapshot.startDate }
        return exceptions
    }

    /// The ranges to LIST occurrences over: the window, and a year on each side of it, as three
    /// separate queries. An occurrence edited on its own is matched by its current (edited) time,
    /// not by its rule slot, so listing only the window loses one that was moved out of it (PR #318
    /// verify B1). The four-year limit of an EventKit predicate applies to each query, so the
    /// margins do not depend on the window's length (round 2, A: open-ended and count-based rules
    /// give a 1460-day window, which left no margin when the limit was applied to the whole listing).
    /// One moved more than a year past the window is still not seen; the undo text says so.
    static func listingRanges(for window: DateInterval) -> [DateInterval] {
        let margin: TimeInterval = 366 * 86_400
        return [window,
                DateInterval(start: window.start.addingTimeInterval(-margin), end: window.start),
                DateInterval(start: window.end, end: window.end.addingTimeInterval(margin))]
    }

    /// PR #494 round 6: the ranges to list several windows over, in one pass: the listing ranges of
    /// each window (`listingRanges(for:)`), merged where they meet or overlap, then cut into pieces
    /// of at most 1460 days (one EventKit query each). Disjoint and in order, so no range is queried
    /// twice and the gap between two windows far apart is not queried at all.
    static func listingRanges(covering windows: [DateInterval]) -> [DateInterval] {
        let limit: TimeInterval = 1460 * 86_400
        var merged: [DateInterval] = []
        for range in windows.flatMap(listingRanges(for:)).sorted(by: { $0.start < $1.start }) {
            if let last = merged.last, range.start <= last.end {
                merged[merged.count - 1] = DateInterval(start: last.start, end: max(last.end, range.end))
            } else {
                merged.append(range)
            }
        }
        return merged.flatMap { range -> [DateInterval] in
            var pieces: [DateInterval] = []
            var start = range.start
            while start < range.end {
                let end = min(start.addingTimeInterval(limit), range.end)
                pieces.append(DateInterval(start: start, end: end))
                start = end
            }
            return pieces
        }
    }

    /// Splits what was listed into the slots that stay and the occurrences edited on their own.
    /// Occurrences of other series (same calendar, same range) are ignored. Everything is judged
    /// by RULE SLOT against `window`, never by where an occurrence currently sits: a slot outside
    /// the window is left to the rule (an edited occurrence there is not restored as a one-off, or
    /// the rule's own occurrence outside the window would be duplicated).
    ///
    /// Nil when no occurrence of the series was listed INSIDE the window: an empty listing is not
    /// "the series had no exceptions", and treating it so would make every generated slot surplus
    /// on undo (round 2, B). Occurrences found only in the margins do not count (round 3: the
    /// margin queries always find an open-ended series' own occurrences).
    static func capture(_ observed: [ObservedOccurrence], of series: UndoPostState.OccurrenceIDs,
                        window: DateInterval) -> SeriesExceptions? {
        capture(observed, of: series, windows: [window])
    }

    /// The rule's projection of the restore lists. Preview can decide this part before listing.
    static func projectedSlots(rules: [DeletedOccurrenceCheck.Rule], firstSlot: Date, windows: [DateInterval],
                               calendar: Calendar, duration: TimeInterval) -> [Date]? {
        guard rules.count == 1, let rule = rules.first,
              let end = windows.map(\.end).max(), duration.isFinite, duration > 0,
              rule.interval <= Int.max / (7 * (DeletedOccurrenceCheck.maxSlots + 1)),
              rule.frequency == .daily || (rule.frequency == .weekly && Set(rule.daysOfWeek).count <= 1) else { return nil }
        guard case .slots(let slots) = DeletedOccurrenceCheck.expansion(of: rule, firstStart: firstSlot,
                                                                         until: end.addingTimeInterval(1), calendar: calendar),
              let last = slots.last else { return nil }   // `.slots` holds at most `maxSlots` (#591)
        let zone = calendar.timeZone
        // Include the last occurrence's local day and duration. Ambiguous or skipped wall times
        // can change even slots for which the capture has no plain occurrence to compare.
        let countedThrough = rule.occurrenceCount > 0 && slots.count == rule.occurrenceCount
        let lastPossibleDay = countedThrough ? last : min(end, rule.endDate ?? end)
        let stableThrough = max(last.addingTimeInterval(duration), calendar.dateInterval(of: .day, for: lastPossibleDay)?.end ?? lastPossibleDay)
        if let change = zone.nextDaylightSavingTimeTransition(after: firstSlot.addingTimeInterval(-86_400)),
           change <= stableThrough { return nil }

        // An end date on an occurrence's local day may include or exclude that occurrence.
        // Check the next rule start too: instant-based expansion may have cut it out already.
        if let ruleEnd = rule.endDate, calendar.startOfDay(for: ruleEnd) < end {
            let step = rule.frequency == .daily ? rule.interval : 7 * rule.interval
            if calendar.isDate(last, inSameDayAs: ruleEnd)
                || (calendar.date(byAdding: .day, value: step, to: last).map { calendar.isDate($0, inSameDayAs: ruleEnd) } ?? false) {
                return nil
            }
        }

        var taken = DistinctInstants()
        var slotsListed: [Date] = []
        for window in windows {
            for slot in slots {
                // EventKit excludes starts exactly at the range end. At nearby instants its
                // overlap result cannot be inferred within the restore's same-instant tolerance.
                if slot == window.end { continue }
                let slotEnd = slot.addingTimeInterval(duration)
                guard !UndoPostState.sameInstant(slot, window.start),
                      !UndoPostState.sameInstant(slot, window.end),
                      !UndoPostState.sameInstant(slotEnd, window.start) else { return nil }
                if slot < window.end, slotEnd > window.start, taken.insert(slot) { slotsListed.append(slot) }
            }
        }
        return slotsListed
    }

    /// Compare a rule projection with the capture, before any surplus slot could be removed.
    static func unplacedEdits(_ exceptions: SeriesExceptions, rules: [DeletedOccurrenceCheck.Rule], firstSlot: Date?,
                              calendar: Calendar, duration: TimeInterval = 3600) -> Int? {
        guard !exceptions.detached.isEmpty else { return 0 }
        guard let firstSlot, let slots = projectedSlots(rules: rules, firstSlot: firstSlot, windows: exceptions.windows,
                                                       calendar: calendar, duration: duration) else { return nil }
        return unplacedEdits(exceptions, firstSlot: firstSlot, slotsListed: slots)
    }

    static func unplacedEdits(_ exceptions: SeriesExceptions, firstSlot: Date, slotsListed: [Date]) -> Int? {
        guard exceptions.windows.allSatisfy({ window in
            !exceptions.detached.contains {
                UndoPostState.sameInstant($0.slot, window.start) || UndoPostState.sameInstant($0.slot, window.end)
            }
        }) else { return nil }
        let generated = InstantSet(slotsListed)
        guard !inWindows(firstSlot, exceptions.windows) || generated.contains(firstSlot),
              exceptions.keptSlots.allSatisfy(generated.contains) else { return nil }
        return exceptions.detached.filter { !generated.contains($0.slot) }.count
    }

    /// The slots of the recreated series (`generated`) that undo must remove: inside the window
    /// and not the slot of an occurrence that existed and was not edited on its own. A detached
    /// occurrence's slot is not in `keptSlots`, so it is removed here and comes back as a one-off.
    /// Slots outside the window are left to the series' rule: they were never listed.
    /// Slots compare as instants, to the second (`UndoPostState.sameInstant`).
    /// #527: the kept slots are asked through an `InstantSet` (the same comparison, without a scan
    /// of them for every generated slot).
    static func surplusSlots(generated: [Date], exceptions: SeriesExceptions) -> [Date] {
        let kept = InstantSet(exceptions.keptSlots)
        return generated.filter { slot in
            SeriesExceptionsPlanner.inWindows(slot, exceptions.windows) && !kept.contains(slot)
        }
    }
}

/// Why restoring a series' exceptions stopped (#285). Every case but `rollbackFailed` means the
/// recreated series and anything created for the exceptions were deleted again, so nothing of the
/// restore is left and the undo can be retried. `rollbackFailed` means the compensating delete
/// itself failed: the series exists, with some exceptions applied.
///
/// `code` is the failed write's sanitized code (`SeriesExceptionsRestorer.failureCode`, #398):
/// `eventkit_error_<N>` for an EventKit error, otherwise the sanitizer's generic code. It is the
/// only part of the underlying error kept, so a failure that recurs on every retry can be told
/// from a passing one without an EventKit description (which can quote calendar data, #37)
/// reaching the text.
enum SeriesExceptionsRestoreError: Error, Equatable {
    /// A surplus slot could not be found among the recreated series' occurrences. Nothing was removed.
    case surplusUnresolved(Date)
    /// Removing the surplus occurrence at this slot failed.
    case removeFailed(Date, code: String)
    /// Recreating the occurrence edited on its own at this slot failed.
    case oneOffFailed(Date, code: String)
    /// The compensating delete failed after one of the above; `exclusionsApplied` surplus
    /// occurrences had been removed by then.
    case rollbackFailed(exclusionsApplied: Int)
    /// The recreated series was deleted again, but a one-off event created for an exception could
    /// not be removed: it remains in the calendar (round 2, C). `code` is the save's.
    case strayOneOffs(Date, code: String)
    /// #560: the recreated series does not match what the undo decided before writing for the edited record that
    /// collides with the series' first slot (the rule's expansion and the store disagree); it was deleted again, and
    /// nothing else had been written.
    case collisionUnresolved
    /// The recreated series was deleted again; a one-off whose save threw may or may not have been
    /// written and could not be removed, so it may remain. `code` is the save's.
    case oneOffMaybeLeft(Date, code: String)
}

/// A one-off save that threw after the store may have taken the write: the closure hands the
/// event back so the restore can clean it up (PR #318 verify B3), with the save's error so the
/// restore can name its code (#398). `@unchecked`: `OneOff` can be an `EKEvent`, and the error is thrown and caught
/// inside one restore, on the actor that owns the event.
struct SeriesExceptionsOneOffWriteFailed<OneOff>: Error, @unchecked Sendable {
    let possiblyWritten: OneOff
    let underlying: Error
}

/// The restore after undo recreated a series from its rules: remove the surplus slots, then
/// recreate the occurrences edited on their own as one-off events, all or nothing. EventKit is
/// behind closures (the `ExclusionExecutor` seam of #182), so the sequence is tested without it.
enum SeriesExceptionsRestorer {
    struct Outcome: Equatable {
        /// Surplus occurrences removed that were deleted on their own before the series delete.
        let stayedDeleted: Int
        /// Occurrences edited on their own that came back as one-off events.
        let oneOffs: Int
        /// The series' first occurrence was an exception (edited or deleted on its own) but the
        /// restored series keeps it from the rule: removing it would remove the series' anchor
        /// (#182 forbids excluding it; on iCloud the id stops resolving, #284).
        var firstOccurrenceKeptFromRule: Bool = false
        /// The recorded exceptions did not match the recreated series (empty listing, a recorded
        /// slot the series does not generate, or no slot at the series' own start), so none was
        /// applied and the series stands as the rules made it (round 2, B).
        var notApplied: Bool = false
        /// #560 fix round 4: with `notApplied`, the record was read through a stand-in (#326), so the series was
        /// recreated from its first remaining occurrence and the occurrences before that one stay deleted. Set by
        /// `SeriesExceptionsUndo.restore`, for the answer only.
        var recreatedFromStandIn: Bool = false
        /// #560 (strategy W): occurrences edited on their own whose record named the series' first slot, which the
        /// series' own first occurrence holds; they came back as one-off events at their start, with their edit (they
        /// are counted in `oneOffs` too). `stayedDeleted` leaves out one unaccounted slot for each, taken to be the slot it
        /// left; the record does not hold that slot, so the count can be off (`CollisionYield`'s known limits).
        var firstSlotOneOffs: Int = 0
        /// Verify r9 rows 1-2, r11 row 6: of the series counted in `firstSlotOneOffs`, those whose record holds other
        /// occurrences edited on their own. Each of those can make the count of occurrences deleted on their own one too low
        /// or one too high, and the record holds no own slot, so the answer hedges that count for them, with no direction
        /// (`UndoOperation.collisionOtherEditsHedge`).
        var firstSlotWithOtherEdits: Int = 0
    }

    /// The sanitized code of a failed write (#398): `eventkit_error_<N>`, `error_<domain>_<N>` for
    /// another NSError, otherwise `error_unknown`. `sanitize`, not `sanitizeForResponse`: for a
    /// trusted error the latter's "code" is the error's whole text. The one trusted error that can
    /// reach a one-off's creation is `undoCalendarMissing` (from `calendarNow`), a complete
    /// instruction to give the undo up; in the "(code)" slot of a text that says the restore was
    /// rolled back and can be retried, it would contradict that text. So only the code is kept.
    /// The description behind it goes to stderr for an operator (escaped and capped, through
    /// `writeFailureLog`, which logs untrusted errors only), never into the text (PR #405 verify).
    static func failureCode<OneOff>(_ error: Error, oneOff: OneOff.Type) -> String {
        let underlying = (error as? SeriesExceptionsOneOffWriteFailed<OneOff>)?.underlying ?? error
        _ = EventKitErrorSanitizer.writeFailureLog(handler: "undo", identifier: "series exceptions restore", error: underlying)
        return EventKitErrorSanitizer.sanitize(underlying).code
    }

    /// `generated` lists the recreated series' occurrences inside `exceptions.windows`, as
    /// EventKit expanded the rules; `seriesStart` is the start of the recreated series itself.
    /// `writingBack`: #560, `CollisionYield.decide` decided before the series was written that the edited record that
    /// collides with the series' first slot is written back as a one-off (strategy W).
    /// Throws `SeriesExceptionsRestoreError`.
    static func restore<Occurrence, OneOff>(
        exceptions: SeriesExceptions,
        seriesStart: Date,
        writingBack: Bool = false,
        generated: [(slot: Date, occurrence: Occurrence)],
        remove: (Occurrence) throws -> Void,
        createOneOff: (DetachedOccurrence) throws -> OneOff,
        removeOneOff: (OneOff) throws -> Void,
        rollbackSeries: () throws -> Void
    ) throws -> Outcome {
        // Nothing is removed or created unless the record and the recreated series describe the
        // same series: every recorded slot (kept and edited) is generated, and so is the series' own first slot.
        // #527: the generated slots are asked through a set, and an occurrence is found by its slot
        // through an index, instead of a scan of `generated` per slot. The comparison is
        // `UndoPostState.sameInstant` as before, and the index answers with the first entry of
        // `generated` at the slot, in its own order, as `first { }` did.
        let generatedSlots = generated.map(\.slot)
        let generatedSet = InstantSet(generatedSlots)
        let generatedIndex = InstantIndex(generatedSlots)
        func isGenerated(_ slot: Date) -> Bool { generatedSet.contains(slot) }
        // #319: the window may start after the series' first occurrence (a series begun more than a
        // few years before the delete), where the listing cannot show it; it is required only inside.
        let firstSlotChecked = SeriesExceptionsPlanner.inWindows(seriesStart, exceptions.windows)
        let matches = (!firstSlotChecked || isGenerated(seriesStart)) && exceptions.keptSlots.allSatisfy(isGenerated)
            && exceptions.detached.allSatisfy({ isGenerated($0.slot) })
        // The series' first occurrence is its anchor: never removed.
        func isAnchor(_ slot: Date) -> Bool { UndoPostState.sameInstant(seriesStart, slot) }
        // #560 (strategy W): the edited record that collides with the first slot is written back as a one-off at its
        // start, with its edit, through `createOneOff` as every other edited record is; the first occurrence stays as the
        // rule makes it; every slot the record does not account for is removed as on `main`, C's own slot among them
        // when the premise holds (`CollisionYield.premiseRefusal`, checked again below), so it is not counted as deleted
        // on its own. A write-back decided before the write takes precedence over the ordinary mismatch below: a
        // recreated series that lacks a recorded slot, no longer collides with one edited record, leaves no unaccounted
        // slot or fails a premise check is deleted again and the entry kept (the advance note promised the write-back),
        // instead of standing from its rules alone.
        let claiming = exceptions.claimingFirstSlot(seriesStart: seriesStart)
        func unresolved() throws -> Never {
            do { try rollbackSeries() } catch { throw SeriesExceptionsRestoreError.rollbackFailed(exclusionsApplied: 0) }
            throw SeriesExceptionsRestoreError.collisionUnresolved
        }
        let detachedSet = InstantSet(exceptions.detached.map(\.slot))
        let allSurplus = SeriesExceptionsPlanner.surplusSlots(generated: generatedSlots, exceptions: exceptions)
        let surplus = allSurplus.filter { !isAnchor($0) }
        let unaccountedSlots = surplus.filter { !detachedSet.contains($0) }
        let unaccounted = unaccountedSlots.count
        if writingBack {
            // Verify r7 row 2: the premise checks of the decision again, against the slots the recreated series has.
            guard matches, claiming.count == 1, unaccounted >= 1,
                  CollisionYield.premiseRefusal(exceptions, claiming: claiming, unaccounted: unaccountedSlots) == nil else { try unresolved() }
        }
        guard matches else { return Outcome(stayedDeleted: 0, oneOffs: 0, notApplied: true) }
        // A collision the decision before the write did not show (the recreated series starts elsewhere than recorded, or
        // the decision was `main`'s path while the store generates every recorded slot) is not restored either.
        if !claiming.isEmpty, !writingBack { try unresolved() }
        let applied = exceptions.detached
        // #659: a record whose recorded slot a plain occurrence also keeps is stale (two occurrences cannot share a rule
        // slot), so the occurrence left another slot, and that slot is among the unaccounted ones when the record shows it:
        // the occurrence starts at one of them (an occurrence only retitled starts at the slot it left). One unaccounted
        // slot is then taken as that slot and not counted as deleted on its own, each slot for one record at most. Where
        // the occurrence starts at no unaccounted slot the record cannot show which slot it left and the count is left as
        // it was. The record at the first slot is #560's (`writingBack`), counted above; its start is set aside first.
        let keptSet = InstantSet(exceptions.keptSlots)
        let unaccountedIndex = InstantIndex(unaccountedSlots)
        var taken = Set<Int>()
        func take(_ start: Date) -> Bool {
            guard let position = unaccountedIndex.firstPosition(sameInstantAs: start) else { return false }
            return taken.insert(position).inserted
        }
        if writingBack, let colliding = claiming.first { _ = take(colliding.snapshot.startDate) }
        let staleTaken = applied.filter { !isAnchor($0.slot) && keptSet.contains($0.slot) }.filter { take($0.snapshot.startDate) }.count
        // #665 (a): a stray (recorded outside the windows, starting inside them) is written back only when it starts at
        // an unaccounted slot not taken yet: then the slot it left is that slot, which the undo removes, so the one-off
        // stands where the occurrence stood and nothing is beside it. One that starts anywhere else is left to the rule
        // as before #665: the record cannot show the slot it left, and its recorded slot may be a true one outside the
        // windows, where the rule brings its own occurrence back (a one-off would then be one event too many). The anchor
        // is never unaccounted, so a stray that starts at the series' first slot is not written either.
        // The cross-model review of 2026-12-11, second pass: the recorded slot must also be EARLIER than the recreated
        // series' first slot. Such a slot is no slot of this series, so it is stale and the rule gives nothing there; a
        // recorded slot at or after the first slot may be a true one outside the windows (an occurrence of a later week
        // moved onto a vacated slot inside them), where the rule brings its own occurrence back beside the one-off. And
        // not for a record read through a stand-in: the delete may have left the occurrences before the stand-in (#662).
        // Third pass: and only when the series' first slot is inside the windows, so that every slot from the first on
        // is checked up to the windows' end; with the first slot before the windows, the slot the occurrence left may be
        // one the rule brings back there while its own edit moved it onto a vacated slot inside them.
        // #695 row 3, KNOWN LIMIT: with two windows and time between them (a rule that ends by count, deleted years
        // after its first occurrence) the slots in between were not judged, so the slot the occurrence left may be one
        // of those, which the rule brings back: the one-off is then one event too many. Leaving such a record's strays
        // to the rule was tried and taken out again (the cross-model review of 2026-12-11): the record cannot tell
        // that shape from an occurrence that was only retitled, which would then be removed and not written.
        let strays = exceptions.readThroughStandIn || !firstSlotChecked ? [] : exceptions.strays.filter {
            $0.slot < seriesStart && !isAnchor($0.slot) && take($0.snapshot.startDate)
        }
        let vacated = staleTaken + strays.count
        let oneOffsToCreate = (writingBack ? applied : applied.filter { !isAnchor($0.slot) }) + strays
        let firstKept = allSurplus.contains(where: isAnchor)
            || (!writingBack && applied.contains { isAnchor($0.slot) })

        var exclusionsApplied = 0
        // The executor reports which slot failed, not why; the removal's error is kept here (#398).
        var removeError: Error?
        do {
            exclusionsApplied = try ExclusionExecutor.run(
                dates: surplus,
                resolve: { slot in generatedIndex.firstPosition(sameInstantAs: slot).map { generated[$0].occurrence } },
                remove: { occurrence in
                    do { try remove(occurrence) } catch { removeError = error; throw error }
                },
                rollback: rollbackSeries).count
        } catch let error as ExclusionExecutionError {
            switch error {
            case .noOccurrence(let date): throw SeriesExceptionsRestoreError.surplusUnresolved(date)
            case .removeFailed(let date):
                let code = removeError.map { failureCode($0, oneOff: OneOff.self) } ?? "error_unknown"
                throw SeriesExceptionsRestoreError.removeFailed(date, code: code)
            case .rollbackFailed(let applied): throw SeriesExceptionsRestoreError.rollbackFailed(exclusionsApplied: applied.count)
            }
        }

        var created: [OneOff] = []
        let firstStray = oneOffsToCreate.count - strays.count
        for (position, detached) in oneOffsToCreate.enumerated() {
            do {
                created.append(try createOneOff(detached))
            } catch {
                // Cleaned up apart from the rest: a save that threw may or may not have written,
                // so a failure to remove it proves nothing (round 2, C).
                let uncertain = (error as? SeriesExceptionsOneOffWriteFailed<OneOff>)?.possiblyWritten
                // #665: the date the failure names. A stray's recorded slot is outside the windows and is not where it
                // is written; its start is.
                let writtenAt = position < firstStray ? detached.slot : detached.snapshot.startDate
                let code = failureCode(error, oneOff: OneOff.self)
                var confirmedCleaned = true
                for oneOff in created {
                    do { try removeOneOff(oneOff) } catch { confirmedCleaned = false }
                }
                var uncertainCleaned = true
                if let uncertain { do { try removeOneOff(uncertain) } catch { uncertainCleaned = false } }
                var seriesRemoved = true
                do { try rollbackSeries() } catch { seriesRemoved = false }
                if !seriesRemoved { throw SeriesExceptionsRestoreError.rollbackFailed(exclusionsApplied: exclusionsApplied) }
                if !confirmedCleaned { throw SeriesExceptionsRestoreError.strayOneOffs(writtenAt, code: code) }
                if !uncertainCleaned { throw SeriesExceptionsRestoreError.oneOffMaybeLeft(writtenAt, code: code) }
                throw SeriesExceptionsRestoreError.oneOffFailed(writtenAt, code: code)
            }
        }

        let stayedDeleted = max(0, unaccounted - (writingBack ? 1 : 0) - vacated)
        var outcome = Outcome(stayedDeleted: stayedDeleted, oneOffs: created.count, firstOccurrenceKeptFromRule: firstKept)
        outcome.firstSlotOneOffs = writingBack ? 1 : 0
        outcome.firstSlotWithOtherEdits = writingBack && exceptions.detached.count + exceptions.strays.count > 1 ? 1 : 0
        return outcome
    }
}

/// #321: what ties a deleted occurrence to its series: the series' identifiers and the slot the
/// series' rule gave the occurrence, not its (possibly edited) title and start.
struct OccurrenceOrigin: Equatable {
    let series: UndoPostState.OccurrenceIDs
    let slot: Date
    /// #321 r1: the occurrence was edited on its own before its delete (detached, or a `/RID=`
    /// identifier): a series that holds its slot holds it without that edit.
    var edited: Bool = false

    /// From an occurrence's identifiers: the series is the part before a `/RID=` suffix
    /// (`DetachedOccurrenceSpan.seriesIdentifier`), the slot the rule slot (`UndoPostState.ruleSlot`:
    /// the RID when there is one, otherwise `occurrenceDate`). Nil without either: nothing ties the
    /// occurrence to its series, and the guard cannot decide.
    static func of(eventIdentifier: String?, externalIdentifier: String?, occurrenceDate: Date?, isAllDay: Bool,
                   isDetached: Bool = false, zone: TimeZone = .current) -> OccurrenceOrigin? {
        guard let series = seriesIDs(eventIdentifier: eventIdentifier, externalIdentifier: externalIdentifier),
              let slot = UndoPostState.ruleSlot(eventIdentifier: eventIdentifier, externalIdentifier: externalIdentifier,
                                                occurrenceDate: occurrenceDate, isAllDay: isAllDay, zone: zone) else { return nil }
        let rid = UndoPostState.originalSlot(eventIdentifier: eventIdentifier, externalIdentifier: externalIdentifier, occurrenceDate: nil)
        return OccurrenceOrigin(series: series, slot: slot, edited: isDetached || rid != nil)
    }

    /// The identifiers of the series an occurrence belongs to: each without its `/RID=` suffix.
    /// Nil when neither is a non-empty identifier.
    static func seriesIDs(eventIdentifier: String?, externalIdentifier: String?) -> UndoPostState.OccurrenceIDs? {
        func base(_ id: String?) -> String? {
            guard let id, !id.isEmpty else { return nil }
            return DetachedOccurrenceSpan.seriesIdentifier(of: id) ?? id
        }
        let event = base(eventIdentifier), external = base(externalIdentifier)
        guard event != nil || external != nil else { return nil }
        return UndoPostState.OccurrenceIDs(eventIdentifier: event, externalIdentifier: external)
    }
}

/// #321: the series that undo recreated in this process, by the series they were recorded as. The
/// undo of a whole-series delete writes a new series with new identifiers, so an occurrence record
/// of the original series could not otherwise tell that series' occurrences from another's. Kept
/// in memory for the life of the server, as the undo history is; a fact once noted stays true.
struct SeriesRecreations {
    private var links: [(recorded: UndoPostState.OccurrenceIDs, recreated: UndoPostState.OccurrenceIDs)] = []

    mutating func note(_ recorded: UndoPostState.OccurrenceIDs, recreatedAs recreated: UndoPostState.OccurrenceIDs) {
        links.append((recorded, recreated))
    }

    /// #537: the distinct renames noted by `noteRename`, in the order they were first noted, at most
    /// `maxRenames` (the one noted first goes first; a rename noted again keeps its first place).
    /// Kept apart from the recreation links, so that `recreations(of:)` stays the walk `main` does and a
    /// rename can never hide a name it reaches. Dropping an old rename only drops names this table added.
    private(set) var renames: [SeriesRename] = []
    /// #537: a series renamed by every calendar change notes one rename per save; a server that runs for
    /// long keeps this many distinct renames, of all series together, by the order they were first noted.
    static let maxRenames = 512

    /// #537: a write of this server gave the same series a new identifier (an in-place move and its undo,
    /// or a whole-series calendar change by `update_event`: the writes `EventKitManager.noteSeriesRename`
    /// is called from). Noted as a rename from the old event identifier to the new event identifier and
    /// external identifier, each without its `/RID=` suffix, with the calendar the series is in after
    /// the save. Only for a series: an event with rules, detached, or whose new identifier carries
    /// `/RID=` (as `OccurrenceSlotGuard.holder` counts one); a one-off event holds no slot. Nothing is
    /// noted without a new identifier, for one `CalendarUndoManager.identifierChanged` does not count as
    /// a change, or when the same rename is already noted. The undo records keep the names they hold.
    mutating func noteRename(from old: String, to new: String?, externalIdentifier: String?, calendarIdentifier: String?,
                             hasRecurrenceRules: Bool, isDetached: Bool) {
        guard let new, CalendarUndoManager.identifierChanged(from: old, to: new),
              hasRecurrenceRules || isDetached || DetachedOccurrenceSpan.seriesIdentifier(of: new) != nil,
              let previous = OccurrenceOrigin.seriesIDs(eventIdentifier: old, externalIdentifier: nil)?.eventIdentifier,
              let renamed = OccurrenceOrigin.seriesIDs(eventIdentifier: new, externalIdentifier: externalIdentifier) else { return }
        let rename = SeriesRename(from: previous, to: SeriesAlias(ids: renamed, calendarIdentifier: calendarIdentifier))
        guard !renames.contains(rename) else { return }
        renames.append(rename)
        if renames.count > Self.maxRenames { renames.removeFirst(renames.count - Self.maxRenames) }
    }

    /// #653: every event identifier `series` has had in this process, its own first: along the recreations and the
    /// renames noted, by event identifier only, each without a `/RID=` part. Used to find where the series is now;
    /// a series that only shares a UID with it is not one of its names, and a recreation that kept the UID is.
    func eventIdentifiers(of series: UndoPostState.OccurrenceIDs) -> [String] {
        func base(_ id: String?) -> String? { OccurrenceOrigin.seriesIDs(eventIdentifier: id, externalIdentifier: nil)?.eventIdentifier }
        guard let own = base(series.eventIdentifier) else { return [] }
        var found = [own], next = 0
        while next < found.count {
            let id = found[next]
            next += 1
            let reached = links.filter { base($0.recorded.eventIdentifier) == id }.map(\.recreated.eventIdentifier)
                + renames.filter { $0.from == id }.map(\.to.ids.eventIdentifier)
            for name in reached.compactMap(base) where !found.contains(name) { found.append(name) }
        }
        return found
    }

    /// #537: the names `series` has under the renames noted, beyond those `recreations(of:)` gives
    /// (`main`'s walk, untouched, which may also reach a series that only shares a UID). This walk starts
    /// at the series' own event identifier and moves on only by event identifier: along a rename from
    /// that identifier, and along a recreation link whose recorded event identifier is that identifier
    /// (never by UID, so a shared UID does not lead to another series, as a seed or later). It returns only
    /// names reached through at least one rename: every rename met, also one back to an identifier
    /// already walked, with its own UID and calendar, and a series recreated after a rename by its event
    /// identifier alone. Each event identifier is walked from at most twice (before and after a rename).
    func aliases(of series: UndoPostState.OccurrenceIDs) -> [SeriesAlias] {
        struct Step: Hashable { let id: String; let renamed: Bool }
        var walked = Set<Step>(), frontier: [Step] = [], found: [SeriesAlias] = []
        func walk(_ id: String?, renamed: Bool) {
            guard let id, !id.isEmpty else { return }
            let step = Step(id: id, renamed: renamed)
            guard walked.insert(step).inserted else { return }
            frontier.append(step)
        }
        func emit(_ alias: SeriesAlias) {
            if !found.contains(alias) { found.append(alias) }
        }
        walk(series.eventIdentifier, renamed: false)
        while !frontier.isEmpty {
            let current = frontier.removeFirst()
            for rename in renames where rename.from == current.id {
                emit(rename.to)
                walk(rename.to.ids.eventIdentifier, renamed: true)
            }
            for link in links where link.recorded.eventIdentifier == current.id {
                guard let recreated = link.recreated.eventIdentifier, !recreated.isEmpty else { continue }
                if current.renamed {
                    emit(SeriesAlias(ids: .init(eventIdentifier: recreated, externalIdentifier: nil), calendarIdentifier: nil))
                }
                walk(recreated, renamed: current.renamed)
            }
        }
        return found
    }

    /// The series recreated from `series`, and from those in turn, in the order they were noted.
    func recreations(of series: UndoPostState.OccurrenceIDs) -> [UndoPostState.OccurrenceIDs] {
        var found: [UndoPostState.OccurrenceIDs] = []
        var frontier = [series]
        while let current = frontier.popLast() {
            for link in links where Self.sameSeries(link.recorded, current) {
                guard !Self.sameSeries(link.recreated, series), !found.contains(where: { Self.sameSeries($0, link.recreated) }) else { continue }
                found.append(link.recreated)
                frontier.append(link.recreated)
            }
        }
        return found
    }

    /// The same series: an equal non-empty event identifier or external identifier.
    static func sameSeries(_ a: UndoPostState.OccurrenceIDs, _ b: UndoPostState.OccurrenceIDs) -> Bool {
        func same(_ x: String?, _ y: String?) -> Bool { x.map { !$0.isEmpty && $0 == y } ?? false }
        return same(a.eventIdentifier, b.eventIdentifier) || same(a.externalIdentifier, b.externalIdentifier)
    }
}

/// #537: a series' new name after a rename this server made (`SeriesRecreations.noteRename`).
struct SeriesAlias: Equatable {
    let ids: UndoPostState.OccurrenceIDs
    /// The calendar the series was in after the rename; nil for a series recreated from a renamed one.
    let calendarIdentifier: String?

    /// The identifiers the check of #321 compares holders listed in `calendarIdentifier` with: the event
    /// identifier always; the external identifier only while the rename's event identifier is in that
    /// calendar, the one the rename was noted in, and still reads back with that external identifier
    /// (without `/RID=`). `place` reads where the event is now and its external identifier; nil when it
    /// is not found or cannot be read, which counts as not there. A UID ties events within one calendar;
    /// another calendar, or a series that came into this one after the renamed series left it or took
    /// another UID, can hold an unrelated series with it.
    func idsForCheck(listedIn calendarIdentifier: String, place: (String) -> EventPlace?) -> UndoPostState.OccurrenceIDs {
        let noted = self.calendarIdentifier.map { !$0.isEmpty && $0 == calendarIdentifier } ?? false
        let now = noted ? ids.eventIdentifier.flatMap(place) : nil
        let nowExternal = now?.externalIdentifier.map { DetachedOccurrenceSpan.seriesIdentifier(of: $0) ?? $0 }
        let stillThere = now?.calendarIdentifier == calendarIdentifier && nowExternal != nil && nowExternal == ids.externalIdentifier
        return .init(eventIdentifier: ids.eventIdentifier, externalIdentifier: stillThere ? ids.externalIdentifier : nil)
    }
}

/// #537: where an event is now, read at the check of #321 (`SeriesAlias.idsForCheck`).
struct EventPlace: Equatable {
    let calendarIdentifier: String
    let externalIdentifier: String?
    /// #653: whether the event reports recurrence rules. One that does not is a one-off event now, or an occurrence
    /// edited on its own, which does not show that its series is still there.
    var repeats = true

    /// #653: the calendars of `places` other than `calendarIdentifier` that hold the series, each once and in a fixed
    /// order, with the external identifiers found there (each without a `/RID=` part).
    static func others(_ places: [EventPlace], than calendarIdentifier: String) -> [(calendarIdentifier: String, externalIdentifiers: Set<String>)] {
        let elsewhere = Dictionary(grouping: places.filter { $0.repeats && $0.calendarIdentifier != calendarIdentifier }, by: \.calendarIdentifier)
        return elsewhere.sorted { $0.key < $1.key }.map { calendar, found in
            (calendar, Set(found.compactMap { OccurrenceOrigin.seriesIDs(eventIdentifier: nil, externalIdentifier: $0.externalIdentifier)?.externalIdentifier }))
        }
    }
}

/// #537: one rename: the old event identifier and the new name.
struct SeriesRename: Equatable {
    let from: String
    let to: SeriesAlias
}

/// #285: whether an occurrence delete's slot is already held by the recreated series. When a
/// whole-series delete is undone first, the series' rules bring every slot back, so undoing the
/// earlier delete of one occurrence would write a second event there.
enum OccurrenceSlotGuard {
    /// #321: an event listed at the slot: its identifiers and the slot its rule gave it.
    struct SeriesHolder: Equatable {
        let ids: UndoPostState.OccurrenceIDs
        let slot: Date
    }

    /// #321: true when one of `holders` is an occurrence of the recorded series, or of a series
    /// undo recreated from it (`recreated`), at the recorded rule slot (to the second). Tied by
    /// identifier (`UndoPostState.isOccurrence`), never by title: before #321 any recurring event
    /// with the title at that second held the slot, an unrelated series included, and an occurrence
    /// retitled or moved before its delete was compared by its edit. A one-off at the slot does not
    /// count: it is not what the series' restore brings back, and refusing to write beside it would
    /// hide a real second write.
    static func isHeld(_ origin: OccurrenceOrigin, recreatedAs recreated: [UndoPostState.OccurrenceIDs],
                       by holders: [SeriesHolder]) -> Bool {
        isHeld(origin.slot, by: holders, of: [origin.series] + recreated)
    }

    /// The comparison itself: a holder at `slot` that is an occurrence of a series under one of `names`.
    static func isHeld(_ slot: Date, by holders: [SeriesHolder], of names: [UndoPostState.OccurrenceIDs]) -> Bool {
        holders.contains { holder in
            UndoPostState.sameInstant(holder.slot, slot) && names.contains { UndoPostState.isOccurrence(holder.ids, of: $0) }
        }
    }

    /// The range the slot's holders are listed over: the slot for the occurrence's length (at
    /// least a minute) and a year (366 days) on each side, in one query (at most 1460 days for any
    /// occurrence up to two years long). PR #494 round 2: an EventKit query matches events by the
    /// time they show, so an occurrence of the series edited on its own and moved off its slot
    /// (`<series>/RID=<slot>`) was not listed at the slot alone, and the undo wrote a second event
    /// there. It is found by its rule slot anywhere within the year; one moved further is not seen,
    /// as in the capture (`SeriesExceptionsPlanner.listingRanges`).
    static func listingRange(slot: Date, length: TimeInterval) -> DateInterval {
        let margin: TimeInterval = 366 * 86_400
        return DateInterval(start: slot.addingTimeInterval(-margin), end: slot.addingTimeInterval(max(length, 60) + margin))
    }

    /// A holder from an event listed at the slot: its rule slot is `UndoPostState.ruleSlot` (the
    /// RID of an occurrence edited on its own, otherwise `occurrenceDate`), else its start.
    /// PR #494 round 5: nil for a plain one-off event (no rules of its own, not detached, no
    /// `/RID=`): only an occurrence of a recurring series holds a slot. A series that lost its rule
    /// but kept its identifier, with its one remaining event moved onto the slot, is no series; the
    /// guard before #321 required rules too. An occurrence edited on its own has no rules of its own
    /// (iCloud) but is detached, or carries `/RID=`, so it still counts.
    static func holder(eventIdentifier: String?, externalIdentifier: String?, occurrenceDate: Date?, isAllDay: Bool,
                       startDate: Date, hasRecurrenceRules: Bool, isDetached: Bool, zone: TimeZone = .current) -> SeriesHolder? {
        let hasSlotSuffix = UndoPostState.originalSlot(eventIdentifier: eventIdentifier, externalIdentifier: externalIdentifier,
                                                       occurrenceDate: nil) != nil
        guard hasRecurrenceRules || isDetached || hasSlotSuffix else { return nil }
        return SeriesHolder(ids: .init(eventIdentifier: eventIdentifier, externalIdentifier: externalIdentifier),
                     slot: UndoPostState.ruleSlot(eventIdentifier: eventIdentifier, externalIdentifier: externalIdentifier,
                                                  occurrenceDate: occurrenceDate, isAllDay: isAllDay, zone: zone) ?? startDate)
    }
}
