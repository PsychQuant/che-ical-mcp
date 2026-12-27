import CheMCPKit
import CoreLocation
import EventKit
import Foundation

// MARK: - Snapshots

/// #191 — VALUE snapshot of an EKRecurrenceRule. The previous design stored the
/// raw EKRecurrenceRule object; after the original event was deleted that
/// reference went stale, and re-attaching it when the snapshot was written back (then
/// `applySnapshot`; now `EventSnapshot.apply` after `restoreCalendar(for:kind:)`) made the save
/// fail (EKCADErrorDomain 1010, #186 on-device). Rebuilding a fresh rule from
/// plain values closes that class structurally.
struct RecurrenceRuleSnapshot: Equatable {
    struct DayOfWeek: Equatable {
        let day: Int        // EKWeekday rawValue
        let weekNumber: Int
    }
    let frequency: EKRecurrenceFrequency
    let interval: Int
    let daysOfTheWeek: [DayOfWeek]?
    let daysOfTheMonth: [Int]?
    let monthsOfTheYear: [Int]?
    let weeksOfTheYear: [Int]?
    let daysOfTheYear: [Int]?
    let setPositions: [Int]?
    let endDate: Date?
    let occurrenceCount: Int?
    /// 0 = unset, 1–7 = Sunday–Saturday. For a weekly rule with an interval above 1 it decides
    /// which occurrences fall in which week (#253 verify #8).
    let firstDayOfTheWeek: Int

    init(from rule: EKRecurrenceRule) {
        self.frequency = rule.frequency
        self.interval = rule.interval
        self.daysOfTheWeek = rule.daysOfTheWeek?.map { DayOfWeek(day: $0.dayOfTheWeek.rawValue, weekNumber: $0.weekNumber) }
        self.daysOfTheMonth = rule.daysOfTheMonth?.map(\.intValue)
        self.monthsOfTheYear = rule.monthsOfTheYear?.map(\.intValue)
        self.weeksOfTheYear = rule.weeksOfTheYear?.map(\.intValue)
        self.daysOfTheYear = rule.daysOfTheYear?.map(\.intValue)
        self.setPositions = rule.setPositions?.map(\.intValue)
        self.endDate = rule.recurrenceEnd?.endDate
        // EKRecurrenceEnd.occurrenceCount is 0 when the end is date-based
        let count = rule.recurrenceEnd?.occurrenceCount ?? 0
        self.occurrenceCount = count > 0 ? count : nil
        self.firstDayOfTheWeek = rule.firstDayOfTheWeek
    }

    func rebuild() -> EKRecurrenceRule {
        var end: EKRecurrenceEnd?
        if let date = endDate {
            end = EKRecurrenceEnd(end: date)
        } else if let count = occurrenceCount {
            end = EKRecurrenceEnd(occurrenceCount: count)
        }
        let rule = EKRecurrenceRule(
            recurrenceWith: frequency,
            interval: interval,
            daysOfTheWeek: daysOfTheWeek?.compactMap { d in
                EKWeekday(rawValue: d.day).map { EKRecurrenceDayOfWeek($0, weekNumber: d.weekNumber) }
            },
            daysOfTheMonth: daysOfTheMonth?.map(NSNumber.init),
            monthsOfTheYear: monthsOfTheYear?.map(NSNumber.init),
            weeksOfTheYear: weeksOfTheYear?.map(NSNumber.init),
            daysOfTheYear: daysOfTheYear?.map(NSNumber.init),
            setPositions: setPositions?.map(NSNumber.init),
            end: end
        )
        // The initializer has no week-start parameter and picks its own default (Monday for
        // weekly rules), and the property is read-only. The setter exists at run time; check
        // for it so that a future EventKit without it leaves the default rather than raising
        // an undefined-key exception. Checked on device (iCloud list and calendar, macOS 27,
        // 2026-10-05): a week start written this way is saved and reads back from a new store.
        if rule.firstDayOfTheWeek != firstDayOfTheWeek,
           rule.responds(to: NSSelectorFromString("setFirstDayOfTheWeek:")) {
            rule.setValue(firstDayOfTheWeek, forKey: "firstDayOfTheWeek")
        }
        return rule
    }
}

/// Snapshot of an EKEvent's properties for undo/redo restoration.
struct EventSnapshot: Sendable {
    let title: String
    let startDate: Date
    let endDate: Date
    let calendarIdentifier: String
    let calendarTitle: String
    let calendarSource: String?
    let notes: String?
    let location: String?
    let url: URL?
    let isAllDay: Bool
    /// #230: whole alarms, not offsets; an absolute, location or email alarm rebuilt from its
    /// offset came back as a plain alarm at the event start.
    let alarms: [AlarmSnapshot]
    let structuredLocationTitle: String?
    let structuredLocationLat: Double?
    let structuredLocationLon: Double?
    let structuredLocationRadius: Double?
    // #191 — recurrence rules stored as VALUE snapshots (never raw objects)
    let recurrenceRules: [RecurrenceRuleSnapshot]?
    let timeZone: TimeZone?
    /// #245: a delete-undo recreated a free event busy (the calendar default). `.notSupported` when
    /// the event's calendar has none; written back only where the calendar supports it.
    let availability: EKEventAvailability
    /// #628: the travel time in seconds; nil where it cannot be read here. Written back by both
    /// event arms when it differs, and compared by the post-state guard.
    var travelTime: Double?
    /// #285: the exceptions of a series whose whole-series delete this snapshot records; nil for
    /// every other record and when they could not be listed. Set through `withExceptions`.
    private(set) var exceptions: SeriesExceptions? = nil

    /// #321: for the snapshot of one occurrence of a series (an occurrence delete, a split move, or
    /// the whole-series delete of an occurrence edited on its own addressed by its own identifier),
    /// the series it belonged to and the slot its rule gave it, which the duplicate guard of its
    /// undo compares (`OccurrenceSlotGuard`). Nil for every other snapshot, and when the occurrence
    /// had no identifier or slot (its undo then writes the one-off). Set through `withOccurrenceOrigin`.
    private(set) var occurrenceOrigin: OccurrenceOrigin? = nil
    /// PR #494 round 1: this snapshot is of one occurrence of a series (set with its origin, which
    /// may be nil), so a rule-less `.deleteEvent` of it is told from a one-off event's.
    private(set) var isOccurrenceRecord = false
    /// #321: for the snapshot of a series deleted whole, the series' identifiers, under which its
    /// undo notes the series it recreates (`SeriesRecreations`). Set through `withSeriesIdentity`.
    private(set) var seriesIdentity: UndoPostState.OccurrenceIDs? = nil

    /// A copy of this snapshot carrying `exceptions`; this one is unchanged.
    func withExceptions(_ exceptions: SeriesExceptions?) -> EventSnapshot {
        var copy = self
        copy.exceptions = exceptions
        return copy
    }

    /// A copy of this snapshot recorded as one occurrence of a series, carrying `origin` (#321;
    /// nil when no identifier or slot could be read); this one is unchanged. Called only for an
    /// occurrence's snapshot.
    func withOccurrenceOrigin(_ origin: OccurrenceOrigin?) -> EventSnapshot {
        var copy = self
        copy.occurrenceOrigin = origin
        copy.isOccurrenceRecord = true
        return copy
    }

    /// A copy of this snapshot carrying `identity` (#321); this one is unchanged.
    func withSeriesIdentity(_ identity: UndoPostState.OccurrenceIDs?) -> EventSnapshot {
        var copy = self
        copy.seriesIdentity = identity
        return copy
    }

