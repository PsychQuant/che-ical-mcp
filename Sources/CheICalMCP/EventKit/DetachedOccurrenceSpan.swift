import EventKit

/// #416: writes that take a span, addressed through the identifier of an occurrence that was edited
/// on its own. That identifier resolves to the occurrence object (`isDetached`; on iCloud
/// `<series>/RID=<seconds>`), which has no recurrence rules of its own. Measured on device (iCloud,
/// 2026-11-05, throwaway calendars) against `main` without these refusals, with a weekly series of 5:
///
/// | Occurrence (its own id) | `update_event` span `all` | `delete_event` / batch span `all` |
/// |---|---|---|
/// | middle, earlier ones remain | split; only it and the later ones updated | only it deleted, answered "all" |
/// | first | every occurrence updated, id kept | only it deleted, answered "all" |
/// | first left, first one deleted | every remaining one updated, new id | only it deleted, answered "all" |
/// | the only one left | it updated, new id | it deleted |
///
/// Refused, before anything is written, is what did something other than what the caller asked for:
/// update span `all` with an earlier occurrence left, delete span `all` with any other occurrence
/// left. These are the coordinator's defaults while the maintainer has not answered.
///
/// `update_event` with span `all` or `future` through such an identifier is an allowlist (PR #431
/// round 5): `allowedUpdateFields`, and `seriesTimeUpdateFields` while the occurrence still has the
/// series' time, length and day (#428), the fields measured field by field, and nothing else, so a
/// new parameter is refused until it is measured. What the measurements on weekly series of 5 showed,
/// comparing every occurrence's title, start, end, notes, location and alarms before and after:
///
/// - New `title`, `notes`, `location`: they reach the occurrences the span covers, and the
///   occurrence's other values stay on it. New `recurrence`: applied, no occurrence took this one's
///   title, notes or time.
/// - The same value as the occurrence holds: answered updated, and the others did not change. Only
///   what differs from the object is written through, which also explains `clear_recurrence`
///   (the object has no rules to clear) and the dates: `start_time` alone gave the others this
///   occurrence's length, `end_time` alone its time, `all_day` its weekday. So a repeated value is
///   refused (`sameValueReason`), and the rest are not allowed.
/// - A write that starts a new series from the occurrence (span `future` from a later one, span
///   `all` or `future` from the first left after the first was deleted) carries its own location
///   and alarms to the new series, even when only `title` was written; not its title, notes, time
///   or URL. The first occurrence, which starts no new series, carries nothing. So such a write is
///   refused while the occurrence holds values of its own (`OwnValues`), unless it writes `location`,
///   which replaces that one. Time zone, all-day and availability were not measured and count too.
/// - The dates and the rest of `seriesTimeUpdateFields` (#428, 2026-11-06), with the occurrence
///   edited only in title, notes, location or alarms, on weekly series at 10:00-11:00, one field per
///   call (or start_time with end_time), the dates only a new time of day on the same date:
///   `start_time`, `end_time`, `all_day: true` and alarms did
///   what they say from the first occurrence, from the first left and with span `future` from a
///   later one, on open-ended series too, and with a further edited occurrence, which kept what was
///   edited, except `all_day: true` from the first left and with span `future` (verify r7/r8: #471
///   refuses those saves, which it measured losing occurrences, and #428 refuses them first); `timezone`, `url` and
///   `structured_location` were run only from the first occurrence and with span `future` from a
///   later one, on series of 5 with no other edited occurrence. On a series that has started,
///   `timezone` is left to #478's check in the inner call, which refuses it from an occurrence that
///   has happened (measured through both routes after #478, 2026-11-08). That is
///   the closed list `seriesTimeAllowed` holds; every other shape is refused. `all_day: false` on an
///   all-day series gave the others another time and an extra occurrence, `clear_timezone` moved
///   them and `clear_recurrence` changed nothing, and `calendar_name` with span `future` moved the
///   whole series: refused. After a date write the occurrence's `/RID=` stays at its old slot
///   (2026-11-08), so `OwnValues.time` is true and later dates through it are refused.
/// - A new `days_of_week` is read from the occurrence's original day: from a first occurrence moved
///   to Wednesday, a rule on Wednesdays through its id left two occurrences on that day.
///
/// `occurrence_date` that is not this occurrence is refused with span `this` or `future`: it was
/// ignored, and the write started at the occurrence the id names.
///
/// Not refused:
/// - `update_event` span `future` with the allowed fields: it does what the span says, from this
///   occurrence on, and a split there is what the description says it does; `id_changed` reports it.
/// - span `this`, and `delete_event` span `future` (this occurrence and the later ones; from the
///   first occurrence, the whole series).
/// - `move_events_batch` span `all`: all occurrences moved and the identifier stayed, within one
///   iCloud account. Across accounts was not measured.
///
/// Sources: `/RID=` and `isDetached` were measured reliable on Google (#320), and these refusals ran
/// on iCloud only. On a source with no `/RID=`, which Exchange may be (not measured), the rest of the
/// series cannot be listed, so span `all` is refused with `unknownReason`, also for a one-off that
/// such a source reports as detached. On iCloud an occurrence past the scan, in a series that
/// reaches more than about five years from its start, gets `pastScanReason`, which names the
/// series' id: that route was run there, for an update and a delete.
///
/// The reasons are fixed strings: no EventKit text, no user input.
enum DetachedOccurrenceSpan {
    /// What an occurrence edited on its own carries after its series' identifier (iCloud; Google through EventKit).
    static let slotMarker = "/RID="

    /// What a write that starts a new series from this occurrence would have to deal with.
    struct OwnValues: Equatable {
        /// The series' first slot is not this occurrence's: it was deleted, so even span `all`
        /// saves what remains as a new series (#326).
        var firstSlotGone = false
        /// A location or place other than the series' (carried, measured).
        var location = false
        /// Alarms (carried, measured), or a time zone, an all-day flag, availability or coordinates
        /// of its own (not measured).
        var other = false
        /// Anything that puts it outside the shape #428 measured the dates in: a start other than its
        /// original slot, or a time of day, day of the week or length (both read in the event's zone,
        /// so a DST change is no length of its own), an all-day flag, time zone, URL, availability
        /// or coordinates other than an unedited occurrence's. What a date written through it would
        /// give the others. true when nothing can be compared. After a date was written through it
        /// this is true: its slot stays where it was (measured, iCloud 2026-11-08). The default is
        /// false, the shape measured: edited only in title, notes, location or alarms.
        var time = false
        /// Alarms other than the series': an alarm write through it was not measured then (whether
        /// a value it holds, or one it partly holds, reaches the others).
        var alarms = false
    }

    /// The facts of the series that decide whether `seriesTimeUpdateFields` were measured there
    /// (#428 verify). The defaults are the side that refuses.
    struct SeriesTimeFacts: Equatable {
        /// A timed series with one weekly rule every week, on at most one day and with no other
        /// filter: every measured row was such a series (`isMeasuredSeries`).
        var measuredRule = false
        /// The scan covers every slot of the series (`coversWholeSeries`) and every rule ends after a
        /// number of occurrences: the rows for timezone, url and structured_location, and for span
        /// future, were all on series of 5 (verify r4); an end date was not run.
        var hasEnd = false
        /// Another occurrence of the series is edited on its own: those three rows had none.
        var otherEdited = true
        /// The series' first slot is among the listed occurrences: the earliest listed slot is the
        /// series' first start (verify r2). Not `OwnValues.firstSlotGone`, which says whether this
        /// occurrence's own slot is the first, and is true for any later occurrence.
        var firstSlotPresent = false
    }

