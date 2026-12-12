import EventKit
import Foundation

/// #265 — the opt-in merge of an update-undo (`undo` with `keep_later_edits: true`). By default an
/// update-undo writes every recorded field back, so the post-state guard refuses when any of them
/// changed after the update (#236). With the flag, the undo of an `update_event` on a one-off event,
/// or of an `update_reminder`, restores only the groups of fields the update changed and keeps the
/// later edits in the others; it refuses as before when a later edit is in a group the update changed.
///
/// A **group** is fields that move together, so that a restore never writes half of one: an
/// event's start, end, all-day flag and time zone; its location and place (`apply` writes the
/// location, and EventKit couples the place to it); a reminder's
/// due date, start date, alarms, repetition, completion and list (written together by `ReminderDateSync.restore`, alarms ride on the due date, and
/// EventKit refuses a repeating reminder without a due date, EKErrorDomain 18). Every other field is a
/// group of its own. The comparison and the masked restore use the same table. A field outside it
/// (`item_type`, an event's `recurrence`) is never merged: the undo refuses as before.
enum UndoKeepLaterEdits {
    /// PR #504 round 2 (HIGH, MEDIUM): a relative alarm means another time once the event turns
    /// all-day or timed, so the alarms move with the dates; round 1 (LOW): the calendar decides which
    /// availability (#245) and alarms the event can keep, so they move with the calendar. A field is
    /// in one group only, so both couplings make one group.
    static let eventGroups: [[String]] = [
        ["start_time", "end_time", "all_day", "timezone", "alarms", "calendar", "availability"],
        ["location", "structured_location"],
        ["title"], ["notes"], ["url"], ["travel_time"],
    ]

    /// PR #504 round 1: completion joins the dates (M2: a rule restored onto a reminder completed
    /// later is a write `update_reminder` refuses as unmeasured), and so does the list, whose source
    /// decides which dates and alarms it keeps (LOW).
    static let reminderGroups: [[String]] = [
        ["due_date", "start_date", "alarms", "recurrence", "completed", "completion_date", "list"],
        ["title"], ["notes"], ["priority"], ["url"],
    ]

    /// PR #504 round 1, M3: what the update changed, compared exactly. The guard's comparison
    /// (`changedFields`) treats coordinates added to a place as the server's geocode; applied to the
    /// update's own write, that hid an update that gave the place coordinates.
    static func changedByUpdate(old: EventSnapshot, saved: EventSnapshot) -> [String] {
        var changed = old.changedFields(in: saved, restoring: nil)
        let samePlace = old.structuredLocationTitle == saved.structuredLocationTitle
            && old.structuredLocationLat == saved.structuredLocationLat
            && old.structuredLocationLon == saved.structuredLocationLon
            && old.structuredLocationRadius == saved.structuredLocationRadius
        if !samePlace, !changed.contains("structured_location") { changed.append("structured_location") }
        // #628 review rounds 2 and 3: a travel time read before the update and not after it may have
        // been written by it, so its group is restored. One not read before the update has no value to
        // restore, so it is not counted (the restore would skip it while reporting it restored).
        changed.removeAll { $0 == "travel_time" }
        if old.travelTime != nil, !EventTravelTime.sameKnown(old.travelTime, saved.travelTime) {
            changed.append("travel_time")
        }
        return changed
    }

    /// #628 review round 3: when the update changed the travel time but it did not read back after
    /// the save, a later edit cannot be seen; it counts as changed elsewhere (so the merge refuses)
    /// unless the current value is read and already the one undo writes.
    static func withUnseenTravelTime(_ elsewhere: [String], changedByUpdate: [String], saved: EventSnapshot,
                                     old: EventSnapshot, current: Double?) -> [String] {
        // Exactly equal (review round 4): the restore writes the exact value, so 30.4 s read as 29.6 s
        // rounds alike and still changes the minutes shown.
        let alreadyRestored = current != nil && current == old.travelTime
        guard changedByUpdate.contains("travel_time"), saved.travelTime == nil, !elsewhere.contains("travel_time"),
              !alreadyRestored else { return elsewhere }
        return elsewhere + ["travel_time"]
    }

    static func changedByUpdate(old: ReminderSnapshot, saved: ReminderSnapshot) -> [String] {
        old.changedFields(in: saved, restoring: nil)
    }

    /// `restored`: every field of the groups the update changed, in table order (what the masked
    /// restore writes). `kept`: the fields changed later in other groups. `overlapping`: the fields
    /// changed later in a group the update changed; any of them refuses the merge.
    struct Plan: Equatable, Sendable {
        let restored: [String]
        let kept: [String]
        let overlapping: [String]
    }

    /// Nil when a field of either list is not in `groups`: such a change is never merged.
    static func plan(changedByUpdate: [String], changedElsewhere: [String], groups: [[String]]) -> Plan? {
        func group(of field: String) -> Int? { groups.firstIndex { $0.contains(field) } }
        var updated = Set<Int>()
        for field in changedByUpdate {
            guard let index = group(of: field) else { return nil }
            updated.insert(index)
        }
        var kept: [String] = []
        var overlapping: [String] = []
        for field in changedElsewhere {
            guard let index = group(of: field) else { return nil }
            if updated.contains(index) { overlapping.append(field) } else { kept.append(field) }
        }
        let restored = groups.indices.filter(updated.contains).flatMap { groups[$0] }
        return Plan(restored: restored, kept: kept, overlapping: overlapping)
    }