    /// `alarms` replaces the event's own: the undo record of a copy-out holds the alarms the
    /// copy was given (`EventKitManager.copyOutAlarms`). `availability` replaces the event's own
    /// for value-level tests: an in-memory EKEvent ignores the property (#245).
    init(from event: EKEvent, includeRecurrence: Bool = true, alarms: [AlarmSnapshot]? = nil,
         availability: EKEventAvailability? = nil) {
        self.title = event.title ?? ""
        self.startDate = event.startDate
        self.endDate = event.endDate
        // An event without a calendar is recorded without an identifier (its undo is refused by
        // `resolveCalendar` with `undoCalendarMissing`'s no-identifier wording, #269); the calendar was read through the implicitly
        // unwrapped `calendar` and crashed on it (#286, as `ReminderSnapshot` in PR #277).
        self.calendarIdentifier = event.calendar?.calendarIdentifier ?? ""
        self.calendarTitle = event.calendar?.title ?? ""
        self.calendarSource = event.calendar?.source?.title
        self.notes = event.notes
        self.location = event.location
        self.url = event.url
        self.isAllDay = event.isAllDay
        self.alarms = alarms ?? (event.alarms ?? []).map(AlarmSnapshot.init(from:))
        self.structuredLocationTitle = event.structuredLocation?.title
        self.structuredLocationLat = event.structuredLocation?.geoLocation?.coordinate.latitude
        self.structuredLocationLon = event.structuredLocation?.geoLocation?.coordinate.longitude
        self.structuredLocationRadius = event.structuredLocation?.radius
        self.recurrenceRules = includeRecurrence ? event.recurrenceRules?.map(RecurrenceRuleSnapshot.init) : nil
        self.timeZone = event.timeZone
        self.availability = availability ?? event.availability
        self.travelTime = EventTravelTime.seconds(of: event)
    }
    /// Names can be duplicated across accounts; history restores only its original calendar.
    /// #269: a missing calendar throws `EventKitError.undoCalendarMissing` (`calendarMissing`), which
    /// names the event only, as `ReminderSnapshot.resolveList` names only the reminder (#290);
    /// `kind` decides what its message says giving the undo up loses. A single undo reaches this
    /// through `EventKitManager.restoreCalendar(for:kind:)`, which checks access and re-reads a
    /// stale view first.
    func resolveCalendar<T>(in calendars: [T], identifier: (T) -> String, for kind: EventRestoreKind) throws -> T {
        try Self.calendar(recorded: calendarIdentifier, in: calendars, identifier: identifier) {
            Self.calendarMissing(recordedIdentifier: calendarIdentifier, event: title, for: kind)
        }
    }

    /// The match `resolveCalendar` and the move-undo make, on any recorded identifier: only a
    /// non-empty identifier equal to it matches, so an empty one (an event recorded without a
    /// calendar, #286) matches no calendar, not even one whose identifier is empty too.
    static func calendar<T>(recorded: String, in calendars: [T], identifier: (T) -> String,
                            orThrow missing: () -> Error) throws -> T {
        guard !recorded.isEmpty, let calendar = calendars.first(where: { identifier($0) == recorded }) else {
            throw missing()
        }
        return calendar
    }

    /// #269: the refusal for a calendar that is not found under `recordedIdentifier`; an empty one
    /// gives the no-identifier wording (no retry, blocked until given up).
    static func calendarMissing(recordedIdentifier: String, event: String, for kind: EventRestoreKind) -> EventKitError {
        .undoCalendarMissing(event: event, hasIdentifier: !recordedIdentifier.isEmpty, kind: kind)
    }

    /// Writes every recorded field to `event`, with `calendar` already resolved from
    /// `calendarIdentifier` (the caller has the store). Both event undo arms come through here:
    /// update-undo on the fetched event, delete-undo on a new one.
    func apply(to event: EKEvent, calendar: EKCalendar) {
        event.title = title
        event.startDate = startDate
        event.endDate = endDate
        event.notes = notes
        event.location = location
        event.url = url
        event.isAllDay = isAllDay

        // Calendar
        event.calendar = calendar

        // Availability (#245): after the calendar, whose support decides whether it is written
        if let value = Self.availabilityToWrite(recorded: availability, supported: calendar.supportedEventAvailabilities,
                                                current: event.availability) {
            event.availability = value
        }

        // Travel time (#628): written back, best effort, when it differs. The write can fail without an
        // exception (an event, a new one for a delete-undo included, whose class lacks the setter) or
        // be dropped by the store; the event is then saved with the travel time it has, and the undo
        // does not say so (a known limit, review rounds 1 and 2).
        if let travelTime, EventTravelTime.seconds(of: event) != travelTime {
            EventTravelTime.write(travelTime, to: event)
        }

        // Alarms (#230): rebuilt from value snapshots, and only those that differ
        AlarmSnapshot.restore(alarms, to: event)

        // Structured location
        if let locTitle = structuredLocationTitle {
            let structured = EKStructuredLocation(title: locTitle)
            if let lat = structuredLocationLat, let lon = structuredLocationLon {
                structured.geoLocation = CLLocation(latitude: lat, longitude: lon)
            }
            if let radius = structuredLocationRadius, radius > 0 {
                structured.radius = radius
            }
            event.structuredLocation = structured
        }

        // Recurrence: written only by delete-undo, which recreates a deleted series. Update-undo
        // restores one-off events only (#236 round 5), whose snapshots have no rules.
        if let rules = recurrenceRules {
            // #191 — rebuild fresh EKRecurrenceRule objects from value snapshots;
            // re-attaching the original (now-stale) rule objects made the restore
            // save fail with EKCADErrorDomain 1010 (#186 on-device).
            event.recurrenceRules = rules.map { $0.rebuild() }
        }

        // Timezone
        event.timeZone = timeZone
    }
}

/// #242: the undo a reminder's list is looked up for. Giving up a delete-undo loses the deleted
/// reminder (this tool cannot recreate it any more); giving up an update-undo leaves the reminder
/// as it is now.
enum ReminderRestoreKind: Sendable {
    case recreateDeleted
    case revertUpdate
}

/// #269: the event undo a calendar is looked up for, the counterpart of `ReminderRestoreKind`.
/// Giving up a delete-undo loses the deleted event or occurrence (this tool cannot recreate it any
/// more); giving up an update-undo leaves the event as it is now, a move-undo leaves it in the
/// calendar it was moved to.
enum EventRestoreKind: Sendable, Equatable {
    case recreateDeleted
    case recreateDeletedOccurrence
    case revertUpdate
    case moveBack
    /// #466 (PR #474 round 2, INFO): the source of a move by copy, recreated in the calendar it was
    /// moved from. Giving up loses nothing the move did not do: its copy is in the target calendar.
    case undoMoveByCopy
}

/// Snapshot of an EKReminder's properties for undo/redo restoration.
struct ReminderSnapshot: Sendable {
    let title: String
    /// #236: the post-state guard compares the list by identifier; since #242 the restore looks
    /// the list up by it too (`resolveList`).
    let calendarIdentifier: String
    let calendarTitle: String
    let calendarSource: String?
    let notes: String?
    let isCompleted: Bool
    let priority: Int
    let dueDateComponents: DateComponents?
    /// #227: `update_reminder` now moves the start date with the due date, so undo must restore it.
    let startDateComponents: DateComponents?
    /// #228: whole alarms. Recorded as offsets, an absolute-date alarm (#227) and a location
    /// alarm both report 0 and came back as alarms at the due time.
    let alarms: [AlarmSnapshot]
    /// #228: delete-undo recreates the reminder, so its rules must be in the snapshot; stored as
    /// values (#191).
    let recurrenceRules: [RecurrenceRuleSnapshot]
    /// #228: delete-undo used to drop it.
    let url: URL?
    /// #196: restored by undo instead of letting EventKit re-stamp "now".
    let completionDate: Date?