    /// What is left of the series around the occurrence. `nil` where one is taken means unknown.
    struct Neighbours: Equatable {
        /// An occurrence with an earlier slot: update span `all` would split the series. Exact: the
        /// scan starts at the series' start and holds this occurrence (`neighbours`).
        let earlierRemain: Bool
        /// Any other occurrence the call did not name, or a scan that cannot show there is none:
        /// delete span `all` would leave it.
        let othersRemain: Bool
        var own = OwnValues()
        /// Set apart from the slots, as `neighbours(of:)` reads only those (`seriesTimeFacts`).
        var seriesTime = SeriesTimeFacts()
        /// verify r6: with no earlier occurrence left, it starts after another occurrence's slot, or
        /// another shows a start before its start. Then a write from it with span 'all' or 'future' was
        /// not measured then; `earliestEdited` takes the series' id there neither.
        var movedPastOthers = false

        /// Whether a save from this occurrence starts a new series.
        var startsNewSeries: Bool { earlierRemain || own.firstSlotGone }
    }

    /// What a rule says about how far the series reaches.
    struct RuleExtent: Equatable {
        let endDate: Date?
        let occurrenceCount: Int
        let frequency: EKRecurrenceFrequency
        let interval: Int
        /// A filter that can leave a period with no occurrence: the 31st, January only, the 5th
        /// occurrence of a weekday in a month.
        let hasFilter: Bool
        /// Days of the week: a filter on a daily, monthly or yearly rule, but not on a weekly one,
        /// where every week holds them.
        let hasDaysOfTheWeek: Bool
        /// PR #494 round 2: how many days of the week the rule names (0 when none). Read only by
        /// the delete-undo window (`SeriesExceptionsPlanner.seriesEnd`); `lastPossibleSlot` does not
        /// use it, so the #442/#455 refusals keep their bound.
        let weekdayCount: Int

        init(_ rule: EKRecurrenceRule) {
            endDate = rule.recurrenceEnd?.endDate
            occurrenceCount = rule.recurrenceEnd?.occurrenceCount ?? 0
            frequency = rule.frequency
            interval = rule.interval
            hasFilter = rule.daysOfTheMonth != nil || rule.daysOfTheYear != nil || rule.weeksOfTheYear != nil
                || rule.monthsOfTheYear != nil || rule.setPositions != nil
            hasDaysOfTheWeek = rule.daysOfTheWeek != nil
            weekdayCount = rule.daysOfTheWeek?.count ?? 0
        }
    }

    /// The identifier names one occurrence: the object is detached, or the identifier carries a
    /// `/RID=` slot. `/RID=` was measured reliable on Google (#320); Exchange was not measured and
    /// may give none, so the object's `isDetached` is read too. #710: every refusal and undo record that asks whether
    /// an event is one occurrence of a series asks this; an occurrence with a `/RID=` that was not reported as
    /// detached counted as a one-off event in some of them.
    static func addressesOneOccurrence(identifier: String, isDetached: Bool) -> Bool {
        isDetached || identifier.contains(slotMarker)
    }

    /// The part of an occurrence's identifier before `/RID=`; nil without one, as nothing says what
    /// the series' identifier is then.
    static func seriesIdentifier(of identifier: String) -> String? {
        guard let range = identifier.range(of: slotMarker), range.lowerBound != identifier.startIndex else { return nil }
        return String(identifier[..<range.lowerBound])
    }

    /// The latest a rule can reach, or nil when that cannot be shown. With a count, each period
    /// holds at least one occurrence only without a filter, and a monthly or yearly rule also needs
    /// to start by the 28th, as later days skip short months. `calendar` is in the event's zone,
    /// where the rule runs: a Feb 29 read in another zone can show Feb 28.
    static func lastPossibleSlot(of rule: RuleExtent, firstStart: Date, calendar: Calendar) -> Date? {
        if let end = rule.endDate { return end }
        guard rule.occurrenceCount > 0, !rule.hasFilter else { return nil }
        let periods = rule.occurrenceCount * rule.interval
        switch rule.frequency {
        case .daily:
            return rule.hasDaysOfTheWeek ? nil : calendar.date(byAdding: .day, value: periods, to: firstStart)
        case .weekly:
            return calendar.date(byAdding: .day, value: 7 * periods, to: firstStart)
        case .monthly, .yearly:
            guard !rule.hasDaysOfTheWeek, calendar.component(.day, from: firstStart) <= 28 else { return nil }
            return calendar.date(byAdding: rule.frequency == .monthly ? .month : .year, value: periods, to: firstStart)
        @unknown default:
            return nil
        }
    }

    /// Whether a scan up to `scannedTo` can have listed every slot of the series. The scan is
    /// bounded (`UndoPostState.seriesScanWindow`), so listing nothing else shows nothing by itself.
    /// An occurrence edited to a time more than a year past the scan is not seen, as everywhere the
    /// scan is used.
    static func coversWholeSeries(rules: [RuleExtent], firstStart: Date, scannedTo: Date, calendar: Calendar) -> Bool {
        !rules.isEmpty && rules.allSatisfy { rule in
            lastPossibleSlot(of: rule, firstStart: firstStart, calendar: calendar).map { $0 <= scannedTo } ?? false
        }
    }

    /// `candidates` are the series' listed occurrences (`FirstRemainingOccurrence.Candidate`). By
    /// slot, not by the time it shows: a write with `.futureEvents` covers slots. nil when the
    /// occurrence itself is not among them: it lies past the scan, so the list says nothing about
    /// what is around it. `namedInTheCall`: identifiers the same `event_ids` call also deletes,
    /// which do not count as left behind.
    static func neighbours(of identifier: String, slot: Date, among candidates: [FirstRemainingOccurrence.Candidate],
                           coversWholeSeries: Bool, namedInTheCall: Set<String> = [], own: OwnValues = OwnValues(),
                           isAllDay: Bool = false, zone: TimeZone = .current) -> Neighbours? {
        guard let this = candidates.first(where: { $0.eventIdentifier == identifier }) else { return nil }
        let others = candidates.filter { $0.eventIdentifier != identifier }
        let unnamed = others.filter { !namedInTheCall.contains($0.eventIdentifier ?? "") }
        // verify r6: rule slots, as `slot` is one.
        let otherSlots = others.map { UndoPostState.ruleSlot(of: $0, isAllDay: isAllDay, zone: zone) }
        var known = Neighbours(earlierRemain: otherSlots.contains { $0 < slot },
                               othersRemain: !unnamed.isEmpty || !coversWholeSeries, own: own)
        known.movedPastOthers = !known.earlierRemain
            && ((otherSlots.min().map { this.start > $0 } ?? false) || others.contains { $0.start < this.start })
        return known
    }