    /// The text the refusal of an update-undo adds (A): what the update changed and what changed
    /// after it, separately; and (C) when no group overlaps, the way on with `keep_later_edits`.
    /// Field names come from the closed table above, so the text stays author-controlled.
    static func refusalNote(changedByUpdate: [String], changedElsewhere: [String], groups: [[String]]) -> String? {
        let updated = changedByUpdate.isEmpty ? "none of the fields undo restores" : changedByUpdate.joined(separator: ", ")
        var note = "The update changed: \(updated). Changed after it: \(changedElsewhere.joined(separator: ", "))."
        // Round 1, M3: nothing to restore by itself; the default undo is the only one.
        guard !changedByUpdate.isEmpty else { return note + " keep_later_edits does not apply here." }
        guard let plan = plan(changedByUpdate: changedByUpdate, changedElsewhere: changedElsewhere, groups: groups) else {
            return note + " keep_later_edits cannot keep this change."
        }
        let together = groups == reminderGroups
            ? "a reminder's due date, start date, alarms, repetition, completion and list count as one"
            : "an event's start, end, all-day flag, time zone, alarms, calendar and availability count as one, and so do its location and place"
        if plan.overlapping.isEmpty {
            note += " The later edits are not in what the update changed (\(together)), so undo can restore only what the update changed and keep them: ask the user first, then call undo with keep_later_edits set to true."
        } else {
            note += " The later edit to \(plan.overlapping.joined(separator: ", ")) is in what the update changed (\(together)), so keep_later_edits cannot keep it."
        }
        return note
    }

    /// What `undo` with `keep_later_edits` answers after the masked restore. `title` is the item's title
    /// after the merge (PR #504 round 2, LOW 4: a later title edit may have been kept). Titles through
    /// `undoVisibleTitle`, field names from the table.
    static func undoneMessage(kind: UndoPostState.Kind, title: String, plan: Plan, newID: String? = nil) -> String {
        let restored = plan.restored.isEmpty ? "nothing (the update changed none of the fields undo restores)" : plan.restored.joined(separator: ", ")
        let kept = plan.kept.isEmpty ? "" : "; kept the later edits to \(plan.kept.joined(separator: ", "))"
        return "Undone: restored \(kind.rawValue) '\(undoVisibleTitle(title))' in \(restored)\(kept)" + EventUpdateRecord.newIdentifierSuffix(newID)
    }
}

extension EventSnapshot {
    /// #265: the masked restore of an update-undo with `keep_later_edits`. Writes only `fields`
    /// (whole groups of `UndoKeepLaterEdits.eventGroups`), in `apply`'s order. A separate function, so
    /// `apply`, which delete-undo and the batch restore use to recreate whole events, is unchanged.
    func applyRestoring(_ fields: Set<String>, to event: EKEvent, calendar: EKCalendar) {
        if fields.contains("title") { event.title = title }
        if fields.contains("start_time") { event.startDate = startDate }
        if fields.contains("end_time") { event.endDate = endDate }
        if fields.contains("notes") { event.notes = notes }
        if fields.contains("location") { event.location = location }
        if fields.contains("url") { event.url = url }
        if fields.contains("all_day") { event.isAllDay = isAllDay }
        if fields.contains("calendar") { event.calendar = calendar }
        if fields.contains("availability"), let target = event.calendar,
           let value = Self.availabilityToWrite(recorded: availability, supported: target.supportedEventAvailabilities,
                                                current: event.availability) {
            event.availability = value
        }
        if fields.contains("alarms") { AlarmSnapshot.restore(alarms, to: event) }
        if fields.contains("travel_time"), let travelTime, EventTravelTime.seconds(of: event) != travelTime {
            EventTravelTime.write(travelTime, to: event)
        }
        if fields.contains("structured_location"), let locTitle = structuredLocationTitle {
            let structured = EKStructuredLocation(title: locTitle)
            if let lat = structuredLocationLat, let lon = structuredLocationLon {
                structured.geoLocation = CLLocation(latitude: lat, longitude: lon)
            }
            if let radius = structuredLocationRadius, radius > 0 {
                structured.radius = radius
            }
            event.structuredLocation = structured
        }
        if fields.contains("timezone") { event.timeZone = timeZone }
    }
}

extension ReminderSnapshot {
    /// #265: the reminder counterpart of `EventSnapshot.applyRestoring`, in `apply(to:now:)`'s
    /// order; the date group goes through `ReminderDateSync.restore` with the alarms and rules in
    /// the same save, as there. `list` is the resolved recorded list, written when `list` is restored.
    func applyRestoring(_ fields: Set<String>, to reminder: EKReminder, list: EKCalendar?, now: Date) {
        if fields.contains("list"), let list { reminder.calendar = list }
        if fields.contains("title") { reminder.title = title }
        if fields.contains("notes") { reminder.notes = notes }
        if fields.contains("completed") {
            ReminderCompletionWrite.plan(isCompleted: isCompleted, recorded: completionDate, now: now).apply(to: reminder)
        }
        if fields.contains("priority") { reminder.priority = priority }
        if fields.contains("due_date") {
            ReminderDateSync.restore(reminder, start: startDateComponents, due: dueDateComponents)
        }
        if fields.contains("url") { reminder.url = url }
        if fields.contains("due_date") {
            AlarmSnapshot.restore(alarms, to: reminder)
            if (reminder.recurrenceRules ?? []).map(RecurrenceRuleSnapshot.init(from:)) != recurrenceRules {
                reminder.recurrenceRules = recurrenceRules.isEmpty ? nil : recurrenceRules.map { $0.rebuild() }
            }
        }
    }
}