    init(from reminder: EKReminder) {
        self.title = reminder.title ?? ""
        // A reminder without a list is recorded without an identifier (its undo is refused with
        // `undoListMissing`); the title and account were read through the implicitly unwrapped
        // `calendar` and crashed on it (PR #277 verify round 2).
        self.calendarIdentifier = reminder.calendar?.calendarIdentifier ?? ""
        self.calendarTitle = reminder.calendar?.title ?? ""
        self.calendarSource = reminder.calendar?.source?.title
        self.notes = reminder.notes
        self.isCompleted = reminder.isCompleted
        self.priority = reminder.priority
        self.dueDateComponents = reminder.dueDateComponents
        self.startDateComponents = reminder.startDateComponents
        self.alarms = (reminder.alarms ?? []).map(AlarmSnapshot.init(from:))
        self.recurrenceRules = (reminder.recurrenceRules ?? []).map(RecurrenceRuleSnapshot.init(from:))
        self.url = reminder.url
        self.completionDate = reminder.completionDate
    }

    /// #242: the list undo restores into, found by `calendarIdentifier` only, as
    /// `EventSnapshot.resolveCalendar` finds an event's calendar (#208). Two accounts can hold
    /// lists of the same name, and a renamed list keeps its identifier, so the title is never used
    /// as a fallback. A missing list throws `EventKitError.undoListMissing`, which keeps the record;
    /// `kind` decides what its message says giving the undo up loses. Generic over the list type so
    /// it is unit-tested without EventKit (closure seam).
    func resolveList<T>(in lists: [T], identifier: (T) -> String, for kind: ReminderRestoreKind) throws -> T {
        try Self.list(recorded: calendarIdentifier, in: lists, identifier: identifier) {
            EventKitError.undoListMissing(reminder: title, hasIdentifier: !calendarIdentifier.isEmpty, kind: kind)
        }
    }

    /// The match `resolveList` makes, on any recorded identifier: only a non-empty identifier equal
    /// to it matches, so an empty one matches no list, not even one whose identifier is empty too.
    static func list<T>(recorded: String, in lists: [T], identifier: (T) -> String,
                        orThrow missing: () -> Error) throws -> T {
        guard !recorded.isEmpty, let list = lists.first(where: { identifier($0) == recorded }) else {
            throw missing()
        }
        return list
    }

    /// #242: the restore of one reminder. The list is resolved first, so a refusal leaves the
    /// reminder as it was; then the list and every other recorded field are written.
    func apply(to reminder: EKReminder, lists: [EKCalendar], for kind: ReminderRestoreKind, now: Date) throws {
        let list = try resolveList(in: lists, identifier: { $0.calendarIdentifier }, for: kind)
        reminder.calendar = list
        apply(to: reminder, now: now)
    }

    /// Writes every recorded field except the list, which `apply(to:lists:for:now:)` resolves
    /// first. The start and due dates go through `ReminderDateSync.restore` (#251), which
    /// writes them in the order EventKit's coupling of the two needs. Alarms and recurrence
    /// rules are rebuilt only when they differ, so an update-undo that did not touch them leaves
    /// the existing objects in place. The rules and the due date go into the same save:
    /// EventKit refuses a repeating reminder without a due date (EKErrorDomain 18).
    func apply(to reminder: EKReminder, now: Date) {
        reminder.title = title
        reminder.notes = notes
        // #196: update / delete undo restore the recorded completion instant too.
        ReminderCompletionWrite.plan(isCompleted: isCompleted, recorded: completionDate, now: now).apply(to: reminder)
        reminder.priority = priority
        ReminderDateSync.restore(reminder, start: startDateComponents, due: dueDateComponents)
        reminder.url = url
        AlarmSnapshot.restore(alarms, to: reminder)
        if (reminder.recurrenceRules ?? []).map(RecurrenceRuleSnapshot.init(from:)) != recurrenceRules {
            reminder.recurrenceRules = recurrenceRules.isEmpty ? nil : recurrenceRules.map { $0.rebuild() }
        }
    }
}

// MARK: - Operations

/// A recorded mutation operation that can be undone/redone.
///
/// #236: the create / update / move records also carry the state the write *left*, which undo
/// compares the item with before it writes (`undoPostState`). No defaults: a record site that
/// drops the post-state must not compile (#196 convention).
enum UndoOperation: Sendable {
    case createEvent(id: String, title: String, created: EventSnapshot)
    /// #538: `id` is the identifier the removed event had (for an event with rules, the series'
    /// identifier without a `/RID=` part, `DeleteUndoFollow.removedIdentifier`). Its undo writes a
    /// new event under a new identifier and moves older records of `id` to it
    /// (`DeleteUndoFollow.identifierToFollow`). No default: a record site that leaves it out must
    /// not compile. Never rewritten: it names an event that no longer exists.
    case deleteEvent(id: String, snapshot: EventSnapshot)
    /// #244: one occurrence of a series deleted (span "this"). The snapshot is the occurrence
    /// without rules; undo recreates it as a one-off event, never a second series (`EventRemovalKind`).
    /// `notCarriedOver` as the move path reports it (#253): `absolute_alarms` when an absolute alarm
    /// of the series was moved to the occurrence's start.
    case deleteOccurrence(snapshot: EventSnapshot, notCarriedOver: [String])
    /// #244: a span "future" delete that undo does not restore, kept only as a marker. Exactly the
    /// three cases `EventRemovalKind.of` gives it (no others): a detached occurrence addressed by
    /// its own identifier; a series delete that did not start at the series' first occurrence (a
    /// later one, the last one, or the first one left after earlier deletes); a series delete that
    /// started at the first occurrence after which the identifier still resolves. Its undo is
    /// refused and the record discarded; nothing is restored.
    case deleteFollowingOccurrences(title: String)
    /// `id` is the identifier after the save (#246: a calendar change across accounts changes it).
    case updateEvent(id: String, oldSnapshot: EventSnapshot, saved: EventSnapshot)
    /// #236: an update that touched a recurring event, kept only as a marker. Its undo is refused
    /// and the record discarded; nothing is restored (`RecurringUpdateKind`).
    case updateRecurringEvent(id: String, title: String, kind: RecurringUpdateKind)
    /// #263: an `update_event` with span "all" on an iCloud series that wrote only title, notes or
    /// location, recorded with what its undo restores and compares (`SeriesUpdateRecord`). Its undo
    /// restores those fields across the series when the series is as the update left it, and keeps
    /// the record otherwise. Every other recurring update stays `updateRecurringEvent`.
    case updateSeries(SeriesUpdateRecord)
    case createReminder(id: String, title: String, created: ReminderSnapshot)
    /// #538: `id` is the removed reminder's `calendarItemIdentifier`, read before the removal; its
    /// undo moves older reminder records of `id` to the recreated reminder. No default; never rewritten.
    case deleteReminder(id: String, snapshot: ReminderSnapshot)
    case updateReminder(id: String, oldSnapshot: ReminderSnapshot, saved: ReminderSnapshot)
    /// #196: `requestedCompleted` is replayed by redo (never inferred as !wasCompleted —
    /// that reopened an idempotently completed reminder); `completionDate` is the
    /// pre-write instant undo restores. Neither has a default: dropping them must not compile.
    /// #236: `wasRecurring` records that the reminder repeated at write time: such a record has no
    /// #204 occurrence snapshot, so undo and redo cannot confirm which occurrence the identifier
    /// points at after a rollover and go ahead only on the exact state they expect.
    case completeReminder(id: String, wasCompleted: Bool, requestedCompleted: Bool, completionDate: Date?, title: String, redoCompletionDate: Date?, wasRecurring: Bool)
    case completeRecurringReminder(before: ReminderCompletionSnapshot, requestedCompleted: Bool, redoCompletionDate: Date?)
    /// #226: an in-place calendar change. `id` is the identifier *after* the move (a move across
    /// accounts changes it); undo moves the event back to `fromCalendarIdentifier`, and only while
    /// the event is still in `toCalendarIdentifier` (#236).
    case moveEvent(id: String, fromCalendarIdentifier: String, toCalendarIdentifier: String, title: String, isSeries: Bool)
    /// #466: a move that split one occurrence out (span "this") or fell back to copy and delete.
    /// `original` is the removed source without rules, as `.deleteEvent` holds it. `isSplit`: the
    /// source was one occurrence of a series, restored as `.deleteOccurrence` restores it (#285: not
    /// when the series holds the slot again), with `notCarriedOver` as that record holds it; else a
    /// one-off, restored as `.deleteEvent` restores it (PR #474 round 2, LOW 2). `copyID` and
    /// `copy` are the copy's identifier after the save (possibly empty) and its post-write state
    /// (`postWriteSnapshot`). Undo always restores the original, as `.deleteEvent` does, and then
    /// removes the copy only when it is found under `copyID` and unchanged (#236); otherwise the copy
    /// stays and the answer says so (`MoveByCopyUndo`). Its own kind, not a batch of the copy's
    /// create record and the source's delete record (PR #474 round 1): a batch is checked whole
    /// before its first write, so a changed or missing copy refused the original's restore too.
    case moveByCopy(original: EventSnapshot, isSplit: Bool, notCarriedOver: [String], copyID: String, copy: EventSnapshot)
    /// #273: a `create_calendar`, `update_calendar` or `delete_calendar`, kept only as a marker so
    /// that undo after it does not revert an older operation in its place. Its undo is refused and
    /// the record discarded; nothing is looked up or written (`CalendarOperationKind`). `title` is
    /// the calendar's title as created, before the update, or before the delete, for the listing only.
    case calendarOperation(kind: CalendarOperationKind, title: String)
    case batch([UndoOperation])