    /// The refusal of `update_event` with span `all` or `future` through one occurrence, or nil
    /// when it goes ahead. `fields`: the keys of the call. `neighbours` is read only when the answer
    /// depends on it: it scans the series. Unknown comes first, as the other texts claim a series.
    static func updateRefusal(identifier: String, isDetached: Bool, wholeSeries: Bool, futureSpan: Bool = false,
                              fields: Set<String> = [], repeatsOccurrenceValue: Bool = false, writesLocation: Bool = false,
                              turnsTimed: Bool = false, datesStayOnTheDay: Bool = false,
                              neighbours: @autoclosure () throws -> Neighbours?) rethrows -> String? {
        guard wholeSeries || futureSpan, addressesOneOccurrence(identifier: identifier, isDetached: isDetached) else { return nil }
        guard let known = try neighbours() else {
            return unknownReason(identifier: identifier, span: wholeSeries ? "'all'" : "'future'", suffix: "Nothing was written.")
        }
        // verify r6: the first by slot, moved to start after another occurrence: not measured
        // (`earliestEdited` refuses the series' id there too). A split comes before the fields, so
        // the fields text does not offer what `updateReason` then refuses.
        if !known.earlierRemain, known.movedPastOthers { return movedFirstReason }
        if wholeSeries && known.earlierRemain { return updateReason }
        // A started series is left to #451's checks (`SeriesRuleWrite`), which run in the inner
        // `updateEvent` call on this occurrence's own id before anything is assigned; measured on
        // iCloud after #471 (2026-11-08) through the series' id and through the own id.
        // verify r5: after a deleted first occurrence, span all takes no rule (below), and the text says so.
        let firstDeleted = wholeSeries && !known.seriesTime.firstSlotPresent && !known.earlierRemain
        if turnsTimed || !refusedUpdateFields(fields, shape: known, datesStayOnTheDay: datesStayOnTheDay,
                                              futureSpan: !wholeSeries).isEmpty {
            return fieldsReason(wholeSeries: wholeSeries, firstDeleted: firstDeleted)
        }
        // verify r3/r4: span all after a deleted first occurrence saves from a later slot and starts
        // a new series, through the series' id or the first left's own id alike. Title, notes and
        // location were measured there; a rule was not.
        if firstDeleted, fields.contains("recurrence") {
            return firstLeftRecurrenceReason
        }
        if repeatsOccurrenceValue { return sameValueReason(wholeSeries: wholeSeries) }
        // With no other occurrence left there is nothing to carry to (measured: the only one left).
        let carried = known.startsNewSeries && known.othersRemain && carries(known.own, writesLocation: writesLocation)
        return carried ? carriedReason(wholeSeries: wholeSeries) : nil
    }

    /// `writesLocation`: a location is really written, not only a key with a value that is no text,
    /// which leaves the occurrence's own location to be carried.
    private static func carries(_ own: OwnValues, writesLocation: Bool) -> Bool {
        own.other || (own.location && !writesLocation)
    }

    /// The fields `update_event` writes with span `all` or `future` through one occurrence: what was
    /// measured field by field. Everything else is refused, a parameter added later included. The
    /// list holds top-level keys only: what is inside `recurrence` is not classified. `days_of_week`
    /// of any rule is checked against the original day (#454); only a weekly rule was measured.
    static let allowedUpdateFields: Set<String> = ["title", "notes", "location", "recurrence"]

    /// What also goes through in the shapes #428 measured, and only there (`seriesTimeAllowed`).
    /// `all_day` only as `true`: `turnsTimed`.
    static let seriesTimeUpdateFields: Set<String> = ["start_time", "end_time", "all_day", "timezone", "url",
                                                      "alarms_minutes_offsets", "structured_location"]

    /// Of `seriesTimeUpdateFields`, those measured only on a series with an end, from an occurrence
    /// whose series' first slot is still there, with no other occurrence edited on its own.
    static let seriesTimeFieldsOfTheFirstRows: Set<String> = ["timezone", "url", "structured_location"]

    /// The keys of `update_event` that say what to write to, and write nothing themselves.
    static let updateKeysThatWriteNothing: Set<String> = ["event_id", "span", "occurrence_date"]

    /// `shape` nil: nothing known about the series, and `seriesTimeUpdateFields` are refused.
    static func refusedUpdateFields(_ fields: Set<String>, shape: Neighbours? = nil, datesStayOnTheDay: Bool = false,
                                    futureSpan: Bool = false) -> Set<String> {
        let writing = fields.subtracting(updateKeysThatWriteNothing)
        let allowed = shape.map { seriesTimeAllowed(writing, in: $0, datesStayOnTheDay: datesStayOnTheDay, futureSpan: futureSpan) } ?? false
            ? allowedUpdateFields.union(seriesTimeUpdateFields) : allowedUpdateFields
        return writing.subtracting(allowed)
    }

    /// The closed list of what #428 measured (iCloud, weekly series of 5 at 10:00-11:00 and open-ended
    /// ones, 2026-11-06 and 2026-11-08), each row a call that wrote one field, or start_time with
    /// end_time, and nothing else; every start_time and end_time row a new time of day on the same
    /// date (verify r2): start_time, end_time, all_day true (not from the first left, verify r7, and
    /// not with span future, verify r8: #451 refuses it there, measured losing occurrences) and
    /// alarms from the first occurrence, from the first left after the first was deleted, with span
    /// future from a later
    /// one, on open-ended series and with a further edited occurrence; timezone, url and
    /// structured_location from the first occurrence and with span future from a later one, on a
    /// series of 5 with no other edited occurrence. In each the occurrence was edited only in title,
    /// notes, location or alarms. Anything else was not run and is refused: another rule, an all-day
    /// series, a pair other than start_time with end_time, a date beside title or recurrence.
    /// `datesStayOnTheDay`: every measured start_time and end_time row moved the time within the
    /// occurrence's own day (verify r2); a new day, a weekday included, was not run.
    static func seriesTimeAllowed(_ writing: Set<String>, in shape: Neighbours, datesStayOnTheDay: Bool = false, futureSpan: Bool = false) -> Bool {
        let time = writing.intersection(seriesTimeUpdateFields)
        guard !time.isEmpty, time == writing, time.count == 1 || time == ["start_time", "end_time"],
              shape.seriesTime.measuredRule, !shape.own.time else { return false }
        if !time.isDisjoint(with: ["start_time", "end_time"]), !datesStayOnTheDay { return false }
        if time.contains("alarms_minutes_offsets"), shape.own.alarms { return false }
        // verify r7: all_day from the first left after a deleted first saves from a later slot,
        // which #471 measured losing occurrences. A time zone on a started series is #478's check.
        if time.contains("all_day"), !shape.seriesTime.firstSlotPresent || futureSpan { return false }
        // verify r3: a place rewrites the location text, and no row had its own location then.
        if time.contains("structured_location"), shape.own.location { return false }
        let firstRow = shape.seriesTime.firstSlotPresent && shape.seriesTime.hasEnd && !shape.seriesTime.otherEdited
        if !time.isDisjoint(with: seriesTimeFieldsOfTheFirstRows) { return firstRow }
        // verify r4: span future was measured only from a later occurrence in that row.
        if futureSpan { return firstRow }
        return true
    }

    /// Whether a new start and end stay on the local dates of the occurrence's start and end, read
    /// in the event's zone: only a time of day changes. A start alone keeps the length, so its end
    /// is the new start plus that length. Nothing new: true.
    static func datesStayOnTheDay(newStart: Date?, newEnd: Date?, start: Date, end: Date, zone: TimeZone) -> Bool {
        let calendar = Calendar.gregorian(in: zone)
        let plannedEnd = newEnd ?? newStart.map { $0.addingTimeInterval(end.timeIntervalSince(start)) }
        let startStays = newStart.map { calendar.isDate($0, inSameDayAs: start) } ?? true
        let endStays = plannedEnd.map { calendar.isDate($0, inSameDayAs: end) } ?? true
        return startStays && endStays
    }