    /// #435: this record with `new` where it named the event `old`. Records that hold no identifier,
    /// and reminders, are returned as they are.
    func replacingEventIdentifier(_ old: String, with new: String, change: EventIdentifierChange = .sameEvent) -> UndoOperation {
        func swapped(_ id: String) -> String { id == old ? new : id }
        switch self {
        case .createEvent(let id, let title, let created):
            return .createEvent(id: swapped(id), title: title, created: created)
        case .updateEvent(let id, let oldSnapshot, let saved):
            return .updateEvent(id: swapped(id), oldSnapshot: oldSnapshot, saved: saved)
        case .updateRecurringEvent(let id, let title, let kind):
            return .updateRecurringEvent(id: swapped(id), title: title, kind: kind)
        case .updateSeries(let record):
            // #538 fix 1 (R4): not to a series the undo of a delete wrote anew (`EventIdentifierChange`).
            guard change == .sameEvent else { return self }
            return .updateSeries(record.replacingIdentifier(swapped(record.id)))
        case .moveEvent(let id, let from, let to, let title, let isSeries):
            return .moveEvent(id: swapped(id), fromCalendarIdentifier: from, toCalendarIdentifier: to, title: title, isSeries: isSeries)
        case .batch(let operations):
            return .batch(operations.map { $0.replacingEventIdentifier(old, with: new, change: change) })
        case .deleteEvent:
            // #538: its identifier names a removed event, also when the record sits on the redo
            // stack after its undo recreated the event under the new one.
            return self
        case .moveByCopy(let original, let isSplit, let notCarriedOver, let copyID, let copy):
            // #466 and #435: the copy is the live event this record names; a later move of it that
            // changed its identifier is followed, so the undo can still find and remove it. The
            // original is a removed event's snapshot, which no move can reach.
            return .moveByCopy(original: original, isSplit: isSplit, notCarriedOver: notCarriedOver,
                               copyID: swapped(copyID), copy: copy)
        default:
            return self
        }
    }

    /// #538: the event identifiers this record names a live event by, the ones
    /// `replacingEventIdentifier` rewrites. Delete records hold a removed identifier and name none.
    /// Exhaustive (#196 convention), so a new record kind has to be classified here.
    var eventIdentifiersNamed: [String] {
        switch self {
        case .createEvent(let id, _, _), .updateEvent(let id, _, _), .updateRecurringEvent(let id, _, _),
             .moveEvent(let id, _, _, _, _):
            return [id]
        case .updateSeries(let record):
            return [record.id]
        case .moveByCopy(_, _, _, let copyID, _):
            return [copyID]
        case .batch(let operations):
            return operations.flatMap(\.eventIdentifiersNamed)
        case .deleteEvent, .deleteOccurrence, .deleteFollowingOccurrences, .createReminder, .deleteReminder,
             .updateReminder, .completeReminder, .completeRecurringReminder, .calendarOperation:
            return []
        }
    }

    /// #538: this record with `new` where it named the reminder `old`, the counterpart of
    /// `replacingEventIdentifier`. A reminder's `calendarItemIdentifier` and an event's
    /// `eventIdentifier` are separate namespaces, so event records are returned as they are, and so
    /// is `.deleteReminder`, whose identifier names a removed reminder. Exhaustive (#196 convention).
    func replacingReminderIdentifier(_ old: String, with new: String) -> UndoOperation {
        func swapped(_ id: String) -> String { id == old ? new : id }
        switch self {
        case .createReminder(let id, let title, let created):
            return .createReminder(id: swapped(id), title: title, created: created)
        case .updateReminder(let id, let oldSnapshot, let saved):
            return .updateReminder(id: swapped(id), oldSnapshot: oldSnapshot, saved: saved)
        case .completeReminder(let id, let wasCompleted, let requestedCompleted, let completionDate, let title,
                               let redoCompletionDate, let wasRecurring):
            return .completeReminder(id: swapped(id), wasCompleted: wasCompleted, requestedCompleted: requestedCompleted,
                                     completionDate: completionDate, title: title, redoCompletionDate: redoCompletionDate,
                                     wasRecurring: wasRecurring)
        case .completeRecurringReminder(let before, let requestedCompleted, let redoCompletionDate):
            return .completeRecurringReminder(before: before.replacingIdentifier(swapped(before.id)),
                                              requestedCompleted: requestedCompleted, redoCompletionDate: redoCompletionDate)
        case .batch(let operations):
            return .batch(operations.map { $0.replacingReminderIdentifier(old, with: new) })
        case .deleteReminder, .createEvent, .deleteEvent, .deleteOccurrence, .deleteFollowingOccurrences, .updateEvent,
             .updateRecurringEvent, .updateSeries, .moveEvent, .moveByCopy, .calendarOperation:
            return self
        }
    }

    /// #538: the title the not-followed refusal shows for a flagged record, as the record holds it;
    /// nil for the kinds `CalendarUndoManager.markSeriesNotFollowed` never flags, which are the ones
    /// with nil here: a recurring update's marker (#538 fix 1, R3: its undo is refused and the record
    /// discarded before any lookup, so it never answers not found and needs no `discard_id`), a batch
    /// (no batch recorded today names a live event), the record of a move by copy (#559: it names its copy,
    /// and its undo restores the original first and only then looks the copy up, answering not found
    /// when the copy is not under its recorded identifier, `MoveByCopyUndo.copyState`; for a split
    /// move whose occurrence's slot its series already holds it writes nothing and does not look the copy up,
    /// `MoveByCopyUndo.Copy.keptSlotHeld`; it never answers the not-followed text), delete records, reminders and calendar operations.
    /// Exhaustive.
    var notFollowedTitle: String? {
        switch self {
        case .createEvent(_, let title, _), .moveEvent(_, _, _, let title, _):
            return title
        case .updateEvent(_, let oldSnapshot, _):
            return oldSnapshot.title
        case .updateSeries(let record):
            return record.old.title
        case .updateRecurringEvent, .batch, .moveByCopy, .deleteEvent, .deleteOccurrence, .deleteFollowingOccurrences, .createReminder,
             .deleteReminder, .updateReminder, .completeReminder, .completeRecurringReminder, .calendarOperation:
            return nil
        }
    }

    /// Human-readable description of this operation. **Surfaces verbatim
    /// through the `undo_history` MCP tool's response field**, so any
    /// user-controlled title here flows through the same wire path as
    /// `executeUndo`/`executeRedo` arms — and shares the same CWE-117
    /// log-injection surface. Each title interpolation goes through `undoVisibleTitle`, which
    /// drops hidden characters and leaves quotes alone (#74 verify DA1; PR #259 rounds 6–7).
    var description: String {
        switch self {
        case .createEvent(_, let title, _):
            return "Created event: \(undoVisibleTitle(title))"
        case .deleteEvent(_, let snapshot):
            // Verify round 4, findings 11/15: the listing says it before the undo runs (#285).
            var restore = ""
            // #560 (verify r6 row 5): the listing says what the undo will do with a collision, from the same decision.
            if case .refuse(let refusal) = collisionDecision(host: TimeZone.current) {
                return "Deleted event: \(undoVisibleTitle(snapshot.title)) (undo will be refused, writing nothing: \(CollisionYield.reason(refusal)); discard_id gives this entry up)"
            }
            if snapshot.restoresFromRules {
                // #319: a single record names its window by its instants (PR #494 round 1).
                restore = snapshot.exceptions.map {
                    " (undo recreates the series and its exceptions within the checked window\($0.extraWindows.isEmpty ? "" : "s") (\(UndoOperation.windowRanges($0.windows))): \(UndoOperation.seriesExceptionsListingNote))"
                } ?? " (undo recreates the series from its rules: \(UndoOperation.seriesRulesListingNote))"
            }
            if case .writeBack = collisionDecision(host: TimeZone.current), restore.hasSuffix(")") {
                restore = String(restore.dropLast()) + "; " + UndoOperation.collisionWrittenBackListing + ")"
            }
            return "Deleted event: \(undoVisibleTitle(snapshot.title))\(restore)"
        case .deleteOccurrence(let snapshot, _):
            return "Deleted occurrence of event: \(undoVisibleTitle(snapshot.title)) (undo restores it as a one-off event)"
        case .deleteFollowingOccurrences(let title):
            return "Deleted occurrences of recurring event: \(undoVisibleTitle(title)) (undo not available)"
        case .updateEvent(_, let old, _):
            return "Updated event: \(undoVisibleTitle(old.title))"
        case .updateRecurringEvent(_, let title, _):
            return "Updated recurring event: \(undoVisibleTitle(title)) (undo not available)"
        case .updateSeries(let record):
            return "Updated recurring event: \(undoVisibleTitle(record.old.title)) (whole series; undo restores its \(SeriesUpdateUndo.list(record.fields)))"
        case .moveEvent(_, _, _, let title, _):
            return "Moved event: \(undoVisibleTitle(title))"
        case .moveByCopy(let original, let isSplit, _, _, _):
            if isSplit {
                return "Moved occurrence of event: \(undoVisibleTitle(original.title)) (split out: undo restores it as a one-off event in its original calendar and removes the copy if unchanged; if its series there already holds its original slot, nothing is recreated and the copy stays)"
            }
            return "Moved event: \(undoVisibleTitle(original.title)) (by copy: undo restores it in its original calendar and removes the copy if unchanged)"
        case .createReminder(_, let title, _):
            return "Created reminder: \(undoVisibleTitle(title))"
        case .deleteReminder(_, let snapshot):
            return "Deleted reminder: \(undoVisibleTitle(snapshot.title))"
        case .updateReminder(_, let old, _):
            return "Updated reminder: \(undoVisibleTitle(old.title))"
        case .completeReminder(_, _, _, _, let title, _, _):
            return "Completed reminder: \(undoVisibleTitle(title))"
        case .completeRecurringReminder(let before, let requestedCompleted, _):
            let action = requestedCompleted ? "Completed" : "Reopened"
            return "\(action) recurring reminder: \(undoVisibleTitle(before.title))"
        case .calendarOperation(let kind, let title):
            return "\(kind.listingVerb) calendar: \(undoVisibleTitle(title)) (undo not available)"
        case .batch(let ops):
            // Verify round 5, findings 1/2: a batch that removed series whole says it as well;
            // round 6, findings 1/2/4: unless a member's undo is refused, which refuses the whole
            // batch before any write (`batchMemberUndoRefusal`, any depth).
            let operations = "\(ops.count) operation\(ops.count == 1 ? "" : "s")"
            if batchMemberUndoRefusal != nil {
                return "Batch (\(operations); undo not available: a member deleted an occurrence and the following ones of a recurring event)"
            }
            // #560 (verify r6 row 5): a member whose undo is refused refuses the whole batch.
            if let found = firstCollisionRefusal(host: TimeZone.current) {
                return "Batch (\(operations); undo will be refused, writing nothing, because in one of its series \(CollisionYield.reason(found.refusal)); discard_id gives up every item of this entry)"
            }
            let series = seriesRecreatedFromRules
            let withExceptions = seriesRecreatedWithExceptions
            guard series + withExceptions > 0 else { return "Batch (\(operations))" }
            var parts: [String] = []
            if series > 0 {
                parts.append("undo recreates \(series) series from \(series == 1 ? "its" : "their") rules: \(UndoOperation.seriesRulesListingNote)")
            }
            if withExceptions > 0 {
                parts.append("undo recreates \(withExceptions) series and \(withExceptions == 1 ? "its" : "their") exceptions within the checked window or windows: \(UndoOperation.seriesExceptionsListingNote)")
            }
            let writtenBack = ops.filter { if case .writeBack = $0.collisionDecision(host: TimeZone.current) { return true }; return false }.count
            if writtenBack > 0 { parts.append(UndoOperation.collisionWrittenBackListing) }
            return "Batch (\(operations); \(parts.joined(separator: "; ")))"
        }
    }
}

/// Timestamped record of an operation.
struct UndoRecord {
    let id: UUID
    let operation: UndoOperation
    let timestamp: Date
    /// #538: the record names a series that the undo of its whole-series delete recreated as a new
    /// series without moving this record, because occurrences edited on their own came back as
    /// separate events (`CalendarUndoManager.markSeriesNotFollowed`). A not-found undo of it answers
    /// `UndoTargetMissingError.seriesNotFollowed`. Part of the entry: kept by everything that keeps
    /// the entry, gone with it.
    let seriesNotFollowed: Bool

    init(_ operation: UndoOperation) {
        self.init(id: UUID(), operation: operation, timestamp: Date(), seriesNotFollowed: false)
    }

    private init(id: UUID, operation: UndoOperation, timestamp: Date, seriesNotFollowed: Bool) {
        self.id = id
        self.operation = operation
        self.timestamp = timestamp
        self.seriesNotFollowed = seriesNotFollowed
    }