    /// The series' rules and all-day flag as `SeriesTimeFacts.measuredRule` reads them.
    static func isMeasuredSeries(isAllDay: Bool, rules: [EKRecurrenceRule]) -> Bool {
        guard !isAllDay, rules.count == 1, let rule = rules.first else { return false }
        return rule.frequency == .weekly && rule.interval == 1 && (rule.daysOfTheWeek?.count ?? 0) <= 1
            && rule.daysOfTheMonth == nil && rule.daysOfTheYear == nil && rule.weeksOfTheYear == nil
            && rule.monthsOfTheYear == nil && rule.setPositions == nil
    }

    /// `SeriesTimeFacts` from the same listing `neighbours(of:)` reads.
    static func seriesTimeFacts(of identifier: String, among candidates: [FirstRemainingOccurrence.Candidate],
                                coversWholeSeries: Bool, measuredRule: Bool, countBounded: Bool, firstStart: Date,
                                isAllDay: Bool = false, zone: TimeZone = .current) -> SeriesTimeFacts {
        // verify r5: rule slots, so an all-day /RID= is not taken for a deleted first slot.
        let earliest = candidates.map { UndoPostState.ruleSlot(of: $0, isAllDay: isAllDay, zone: zone) }.min()
        return SeriesTimeFacts(measuredRule: measuredRule, hasEnd: coversWholeSeries && countBounded,
                               otherEdited: candidates.contains { $0.eventIdentifier != identifier && $0.isDetached },
                               firstSlotPresent: earliest.map { UndoPostState.sameInstant($0, firstStart) } ?? false)
    }

    /// verify r7: a #451 refusal (`seriesWriteRefused`) reached through the series' id. Its texts
    /// name span 'future' with occurrence_date, which neither identifier offers in this shape.
    static func throughSeriesIDStartedRule(_ reason: String, allEdited: Bool = false) -> String {
        // verify r8: keep #451's cause and its other routes; replace only the sentences that name
        // span 'future' (with occurrence_date), once, by the routes this shape has.
        let single = allEdited
            ? "Through the series' identifier in this shape, single occurrences take the id list_events shows for each (it ends in /RID=...) with span 'this'; a write from a date on has no tested way yet."
            : "Through the series' identifier in this shape, single occurrences take span 'this' with occurrence_date; a write from a date on has no tested way yet."
        // verify r10: the inner call on the first occurrence already swapped the zone text's span
        // future sentence for the own-id one; the series' id names its own routes instead.
        if reason.contains(firstEditedNoZoneRoute) { return reason.replacingOccurrences(of: firstEditedNoZoneRoute, with: single) }
        return replacingSpanFutureSentence(in: reason, with: single)
    }

    /// verify r9/r10: the call addresses the first occurrence by slot through its own id (an edited
    /// occurrence with no earlier one left): the #428 shapes, where no identifier takes a time zone
    /// change from a later date on (the series' id refuses it as edited-before, and a later edited
    /// occurrence's own id with `otherEdited`). Title, notes, location and recurrence do have that
    /// route through a later edited occurrence's own id. This reads iCloud's model, where an edited
    /// occurrence has an id of its own (`/RID=`); Google and Exchange are the release gate's step.
    static func addressesFirstBySlot(_ neighbours: Neighbours?) -> Bool {
        neighbours.map { !$0.earlierRemain } ?? false
    }

    static let firstEditedNoZoneRoute = "In this shape, where the series' first occurrence was edited on its own (or deleted with the first one left edited on its own), no identifier takes a time zone change from a later date on yet; single occurrences take span 'this' on their own."

    /// verify r9: #478's zone text through that occurrence, with its span 'future' sentence replaced
    /// by `firstEditedNoZoneRoute`; the cause and the other routes stay.
    static func firstEditedOccurrenceRoute(_ reason: String) -> String {
        replacingSpanFutureSentence(in: reason, with: firstEditedNoZoneRoute)
    }

    /// The sentences of `reason` that name span 'future' replaced, once, by `replacement` (which
    /// ends in a full stop); `reason` unchanged when none does.
    static func replacingSpanFutureSentence(in reason: String, with replacement: String) -> String {
        var sentences: [String] = []
        var replaced = false
        for sentence in reason.components(separatedBy: ". ") {
            if sentence.contains("span 'future'") {
                if !replaced { sentences.append(String(replacement.dropLast())); replaced = true }
            } else {
                sentences.append(sentence)
            }
        }
        return replaced ? sentences.joined(separator: ". ") : reason
    }

    /// verify r6: `update_event` span 'all' or 'future' through the first occurrence by slot that was
    /// edited to start after another occurrence.
    static let movedFirstReason = "event_id names the occurrence that comes first in its recurring series by its original date, edited on its own to start after another occurrence, and a write from it with span 'all' or 'future' was not measured in that shape, so it is refused. Use span 'this' with occurrence_date for single occurrences. Nothing was written."

    /// verify r6: `delete_event` span 'future' there.
    static let movedFirstDeleteReason = "event_id names the occurrence that comes first in its recurring series by its original date, edited on its own to start after another occurrence, and a delete from it with span 'future' was not measured in that shape, so it is refused. Use span 'this' with occurrence_date for single occurrences. Nothing was deleted."

    static func movedFirstDeleteRefusal(identifier: String, isDetached: Bool, neighbours: @autoclosure () throws -> Neighbours?) rethrows -> String? {
        guard addressesOneOccurrence(identifier: identifier, isDetached: isDetached), let known = try neighbours() else { return nil }
        return !known.earlierRemain && known.movedPastOthers ? movedFirstDeleteReason : nil
    }

    /// #549: in a timed series with no time zone, `delete_event` with span 'future' through an
    /// occurrence edited on its own answered deleted, removed the later occurrences and left that
    /// occurrence (iCloud, 2026-11-13 and 14, edited in place and moved later). The server makes one
    /// remove there; what the store keeps is its own. Such an occurrence's `/RID=` holds an instant
    /// or its slot's wall-clock time written as UTC (#539), which cannot be told apart, so by the rule
    /// of #557 (PR #641) the delete is refused where the two readings are two instants: a timed
    /// occurrence with no time zone of its own whose digits give two instants on this Mac (usually
    /// because the offset at the wall-clock time they give is not 0; #652). With a zone of its own,
    /// all-day, where the two readings are one instant (as at offset 0 outside a daylight-saving
    /// change) or with no `/RID=` digits, it goes ahead as before.
    /// `eventIdentifier` and `externalIdentifier` are the resolved object's, the one removed, whose
    /// digits the store holds; `identifier` is the caller's. A series' identifier resolves to the
    /// series or to a stand-in, neither detached (`FirstRemainingOccurrence.pick` takes only an
    /// occurrence not edited on its own), so a call through it does not get here.
    static func floatingFollowingDeleteRefusal(identifier: String, isDetached: Bool, isAllDay: Bool, ownZone: TimeZone?,
                                               eventIdentifier: String?, externalIdentifier: String?,
                                               zone: TimeZone = .current) -> String? {
        readsTwoWays(identifier: identifier, isDetached: isDetached, isAllDay: isAllDay, ownZone: ownZone, eventIdentifier: eventIdentifier, externalIdentifier: externalIdentifier, zone: zone)
            ? floatingFollowingDeleteReason : nil
    }

    /// #550: `update_event` with span 'future' through such an occurrence. Its `/RID=` digits were
    /// the slot's wall-clock time written as UTC, and the later occurrences of the series moved to
    /// another day (iCloud, 2026-11-14, a Mac in Asia/Taipei, a title). The maintainer chose a refusal
    /// where the two readings disagree (Decision on #550), the condition of the delete. An occurrence
    /// that reads back with a time zone of its own is not refused: telling its digits apart needs
    /// placement on the rule's slots, left for a device run (#557).
    static func floatingFollowingUpdateRefusal(identifier: String, isDetached: Bool, isAllDay: Bool, ownZone: TimeZone?,
                                               eventIdentifier: String?, externalIdentifier: String?,
                                               zone: TimeZone = .current) -> String? {
        readsTwoWays(identifier: identifier, isDetached: isDetached, isAllDay: isAllDay, ownZone: ownZone, eventIdentifier: eventIdentifier, externalIdentifier: externalIdentifier, zone: zone)
            ? floatingFollowingUpdateReason : nil
    }

    /// The condition of #549 and #550: one occurrence, timed, with no time zone of its own, whose
    /// `/RID=` digits read as two different instants in `zone`. Read on the object that is removed or
    /// saved (PR #648 verify r2: fail closed), whatever rules it reports; where a call would not reach
    /// the store anyway (an occurrence with rules of its own and no `occurrence_date`), the call site
    /// lets that answer come first.
    static func readsTwoWays(identifier: String, isDetached: Bool, isAllDay: Bool, ownZone: TimeZone?,
                             eventIdentifier: String?, externalIdentifier: String?, zone: TimeZone) -> Bool {
        guard addressesOneOccurrence(identifier: identifier, isDetached: isDetached), !isAllDay, ownZone == nil,
              let rid = UndoPostState.originalSlot(eventIdentifier: eventIdentifier, externalIdentifier: externalIdentifier, occurrenceDate: nil)
        else { return false }
        return UndoPostState.wallClockReading(ofRID: rid, isAllDay: false, zone: zone) != nil
    }

    /// PR #648 verify r3: the refusals of #549 and #550 say what is refused and why, the tool and span
    /// for one occurrence, and Calendar for the series or the part from an occurrence on. No route
    /// through the series' identifier and no date the caller would have to work out: each such route
    /// had an edge that was not measured (three verify rounds). The day shift is #550's measurement,
    /// in a series that got its time zone after the occurrence was edited; in a series with no time
    /// zone the one update measured (gate cell 8, A2) was not seen to move a day. The update text does
    /// not name move_events_batch for the calendar_name route: within one account that route needs an
    /// occurrence_dates day the caller would have to work out (PR #648 r3); leaving the tool unnamed is
    /// the maintainer's decision on #667.
    static let floatingFollowingUpdateReason = "This update goes with span 'future' through an occurrence of a recurring series that was edited on its own, is timed and has no time zone of its own, and whose /RID= reads as two different times on this Mac (as an instant, or as its original wall-clock time written as UTC, #539), so this server cannot tell from which occurrence that update would start. Through such an identifier, in a series that got its time zone after the occurrence was edited, a span 'future' update moved the later occurrences of the series to another day (#550, measured on iCloud), so it is refused. To change this occurrence only, use update_event with span 'this' through its identifier; where the store reports this occurrence as edited on its own, span 'this' here refuses a recurrence rule or clear_recurrence, making this timed occurrence all-day (#564), and a calendar_name other than its current calendar, each with an answer of its own, and this text does not repeat the routes the answers for a rule and for a calendar_name give, as neither was measured for such an occurrence: the first goes through the series' identifier, and the second, within one account, copies this occurrence out of the series as a single event (across accounts it gives routes for the whole series). To change the series, or the part of it from an occurrence on, use Calendar. Nothing was written."

    static let floatingFollowingDeleteReason = "This delete goes with span 'future' through an occurrence of a recurring series that was edited on its own, is timed and has no time zone of its own, and whose /RID= reads as two different times on this Mac (as an instant, or as its original wall-clock time written as UTC, #539). In that shape such a delete answered deleted while that occurrence itself stayed (#549, measured on iCloud for an occurrence edited in place and for one moved later), so it is refused. To delete this occurrence only, use delete_event with span 'this' through its identifier; an undo brings it back as a one-off event. To delete the series, or the part of it from an occurrence on, use Calendar. Nothing was deleted."


    /// PR #648 verify (LOW 4, r2): the #549 refusal reached through the series' identifier with span
    /// 'all' (#428 for delete_event, #436 for a delete_events_batch row), which goes through the
    /// series' first occurrence edited on its own, or, after the first occurrence was deleted, through
    /// the earliest one left (`firstDeleted`). No multi-step route through this tool is offered (r2,
    /// r3): delete_event with span 'this' for one occurrence, named as the tool even on a batch row,
    /// which takes no occurrence_date, and Calendar for the series.
    static func floatingThroughSeriesDeleteReason(batch: Bool, firstDeleted: Bool) -> String {
        let which = firstDeleted
            ? "This series' first occurrence was deleted and the earliest one left was edited on its own"
            : "This series' first occurrence was edited on its own"
        return "\(which), so span 'all' through the series' identifier would delete the series with span 'future' from that occurrence; that occurrence is timed, has no time zone of its own, and its /RID= reads as two different times on this Mac (as an instant, or as its original wall-clock time written as UTC, #539). In that shape such a delete answered deleted while that occurrence itself stayed (#549, measured on iCloud for an occurrence edited in place and for one moved later), so it is refused. To delete one occurrence, use delete_event with span 'this' (through its own identifier, the id list_events shows for it, for one edited on its own; through the series' identifier with its occurrence_date for the others); an undo brings it back as a one-off event. To delete the series, use Calendar. \(batch ? "This row deleted nothing." : "Nothing was deleted.")"
    }

    /// verify r4 (#454 merge): a new days_of_week through an occurrence's own id is read against
    /// its original day, before the exemptions that read the series' stored rule.
    static func refusesRecurrenceDay(originalWeekday: Int?, requestedDays: [Int]?) -> Bool {
        guard let originalWeekday, let requestedDays, !requestedDays.isEmpty else { return false }
        return !requestedDays.contains(originalWeekday)
    }

    /// Whether the call writes a value the occurrence already holds. EventKit writes through what
    /// differs from the object, so that value reaches no other occurrence (measured). nil and empty
    /// text are the same, as in `UndoPostState.differsFromSeries`.
    static func repeatsOccurrenceValue(title: String?, notes: String?, location: String?,
                                       occurrenceTitle: String?, occurrenceNotes: String?, occurrenceLocation: String?) -> Bool {
        func same(_ new: String?, _ held: String?) -> Bool { new.map { $0 == (held ?? "") } ?? false }
        return same(title, occurrenceTitle) || same(notes, occurrenceNotes) || same(location, occurrenceLocation)
    }

    /// An update resolved to an edited occurrence by `occurrence_date`, on a source where that
    /// occurrence keeps the series' identifier. iCloud and Google cannot get here: `findOccurrence`
    /// needs the identifier, and there an edited occurrence has its own (Google measured through
    /// EventKit, #320), so that call is refused earlier with the occurrence's identifier when the
    /// occurrence starts on that day; asked for by a day it was moved off, it is not selected and
    /// the call answers for what starts on that day (#532, `EditedOccurrenceAddress`). No source that keeps the series' identifier was measured:
    /// Exchange may be one. The save would be the same as through the occurrence's own id, so the
    /// same checks run. Whether it starts a new series is not known there, so it counts as doing
    /// so; `own` nil, nothing to compare with, counts as holding values of its own.
    static func resolvedOccurrenceRefusal(addressedByItsOwnId: Bool, resolvedIsDetached: Bool, futureSpan: Bool, fields: Set<String>,
                                          repeatsOccurrenceValue: Bool, writesLocation: Bool,
                                          own: @autoclosure () -> OwnValues?) -> String? {
        guard !addressedByItsOwnId, resolvedIsDetached, futureSpan else { return nil }
        if !refusedUpdateFields(fields).isEmpty { return fieldsReason(wholeSeries: false) }
        if repeatsOccurrenceValue { return sameValueReason(wholeSeries: false) }
        guard let known = own(), !carries(known, writesLocation: writesLocation) else { return carriedReason(wholeSeries: false) }
        return nil
    }