    /// #248 A: the same history entry holding less, with its id and timestamp, which the spec keeps
    /// stable across pop and restore; the #538 flag too.
    func narrowed(to operation: UndoOperation) -> UndoRecord {
        UndoRecord(id: id, operation: operation, timestamp: timestamp, seriesNotFollowed: seriesNotFollowed)
    }

    /// #538: the same entry, flagged.
    func flaggedSeriesNotFollowed() -> UndoRecord {
        UndoRecord(id: id, operation: operation, timestamp: timestamp, seriesNotFollowed: true)
    }
}

// MARK: - UndoManager

/// In-memory undo/redo stack for calendar and reminder operations.
/// History is lost on server restart.
actor CalendarUndoManager {
    /// #600: checked on each use; under XCTest it stops the process unless the test opted in
    /// (`LiveStoreGuard`).
    static var shared: CalendarUndoManager {
        LiveStoreGuard.check("CalendarUndoManager.shared")
        return processWide
    }
    private static let processWide = CalendarUndoManager()

    private var undoStack: [UndoRecord] = []
    private var redoStack: [UndoRecord] = []
    private let maxStackSize = 50
    private var activeHistoryID: UUID?

    /// Production code uses `shared`. The internal initializer is a test seam
    /// for the stack-discipline tests (`ReminderCompletionUndoTests`): nothing
    /// injects a manager into a handler, so a `*Source` protocol would have no
    /// consumer — the tests exercise this actor's own stack semantics.
    init() {}

    struct HistorySnapshot: Sendable {
        let entries: [(index: Int, id: String, description: String, timestamp: Date)]
        let undoCount: Int
        let redoCount: Int
    }
    struct DiscardResult: Sendable {
        let id: String
        let description: String
        let undoCount: Int
        let redoCount: Int
    }

    func historySnapshot() -> HistorySnapshot {
        HistorySnapshot(entries: history(), undoCount: undoStack.count, redoCount: redoStack.count)
    }

    func beginUndo() throws -> UndoRecord? {
        guard activeHistoryID == nil else { throw UndoHistoryError.busy }
        let record = popUndo()
        activeHistoryID = record?.id
        return record
    }
    /// What `beginRedo` found on top of the redo stack.
    enum RedoStart {
        /// Nothing to redo; the undo count is read in the same call (PR #282 round 1, finding 24).
        case empty(undoCount: Int)
        /// #247: the top record's redo writes nothing (`UndoOperation.redoWrites`), so it was removed
        /// from the redo stack, to be answered with its instruction once (maintainer decision on
        /// #247, 2026-10-07): the next redo applies to whatever is then on top. The undo stack did
        /// not move and no history operation is active; the counts, read in the same call, are the
        /// ones after the removal.
        case dropped(UndoRecord, undoCount: Int, redoCount: Int)
        /// Moved to the undo stack and active until `finishHistoryOperation` or a restore.
        case started(UndoRecord)
    }

    /// #247: the record moves to the undo stack only when its redo writes; one whose redo writes
    /// nothing leaves the redo stack and never reaches the undo stack, so its undo cannot run a
    /// second time. The check and the move happen in this one actor call, so no other undo or redo
    /// can come between them.
    func beginRedo() throws -> RedoStart {
        guard activeHistoryID == nil else { throw UndoHistoryError.busy }
        guard let top = redoStack.last else { return .empty(undoCount: undoStack.count) }
        guard top.operation.redoWrites else {
            redoStack.removeLast()
            return .dropped(top, undoCount: undoStack.count, redoCount: redoStack.count)
        }
        guard let record = popRedo() else { return .empty(undoCount: undoStack.count) }
        activeHistoryID = record.id
        return .started(record)
    }
    func finishHistoryOperation(_ record: UndoRecord) {
        if activeHistoryID == record.id { activeHistoryID = nil }
    }
    func discardUndo(expectedID: UUID) throws -> DiscardResult {
        guard activeHistoryID == nil else { throw UndoHistoryError.busy }
        guard let record = undoStack.last else { throw UndoHistoryError.empty }
        guard record.id == expectedID else { throw UndoHistoryError.stale }
        undoStack.removeLast()
        return DiscardResult(id: record.id.uuidString, description: record.operation.description,
                             undoCount: undoStack.count, redoCount: redoStack.count)
    }

    /// Record a mutation. Clears the redo stack.
    func record(_ operation: UndoOperation) {
        undoStack.append(UndoRecord(operation))
        if undoStack.count > maxStackSize {
            undoStack.removeFirst()
        }
        redoStack.removeAll()
    }

    /// #435: a move gave an event a new identifier. Older records of that event keep working: they
    /// named it by the identifier it had. The record of the move itself is recorded after this, or
    /// is the one being undone.
    func replaceEventIdentifier(_ old: String, with new: String, change: EventIdentifierChange = .sameEvent) {
        undoStack = undoStack.map { $0.narrowed(to: $0.operation.replacingEventIdentifier(old, with: new, change: change)) }
        // Cluster verify r2: the redo stack too. An undo calls this after popUndo moved its own
        // record there, so a redo of that move finds the event under the identifier it has now.
        redoStack = redoStack.map { $0.narrowed(to: $0.operation.replacingEventIdentifier(old, with: new, change: change)) }
    }

    /// #538: the reminder counterpart of `replaceEventIdentifier`, on both stacks: the undo of a
    /// reminder's delete recreated it under `new`, and its own record is on the redo stack by then.
    func replaceReminderIdentifier(_ old: String, with new: String) {
        undoStack = undoStack.map { $0.narrowed(to: $0.operation.replacingReminderIdentifier(old, with: new)) }
        redoStack = redoStack.map { $0.narrowed(to: $0.operation.replacingReminderIdentifier(old, with: new)) }
    }

    /// #536: a write that saved a reminder under `new`: the records that name it `old` move with it, as
    /// `replaceEventIdentifier` does for an event (a list in another account gives a new identifier).
    /// Returns the new identifier for the answer, nil when it is the same or empty.
    @discardableResult
    func followReminder(from old: String, to new: String) -> String? {
        guard let followed = DeleteUndoFollow.reminderIdentifierToFollow(removedID: old, newID: new) else { return nil }
        replaceReminderIdentifier(old, with: followed)
        return followed
    }

    /// #536: records an `update_reminder` that left the reminder `named` under `id`. One call, so that no
    /// other write's records come between the older records' move and this one.
    func recordReminderUpdate(named: String, id: String, oldSnapshot: ReminderSnapshot, saved: ReminderSnapshot) {
        followReminder(from: named, to: id)
        record(.updateReminder(id: id, oldSnapshot: oldSnapshot, saved: saved))
    }

    /// #538: flags every entry on both stacks that names `seriesID` (`eventIdentifiersNamed`; delete
    /// records name none) and whose undo can answer the not-followed text (#538 fix 1, R3: a kind with
    /// a `notFollowedTitle`, so not a recurring update's marker, a batch nor a move by copy, #559), and
    /// returns how many, flagged before or not. The undo of a whole-series delete calls it instead of
    /// `replaceEventIdentifier` when it did not follow.
    func markSeriesNotFollowed(_ seriesID: String) -> Int {
        guard !seriesID.isEmpty else { return 0 }
        var count = 0
        func mark(_ record: UndoRecord) -> UndoRecord {
            guard record.operation.notFollowedTitle != nil, record.operation.eventIdentifiersNamed.contains(seriesID) else { return record }
            count += 1
            return record.flaggedSeriesNotFollowed()
        }
        undoStack = undoStack.map(mark)
        redoStack = redoStack.map(mark)
        return count
    }

    /// Test seam (#538): whether the entry with `id` carries the flag, on either stack.
    func isSeriesNotFollowed(_ id: UUID) -> Bool? {
        (undoStack + redoStack).first { $0.id == id }?.seriesNotFollowed
    }

    /// #435: whether a write gave the event a new identifier. Through a stand-in the series'
    /// identifier `S` resolves to an occurrence's own `S/RID=…`, which is the same series, not a
    /// new identifier (cluster verify r2).
    static func identifierChanged(from old: String, to new: String) -> Bool {
        guard !new.isEmpty else { return false }
        return (DetachedOccurrenceSpan.seriesIdentifier(of: new) ?? new) != (DetachedOccurrenceSpan.seriesIdentifier(of: old) ?? old)
    }

    /// Pop the most recent operation for undoing.
    func popUndo() -> UndoRecord? {
        guard let record = undoStack.popLast() else { return nil }
        redoStack.append(record)
        return record
    }

    /// Pop the most recent undone operation for redoing.
    /// #191 — a FAILED executeUndo must not consume the entry. Contract: call
    /// ONLY immediately after the corresponding popUndo threw during execution —
    /// popUndo moved the record to the redo stack, so drop that copy and
    /// re-append the record to the undo stack.
    func restoreFailedUndo(_ record: UndoRecord) {
        finishHistoryOperation(record)
        redoStack.removeAll { $0.id == record.id }
        undoStack.append(record)
    }

    /// #248 A: a batch undo that failed after some members were written. Same call contract as
    /// `restoreFailedUndo`; puts back the record narrowed to `remaining`, the members not yet
    /// restored, under the same id, so the next undo does not recreate the others again.
    func restoreFailedUndo(_ record: UndoRecord, remaining: UndoOperation) {
        restoreFailedUndo(record.narrowed(to: remaining))
    }

    /// #287: a partial restore. Same call contract as `restoreFailedUndo`: puts back the record
    /// narrowed to `kept`, under the same id, and leaves a redo record of `restored` (a new id), as a
    /// whole batch undo leaves its record, so the next redo answers for the restored items instead of
    /// reaching an older undone operation (PR #496 round 1).
    func finishPartialUndo(_ record: UndoRecord, kept: UndoOperation, restored: UndoOperation) {
        restoreFailedUndo(record, remaining: kept)
        redoStack.append(UndoRecord(restored))
    }

    /// #191 — symmetric restore for a failed executeRedo (same call contract).
    func restoreFailedRedo(_ record: UndoRecord) {
        finishHistoryOperation(record)
        undoStack.removeAll { $0.id == record.id }
        redoStack.append(record)
    }

    /// A record whose undo can never succeed (the target occurrence no longer
    /// exists under that identifier) must not be put back: re-appending it
    /// jams every older entry behind an always-failing head. Same call contract
    /// as `restoreFailedUndo` — only immediately after the popUndo that threw.
    func discardFailedUndo(_ record: UndoRecord) {
        finishHistoryOperation(record)
        // Destructive, so verify it is the record popUndo just moved: a
        // contract slip must not destroy an unrelated entry.
        if let top = redoStack.last, top.id == record.id { redoStack.removeLast() }
    }

    /// Symmetric discard for a permanently failed executeRedo.
    func discardFailedRedo(_ record: UndoRecord) {
        finishHistoryOperation(record)
        if let top = undoStack.last, top.id == record.id { undoStack.removeLast() }
    }

    func popRedo() -> UndoRecord? {
        guard let record = redoStack.popLast() else { return nil }
        undoStack.append(record)
        return record
    }

    /// Get undo history (newest first).
    func history() -> [(index: Int, id: String, description: String, timestamp: Date)] {
        return undoStack.enumerated().reversed().map { (index, record) in
            (index: index, id: record.id.uuidString, description: record.operation.description, timestamp: record.timestamp)
        }
    }

    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }
    var undoCount: Int { undoStack.count }
    var redoCount: Int { redoStack.count }
}