    /// The day a new `days_of_week` is read against through one occurrence: its original one, as
    /// the rule runs from there. nil elsewhere, where the planned or shown start is read.
    static func originalDay(identifier: String, isDetached: Bool, wholeSeries: Bool, futureSpan: Bool,
                            externalIdentifier: String?, occurrenceDate: Date?, isAllDay: Bool, zone: TimeZone = .current) -> Date? {
        guard wholeSeries || futureSpan, addressesOneOccurrence(identifier: identifier, isDetached: isDetached) else { return nil }
        return UndoPostState.ruleSlot(eventIdentifier: identifier, externalIdentifier: externalIdentifier,
                                      occurrenceDate: occurrenceDate, isAllDay: isAllDay, zone: zone)
    }

    /// #557: the days `originalDay` is checked on. An occurrence that has no time zone of its own may
    /// carry the wall-clock reading of its slot in its `/RID=` (edited while its series had none, #539),
    /// and which reading is the slot cannot be told, so for such a timed occurrence both readings are
    /// returned when they differ, and a check passes only if it passes on each. Otherwise
    /// `originalDay` alone, or nothing where it is nil.
    static func originalDays(identifier: String, isDetached: Bool, wholeSeries: Bool, futureSpan: Bool,
                             externalIdentifier: String?, occurrenceDate: Date?, isAllDay: Bool, ownZone: TimeZone?,
                             zone: TimeZone = .current) -> [Date] {
        guard let first = originalDay(identifier: identifier, isDetached: isDetached, wholeSeries: wholeSeries, futureSpan: futureSpan,
                                      externalIdentifier: externalIdentifier, occurrenceDate: occurrenceDate, isAllDay: isAllDay,
                                      zone: zone) else { return [] }
        guard ownZone == nil,
              let rid = UndoPostState.originalSlot(eventIdentifier: identifier, externalIdentifier: externalIdentifier, occurrenceDate: nil),
              let wall = UndoPostState.wallClockReading(ofRID: rid, isAllDay: isAllDay, zone: zone) else { return [first] }
        return [first, wall]
    }

    /// The refusal of `delete_event` / `delete_events_batch` with span `all` through one occurrence:
    /// with another one left, or with nothing known about the rest of the series.
    static func seriesDeleteRefusal(identifier: String, isDetached: Bool, batch: Bool,
                                    neighbours: @autoclosure () throws -> Neighbours?) rethrows -> String? {
        guard addressesOneOccurrence(identifier: identifier, isDetached: isDetached) else { return nil }
        guard let known = try neighbours() else {
            return unknownReason(identifier: identifier, span: "'all'", suffix: batch ? "This row deleted nothing." : "Nothing was deleted.", deleting: true)
        }
        guard known.othersRemain else { return nil }
        return batch ? seriesDeleteBatchReason : seriesDeleteReason
    }

    /// An `occurrence_date` that is not the occurrence the identifier names. Span `all` takes no
    /// occurrence.
    static func refusesOccurrenceDate(identifier: String, isDetached: Bool, wholeSeries: Bool, hasOccurrenceDate: Bool,
                                      matches: @autoclosure () -> Bool) -> Bool {
        guard !wholeSeries, hasOccurrenceDate, addressesOneOccurrence(identifier: identifier, isDetached: isDetached) else { return false }
        return !matches()
    }

    /// The way to the whole series. It is not the series' identifier alone: that reaches the first
    /// occurrence edited on its own and still at its original time only for `update_event` span
    /// `all` and `delete_event` span `all` (#428). By the original date because the check compares
    /// slots and an edited occurrence can show another time. For a series whose first occurrence was
    /// deleted, an update takes this route only if the first occurrence left was edited on its own:
    /// unedited, the id resolves through the stand-in, which refuses a whole-series update (#326),
    /// measured. A delete takes it either way.
    private static let firstOccurrenceRoute = "the id list_events shows for the occurrence that comes first in the series (by its original date, not a time it was moved to)"

    static let updateReason = "event_id names one occurrence of a recurring series, edited on its own, and span 'all' through it would split the series here: the earlier occurrences would stay in the old series, not updated. To update the whole series, use \(firstOccurrenceRoute) with span 'all'. If that is refused, \(noTestedWay). Where that first occurrence is timed, has no time zone of its own and its /RID= reads as two different times on this Mac, span 'all' through it makes the save that #550 refuses with span 'future'; this check does not refuse it, and that was not measured, so use Calendar for that series. To update from this occurrence on, use span 'future', which ends the series here and starts a new one with a new identifier (refused where this occurrence is timed, has no time zone of its own and its /RID= reads as two different times on this Mac, #550; use Calendar there). To edit one occurrence, use span 'this'. Nothing was written."

    private static let seriesDeleteRoute = "To delete the whole series, use \(firstOccurrenceRoute), with span 'all' when that id has no /RID=… part and span 'future' when it has one (a delete with span 'future' from an edited occurrence cannot be undone). Where that occurrence is timed, has no time zone of its own and its /RID= reads as two different times on this Mac, delete_event refuses that span 'future' delete (#549), and delete_events_batch with span 'future' has no such guard yet, so do not use it there (#647); use Calendar for that series. To delete this occurrence only, use span 'this'."

    static let seriesDeleteReason = "event_id names one occurrence of a recurring series, edited on its own, and span 'all' through it would delete only this occurrence, not the series. \(seriesDeleteRoute) Nothing was deleted."

    /// `seriesDeleteReason` as a `delete_events_batch` row: the other rows may have been deleted.
    static let seriesDeleteBatchReason = "This identifier names one occurrence of a recurring series, edited on its own, and span 'all' through it would delete only this occurrence, not the series. \(seriesDeleteRoute) This row deleted nothing."

    /// Nothing is known about what the span would do. With no `/RID=` the routes of the other
    /// reasons would loop, as the first occurrence's id looks the same. With one, the occurrence
    /// lies past the scan, and the series' id is known: `pastScanReason`.
    static func unknownReason(identifier: String, span: String, suffix: String, deleting: Bool = false) -> String {
        if seriesIdentifier(of: identifier) != nil { return pastScanReason(span: span, suffix: suffix, deleting: deleting) }
        return "This identifier is reported as one occurrence edited on its own, and the rest of its series cannot be listed from it, so span \(span) cannot be shown to do what it says. Use span 'this' on this occurrence, which also does what span \(span) would if this is a single event reported wrongly. \(suffix)"
    }

    /// Run on a weekly series started about seven years ago, the occurrence edited this year: the
    /// series' id with span `all` took a location and a start and deleted the series.
    static func pastScanReason(span: String, suffix: String, deleting: Bool = false) -> String {
        let way = deleting ? seriesDeleteRoute
            : "Use the id list_events shows for an occurrence that was not edited on its own, with span 'all', for the whole series. If that is refused, \(noTestedWay)."
        return "This identifier names one occurrence of a recurring series, edited on its own, and it lies past what can be listed of the series, about five years from its start, so span \(span) cannot be shown to do what it says. \(way) \(suffix)"
    }

    /// The end of every update route that has no tested way: the series' id with span `future`, or
    /// for a field or shape outside `seriesTimeAllowed`, when the first occurrence was edited at its
    /// original start, or deleted with the first left edited (`FirstRemainingOccurrence.pick`).
    /// It says no more than that on purpose. Each longer version was false for some field: span
    /// `this` does not take `recurrence` or `clear_recurrence` there, and `move_events_batch` takes
    /// a calendar.
    private static let noTestedWay = "this shape has no tested way yet"

    /// How `otherRoute` ends. Read by `EditedOccurrenceAddress` (#532) too, after the same route.
    static let ifThatIdIsRefused = "If that id is refused, \(noTestedWay)."

    /// The way around every refusal of `update_event` below, as run on a device (before #478, which
    /// now refuses timezone and clear_timezone from an occurrence that has happened): with span `all` the
    /// series' id took `start_time`, `end_time`, `timezone`, `url`, alarms, `structured_location`,
    /// `clear_recurrence`, `calendar_name` of the same account, and a value the occurrence holds,
    /// with an edited occurrence present; with span `future` from the next occurrence it took the
    /// same except `clear_recurrence`, `calendar_name` and `all_day` (#451). Span `this` on each
    /// occurrence works through either id. `all_day` adds an occurrence (#442), `clear_timezone`
    /// drops the last occurrence of a series with a count (#455), and a calendar of another account
    /// was not run.
    private static func otherRoute(wholeSeries: Bool) -> String {
        if wholeSeries {
            return "Use the id list_events shows for an occurrence that was not edited on its own, with span 'all'. Occurrences edited on their own keep what was edited, so they may need span 'this' after that. \(ifThatIdIsRefused)"
        }
        return "Use span 'this' on this occurrence, and \(laterOccurrencesRoute). \(ifThatIdIsRefused)"
    }

    /// The way to the occurrences after one that was edited on its own, with span `future`: part of
    /// `otherRoute(wholeSeries: false)`, and read by `EditedOccurrenceAddress` (#532) for the refusal
    /// of a span `future` update that named the series' identifier and that occurrence's day, so the
    /// two refusals name the same route and cannot come apart.
    static let laterOccurrencesRoute = "for the later ones the id list_events shows for the next occurrence that was not edited on its own, with its occurrence_date and span 'future'"

    /// "This call reaches": the series' identifier can get here too (#428).
    private static func opening(_ wholeSeries: Bool) -> String {
        "This call reaches one occurrence of a recurring series, edited on its own, and with span \(wholeSeries ? "'all'" : "'future'") through it"
    }

    /// `seriesTimeAllowed` in words (#428 verify r1): only the rows that were run.
    static let measuredDateRows = "Others were measured only in a timed series repeating weekly, every week, on at most one day, each in a call of its own with nothing else written (start_time with end_time may go together), with the occurrence at its original start and differing from an occurrence not edited on its own only in title, notes, location or alarms: start_time and end_time only as a new time of day, the start and the end staying on the dates they are on, all_day true only with span all while the series' first occurrence is still there, and alarms while it has the series' alarms; timezone, url and structured_location only in a series that ends after a number of occurrences, whose first occurrence is still there and which has no other occurrence edited on its own, and structured_location only while the occurrence has the series' location; with span future every one of these fields needs that series too. all_day true has no way back through this id: all_day false is refused, and so are dates on an all-day series. After a date was written through it, the occurrence no longer starts at its original time, so later dates through it are refused."

    /// verify r2: the refusal of `update_event` span 'all' that named the series' id and went through
    /// its first occurrence edited on its own (#428). The texts above speak to a caller who named
    /// the occurrence, and some send it back to the series' id; this one names the cause and only
    /// routes that exist from there.
    static func throughSeriesID(_ reason: String, allEdited: Bool = false, firstDeleted: Bool = false) -> String {
        let cause: String
        if reason == fieldsReason(wholeSeries: true) || reason == fieldsReason(wholeSeries: true, firstDeleted: true) {
            // verify r4: after a deleted first occurrence a rule is refused there too.
            let plain = firstDeleted ? "title, notes and location" : "title, notes, location and recurrence"
            cause = "Through it \(plain) can be written. \(measuredDateRows) This call wrote a field or combination outside that."
        } else if reason == sameValueReason(wholeSeries: true) {
            cause = "This call wrote a title, notes or location that occurrence already holds, which would reach no other occurrence; leave that field out if it is not meant to change."
        } else if reason == carriedReason(wholeSeries: true) {
            cause = "This call would start a new series from that occurrence, and the new series would take values the occurrence holds on its own, such as its location or alarms."
        } else if reason == recurrenceDayReason {
            cause = "days_of_week does not hold the day of the week of that occurrence's original date, the day the series runs from. Add that day, or leave days_of_week out."
        } else if reason == firstLeftRecurrenceReason {
            cause = "The series' first occurrence was deleted, so the save would start a new series from that occurrence, a later slot, and a new recurrence is refused there: it was not measured, and a count written from a later slot came out short (#443). Title, notes and location can be written."
        } else {
            cause = "The rest of the series could not be shown to be covered by this call."
        }
        // verify r3: with every remaining occurrence edited, the series' id reaches none of them with
        // occurrence_date (#335 item 1).
        let single = allEdited
            ? "Single occurrences take the id list_events shows for each (it ends in /RID=...) with span 'this';"
            : "Single occurrences take span 'this' with occurrence_date;"
        return "event_id is the series' identifier, and the occurrence that comes first in this series was edited on its own, so update_event with span 'all' went through that occurrence, and the write was refused there. \(cause) \(single) other whole-series writes have no tested way in this shape yet. Nothing was written."
    }

    /// verify r3: `recurrence` through the series' id after its first occurrence was deleted
    /// (`updateRefusal`). Reported through `throughSeriesID`.
    static let firstLeftRecurrenceReason = "This identifier names the first occurrence left of a recurring series whose first occurrence was deleted, edited on its own, and a new recurrence with span 'all' through it is refused: the save would start a new series from a later slot, which was not measured with a rule for span 'all' (a count from a later slot came out short, #443). Title, notes and location can be written. Nothing was written."

    /// #478: on a series that has started, timezone and clear_timezone through the series' id are
    /// refused from an occurrence that has happened; the measured way for timezone is span future
    /// from an occurrence still to come.
    private static let startedZone = "On a series that has started, timezone and clear_timezone are refused from an occurrence that has happened (#478); timezone can change with span 'future' from an occurrence that has not happened yet, except where the series' first occurrence was edited on its own, or deleted with the first one left edited on its own: no identifier takes that route there yet."

    /// What the way through the next unedited occurrence with span `future` (`laterOccurrencesRoute`)
    /// leaves out. Read by `EditedOccurrenceAddress` (#532) too, so that refusal does not read as a
    /// route for every field.
    static let laterOccurrencesLimits = "That way leaves out all_day, clear_recurrence and calendar_name, which do not stay within the later occurrences, and clear_timezone, which was not tried."