// MARK: - Undo failure classification

/// Thrown by executeUndo/executeRedo when the recorded target can no longer be
/// acted on and never will be (e.g. a recurring reminder's identifier now
/// resolves to a later occurrence). Distinct from transient failures such as
/// a store that cannot find the item right now, which keep their history
/// entry for a retry (#191).
///
/// A batch member whose write throws this is dropped from its batch without a
/// retry or the user's agreement (`UndoOperation.batchUndoFailure`, #248), so
/// throw it only for a member no retry can restore. The #244 marker's refusal
/// runs in the batch pre-check first (PR #282 round 3, findings 15 and 39). One
/// delete member's write does throw it since #285: restoring a series' exceptions
/// failed and deleting the recreated series again failed too (a retry would
/// create a second series). The `undo` description says that entry, or that
/// batch member, is dropped (PR #318 verify round 3).
///
/// `message` MUST be author-controlled literal text; any store-derived value
/// interpolated into it (today: the reminder title) MUST pass
/// `EventKitErrorSanitizer.sanitizeForInterpolation` first. That is the
/// condition under which this type conforms to `TrustedErrorMessage`.
struct UnrecoverableUndoError: LocalizedError, Sendable {
    let message: String
    var errorDescription: String? { message }
}

/// Author-controlled message (the title is passed through
/// `sanitizeForInterpolation`), so it may reach the client verbatim — without
/// this the explicit permanent-failure message flattens to `error_unknown`.
extension UnrecoverableUndoError: TrustedErrorMessage {}

extension UndoOperation {
    /// The record for a completion write. A recurring snapshot gets the
    /// identity-guarded record only when it can ever match again
    /// (`isIdentifiable`); otherwise the legacy identifier-keyed record, which
    /// restores an unchanged item correctly instead of being discarded on its
    /// first undo with a misleading reason.
    static func forCompletion(before: ReminderCompletionSnapshot, requestedCompleted: Bool, savedTitle: String, savedCompletionDate: Date?) -> UndoOperation {
        if before.hasRecurrence && before.isIdentifiable {
            return .completeRecurringReminder(before: before, requestedCompleted: requestedCompleted, redoCompletionDate: savedCompletionDate)
        }
        return .completeReminder(id: before.id, wasCompleted: before.isCompleted, requestedCompleted: requestedCompleted,
                                 completionDate: before.completionDate, title: savedTitle, redoCompletionDate: savedCompletionDate,
                                 wasRecurring: before.hasRecurrence)
    }

    /// #243: the one record of a reminder batch delete (`delete_reminders_batch`,
    /// `cleanup_completed_reminders`), holding only the reminders the call removed, in the order it
    /// removed them; one undo restores them all, as for `delete_events_batch` (#185). `nil` when it
    /// removed none, so the call pushes no entry that undo would pop instead of an older operation.
    /// #538: each removed reminder with the identifier it had, read before its removal.
    static func reminderBatchDelete(_ removed: [(id: String, snapshot: ReminderSnapshot)]) -> UndoOperation? {
        removed.isEmpty ? nil : .batch(removed.map { .deleteReminder(id: $0.id, snapshot: $0.snapshot) })
    }
}