    /// Everything `refusedUpdateFields` refuses.
    static func fieldsReason(wholeSeries: Bool, firstDeleted: Bool = false) -> String {
        let limits = wholeSeries
            ? "That id leaves out all_day, which brings an edited occurrence's original slot back as an extra occurrence, clear_timezone, which drops the last occurrence of a series with a count, and a calendar of another account, which was not tried; clear_recurrence there leaves one event at the series' first date, without the edited occurrences. For a calendar of the same account, move_events_batch with span 'all' moves the whole series."
            : laterOccurrencesLimits
        let plain = firstDeleted ? "title, notes and location" : "title, notes, location and recurrence"
        return "\(opening(wholeSeries)) \(plain) can be written. \(measuredDateRows) Any other field or combination is refused, even one that changes nothing. Leave the others out. To write them: \(otherRoute(wholeSeries: wholeSeries)) \(limits) \(startedZone) Nothing was written."
    }

    /// A value the occurrence already holds would answer updated and reach no other occurrence.
    static func sameValueReason(wholeSeries: Bool) -> String {
        "\(opening(wholeSeries)) a title, notes or location equal to what this occurrence already holds reaches no other occurrence, though the call would answer updated. Leave that field out if it is not meant to change. Otherwise: \(otherRoute(wholeSeries: wholeSeries)) Nothing was written."
    }

    /// A new series started from the occurrence takes its own location and alarms.
    static func carriedReason(wholeSeries: Bool) -> String {
        "\(opening(wholeSeries)) this call would start a new series from this occurrence, and that series would take values this occurrence holds on its own, such as its location or alarms. \(otherRoute(wholeSeries: wholeSeries)) Nothing was written."
    }

    /// A rule's day against the occurrence's original day, not the day it shows: through its id the
    /// new rule runs from the original one, and a rule on the shown day left two occurrences there.
    static let recurrenceDayReason = "event_id names one occurrence of a recurring series, edited on its own, and days_of_week does not hold the day of the week of its original date, the day the series runs from. Add that day, or leave days_of_week out. Nothing was written."

    /// #442: `all_day` changed on a whole series with an occurrence edited on its own, through the
    /// series' object. Measured on iCloud with `all_day: true`: every shape of edit brought that
    /// occurrence's original slot back as an extra occurrence, answered `updated`. `all_day: false`
    /// was not measured and counts too. `hasEditedOccurrence` is read only when the answer depends
    /// on it: it scans the series, about five years from its start.
    /// Cluster verify r3 (LOW): not when the same call clears the rule, which leaves one event.
    static func refusesAllDayChange(wholeSeries: Bool, hasRules: Bool, requested: Bool?, current: Bool,
                                    clearingRecurrence: Bool = false,
                                    hasEditedOccurrence: @autoclosure () -> Bool) -> Bool {
        guard wholeSeries, hasRules, !clearingRecurrence, let requested, requested != current else { return false }
        return hasEditedOccurrence()
    }

    /// #442 (cluster verify r3): an edited occurrence cannot be ruled out whenever the scan does
    /// not cover the whole series (open-ended, or ending past what the scan lists): one edited past
    /// the scan is not seen, and the write still reaches it. Fail closed, whatever the series' age.
    static func editedOccurrenceUnknown(coversWholeSeries: Bool) -> Bool {
        !coversWholeSeries
    }

    static let allDayUnknownReason = "The scan cannot show where this series ends (no end, an end past about five years from its start, or a count whose last occurrence cannot be worked out), so an occurrence edited on its own cannot be ruled out, and changing all_day for the whole series brought such an occurrence's original slot back as an extra occurrence. Nothing was written."

    static let allDayUnlistedReason = "This series' occurrences could not be listed, so an occurrence edited on its own cannot be ruled out, and changing all_day for the whole series brought such an occurrence's original slot back as an extra occurrence. Nothing was written."

    static func allDayRefusalReason(edited: Bool, listed: Bool) -> String {
        edited ? allDayChangeReason : (listed ? allDayUnknownReason : allDayUnlistedReason)
    }

    static let allDayChangeReason = "This series has an occurrence edited on its own, and changing all_day for the whole series brings that occurrence's original slot back as an extra occurrence. This shape has no tested way yet. Nothing was written."

    /// #455: `clear_timezone` on a series bounded by a count. Measured on iCloud (weekly and daily,
    /// count 5, with and without an edited occurrence): the last occurrence went, and the rule read
    /// back unchanged, also when it was written again in the same save. A rule with an end date and
    /// an open-ended one kept every occurrence, and span `future` was not run, so it counts.
    /// Cluster verify r2, r3: not when the result is all-day (no zone to clear: #190 nils it
    /// harmlessly), or when the same call clears the rule, as the count no longer applies. A floating
    /// timed series still gets timeZone = nil, so it is refused. `occurrenceCounts` holds the stored
    /// rules and the rule this call writes.
    static func refusesClearTimezone(clearTimezone: Bool, wholeOrFollowing: Bool, occurrenceCounts: [Int],
                                     hasZone: Bool = true, clearingRecurrence: Bool = false) -> Bool {
        clearTimezone && wholeOrFollowing && hasZone && !clearingRecurrence && occurrenceCounts.contains { $0 > 0 }
    }

    static let clearTimezoneReason = "This series, or the recurrence this call writes, ends by a count of occurrences, and clearing the time zone of such a series dropped its last occurrence. A rule given in the same call does not lift a count the series already has. On a series that has not started, first change its rule to an end date in a separate call, without clear_timezone (the last occurrence's date keeps the same occurrences), then send clear_timezone. A recurrence with a count cannot be written together with clear_timezone, and a series that has started takes no clear_timezone (#478), so do not change its rule for this. Nothing was written."

    /// `event_ids` rows for a span `all` delete, each id once: occurrences' own ids first, earliest
    /// slot first, then the rest in the caller's order. A row's check counts the others in the call
    /// as deleted, so the result must not depend on the order: with the series' row first and the
    /// first occurrence edited, that row was refused and the occurrence's row then deleted it alone
    /// (measured, with a `Set`'s order).
    static func occurrenceRowsFirst(_ identifiers: [String]) -> [String] {
        var seen = Set<String>()
        let unique = identifiers.filter { seen.insert($0).inserted }
        func slot(_ identifier: String) -> Int? {
            identifier.range(of: slotMarker).map { Int(identifier[$0.upperBound...]) ?? .max }
        }
        let occurrences = unique.enumerated().compactMap { index, id in slot(id).map { (index, id, $0) } }
            .sorted { ($0.2, $0.0) < ($1.2, $1.0) }.map(\.1)
        return occurrences + unique.filter { slot($0) == nil }
    }

    static let occurrenceDateReason = "event_id names one occurrence, edited on its own, and occurrence_date is another day. To act on that other occurrence, use the id list_events shows for that occurrence, with its occurrence_date; to act on this one, leave occurrence_date out. Nothing was changed."

    /// #543: use the same zone as the shown-start check when giving the caller a date to pass.
    static func occurrenceDateReason(for answer: OccurrenceDateMatch.Answer, start: Date?, startIsAllDay: Bool,
                                     zone: TimeZone?, host: TimeZone) -> String {
        guard answer == .undetermined else { return occurrenceDateReason }
        let shownDay = start.map { EditedOccurrenceAddress.day($0, in: startIsAllDay ? host : zone ?? host) }
        let route = shownDay.map { "Pass \($0) as occurrence_date, or leave occurrence_date out." }
            ?? "Leave occurrence_date out to act on this occurrence."
        return "event_id names one occurrence, edited on its own, and occurrence_date is not its shown start day. The recurrence ID does not establish its original day here. \(route) Nothing was changed."
    }
}