extension UndoOperation {
    /// The completion write an undo (`undo: true`) or redo (`undo: false`) of a
    /// completion record performs (#196). Pure, so a regression in the mapping —
    /// e.g. a redo that infers `!wasCompleted` — fails a unit test instead of
    /// reopening a reminder on device. `nil` for records that are not completions.
    func completionWrite(undo: Bool, now: Date) -> ReminderCompletionWrite? {
        switch self {
        case .completeReminder(_, let wasCompleted, let requestedCompleted, let completionDate, _, let redoCompletionDate, _):
            return undo ? ReminderCompletionWrite.plan(isCompleted: wasCompleted, recorded: completionDate, now: now)
                        : ReminderCompletionWrite.plan(isCompleted: requestedCompleted, recorded: redoCompletionDate, now: now)
        case .completeRecurringReminder(let before, let requestedCompleted, let redoCompletionDate):
            return undo ? ReminderCompletionWrite.plan(isCompleted: before.isCompleted, recorded: before.completionDate, now: now)
                        : ReminderCompletionWrite.plan(isCompleted: requestedCompleted, recorded: redoCompletionDate, now: now)
        default:
            return nil
        }
    }
}

extension UndoOperation {
    /// #247: what `redo` answers for a record whose redo writes nothing, or nil when it writes.
    /// Only completions are written again: a create, delete, update or move redo would need the
    /// identifiers the undo produced, which the record does not hold, so the answer names the tool
    /// that repeats the operation. Titles through `undoVisibleTitle`, no identifier (an update-undo
    /// across accounts changes it, #246). Exhaustive, so a new record kind must be classified to
    /// compile (#196 convention).
    var redoInstruction: String? {
        // Not what becomes of the entry: `handleRedo` drops it and says so (maintainer decision on #247).
        let nothingWritten = " Nothing was written."
        switch self {
        case .completeReminder, .completeRecurringReminder:
            return nil
        case .createEvent(_, let title, _):
            return "Cannot redo the creation of event '\(undoVisibleTitle(title))': redo does not create items again. Use create_event to create it again." + nothingWritten
        case .deleteEvent(_, let snapshot):
            return "Cannot redo the deletion of event '\(undoVisibleTitle(snapshot.title))': redo does not delete the restored event. Use delete_event to delete it again." + nothingWritten
        case .deleteOccurrence(let snapshot, _):
            // #244: the undo brought the occurrence back as a one-off event, not into its series.
            return "Cannot redo the deletion of an occurrence of event '\(undoVisibleTitle(snapshot.title))': redo does not delete the one-off event the undo restored. Use delete_event to delete it again." + nothingWritten
        case .deleteFollowingOccurrences(let title):
            // #244: its undo always fails and discards the record, so it never reaches the redo stack.
            return "Cannot redo the deletion of occurrences of recurring event '\(undoVisibleTitle(title))': that delete was not undone, so there is nothing to redo." + nothingWritten
        case .updateEvent(_, let oldSnapshot, _):
            return "Cannot redo the update of event '\(undoVisibleTitle(oldSnapshot.title))': redo does not apply updates again, so it stays as the undo left it. Use update_event to apply the changes again." + nothingWritten
        case .updateRecurringEvent(_, let title, _):
            // Its undo always fails and discards the record, so it never reaches the redo stack.
            return "Cannot redo the update of recurring event '\(undoVisibleTitle(title))': that update was not undone, so there is nothing to redo." + nothingWritten
        case .updateSeries(let record):
            // #263: like a one-off update, redo does not write the update again.
            return "Cannot redo the update of recurring event '\(undoVisibleTitle(record.old.title))': redo does not apply updates again, so it stays as the undo left it. Use update_event with span 'all' to apply the changes again." + nothingWritten
        case .moveEvent(_, _, _, let title, _):
            return "Cannot redo the move of event '\(undoVisibleTitle(title))': redo does not move events again. Use move_events_batch to move it again." + nothingWritten
        case .moveByCopy(let original, _, _, _, _):
            // #466: before, this was a `.deleteEvent` record, whose redo also wrote nothing (#247).
            return "Cannot redo the move of event '\(undoVisibleTitle(original.title))': redo does not move events again. Use move_events_batch to move it again. If the undo left the copy in the calendar it was moved to, moving the event again adds a second one there: check that calendar first." + nothingWritten
        case .createReminder(_, let title, _):
            return "Cannot redo the creation of reminder '\(undoVisibleTitle(title))': redo does not create items again. Use create_reminder to create it again." + nothingWritten
        case .deleteReminder(_, let snapshot):
            return "Cannot redo the deletion of reminder '\(undoVisibleTitle(snapshot.title))': redo does not delete the restored reminder. Use delete_reminder to delete it again." + nothingWritten
        case .updateReminder(_, let oldSnapshot, _):
            return "Cannot redo the update of reminder '\(undoVisibleTitle(oldSnapshot.title))': redo does not apply updates again, so it stays as the undo left it. Use update_reminder to apply the changes again." + nothingWritten
        case .calendarOperation(let kind, let title):
            // #273: its undo always fails and discards the record, so it never reaches the redo stack.
            return "Cannot redo the \(kind.noun) of calendar '\(undoVisibleTitle(title))': that \(kind.noun) was not undone, so there is nothing to redo." + nothingWritten
        case .batch(let operations):
            // A batch writes on redo only when every member does.
            if !operations.isEmpty, operations.allSatisfy({ $0.redoInstruction == nil }) { return nil }
            let count = operations.count
            // #244: a delete_events_batch record holds whole-event and occurrence deletes; both come
            // back as events, which delete_events_batch deletes again.
            if !operations.isEmpty, operations.allSatisfy({
                switch $0 {
                case .deleteEvent, .deleteOccurrence, .deleteFollowingOccurrences: return true
                default: return false
                }
            }) {
                return "Cannot redo the deletion of \(count) event\(count == 1 ? "" : "s"): redo does not delete the restored events. Use delete_events_batch to delete them again." + nothingWritten
            }
            if !operations.isEmpty, operations.allSatisfy({ if case .deleteReminder = $0 { return true }; return false }) {
                return "Cannot redo the deletion of \(count) reminder\(count == 1 ? "" : "s"): redo does not delete the restored reminders. Use delete_reminders_batch to delete them again." + nothingWritten
            }
            return "Cannot redo this batch of \(count) operation\(count == 1 ? "" : "s"): redo does not repeat them. Repeat them with the tools that made them." + nothingWritten
        }
    }

    /// #247: whether a redo of this record writes anything. `CalendarUndoManager.beginRedo` moves
    /// only such records; derived from `redoInstruction` so the two cannot disagree.
    var redoWrites: Bool { redoInstruction == nil }
}

enum UndoFailureDisposition: Equatable {
    case restore   // transient: keep the entry so the user can fix and retry (#191)
    case discard   // permanent: drop the entry so older operations stay reachable

    static func of(_ error: Error) -> Self {
        error is UnrecoverableUndoError ? .discard : .restore
    }
}

/// Fixed, author-controlled errors; a failed request leaves the stacks unchanged.
enum UndoHistoryError: LocalizedError, Sendable, TrustedErrorMessage {
    case busy, empty, stale
    var errorDescription: String? {
        switch self {
        case .busy: return "An undo or redo is in progress. Retry after it finishes."
        case .empty: return "No undo history record is available to discard."
        case .stale: return "The undo history changed. Read undo_history and select the current top record ID."
        }
    }
}

/// #538 fix 1 (R4): what gave an event the identifier `CalendarUndoManager.replaceEventIdentifier`
/// moves records to. A #263 whole-series update record names the series as it was, with its
/// occurrences, and its undo compares the series' external identifier: it follows the same series
/// under a new identifier, and not a series the undo of its delete wrote anew.
enum EventIdentifierChange: Sendable, Equatable {
    /// The same event, now under another identifier: a move or a calendar update and their undos
    /// (#435, #484). Every record that names it follows.
    case sameEvent
    /// A new event written from a removed one's snapshot by the undo of its delete (#538). A #263
    /// whole-series update record does not follow.
    case recreated
}
