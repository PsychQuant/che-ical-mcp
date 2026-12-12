import EventKit
import Foundation

/// The fields of an `update_event` call, as `EventKitManager.updateEvent` takes them.
struct EventUpdateRequest: Sendable {
    let identifier: String
    /// The keys of the call: through an occurrence's own id, `DetachedOccurrenceSpan` allows a
    /// closed list of them (#416). The call's keys and not the values below, so that a parameter
    /// added later is refused there until someone classifies it.
    let fields: Set<String>
    var title: String? = nil
    var startDate: Date? = nil
    var endDate: Date? = nil
    var notes: String? = nil
    var location: String? = nil
    var url: String? = nil
    var calendarName: String? = nil
    var calendarSource: String? = nil
    /// #604: `calendar_id`, which wins over the name and source and must agree with them.
    var calendarID: String? = nil
    var isAllDay: Bool? = nil
    var alarmOffsets: [Int]? = nil
    var recurrenceRule: RecurrenceRuleInput? = nil
    var clearRecurrence = false
    var structuredLocation: StructuredLocationInput? = nil
    var span: EKSpan = .thisEvent
    var occurrenceDate: Date? = nil
    var applyToAll = false
    var timezone: TimeZone? = nil
    var clearTimezone = false
    /// The first endpoint that needed a skipped-midnight fallback. It requires an all-day result.
    var skippedMidnightEndpoint: String? = nil
    /// #657: one of `EventAvailabilityInput.names`, written where the calendar supports it.
    var availability: String? = nil
    /// #628: minutes, 0 clearing it.
    var travelTimeMinutes: Int? = nil
}

/// The fields of a `create_event` call (or one `create_events_batch` item), as
/// `EventKitManager.createEvent` takes them.
struct EventCreateRequest: Sendable {
    let title: String
    let startDate: Date
    let endDate: Date
    var notes: String? = nil
    var location: String? = nil
    var url: String? = nil
    var calendarName: String? = nil
    var calendarSource: String? = nil
    /// #604: `calendar_id`, which wins over the name and source and must agree with them.
    var calendarID: String? = nil
    var isAllDay = false
    var alarmOffsets: [Int]? = nil
    var recurrenceRule: RecurrenceRuleInput? = nil
    var structuredLocation: StructuredLocationInput? = nil
    var timezone: TimeZone? = nil
    /// #657: one of `EventAvailabilityInput.names`, written where the calendar supports it.
    var availability: String? = nil
    /// #628: minutes.
    var travelTimeMinutes: Int? = nil
}

/// A create's saved event, and whether it was an existing duplicate (`skipped`).
struct EventCreateValue: Sendable, Equatable {
    let event: EventWriteValue
    let isDuplicate: Bool
    /// #544: the series a skipped retry with exclusions was checked against, when the match was an
    /// occurrence edited on its own (`CreateEventResult.seriesIdentifier`); nil otherwise.
    var existingSeriesIdentifier: String? = nil

    /// The identifier the create handlers answer: the series' for such a retry, else the event's.
    var answeredIdentifier: String? { existingSeriesIdentifier ?? event.eventIdentifier }
}

/// The saved event, as the write handlers read it for their response.
struct EventWriteValue: Sendable, Equatable {
    let eventIdentifier: String?
    let title: String?
    let isAllDay: Bool
    let startDate: Date
    let endDate: Date
    /// Set only by `update_event` when the save was of one occurrence edited on its own (span
    /// "this"): the identifier of its series after the save (#268 verify round 2).
    var seriesIdentifier: String? = nil
    /// Set only by `update_event` when `occurrence_date` matched one occurrence of a series (not
    /// span "all"): that occurrence's start before the update, and the zone it was matched in
    /// (#383 verify).
    var matchedOccurrence: MatchedOccurrence? = nil
    /// #506: set only by `update_event` when #503's check went up to a horizon on a series it could
    /// not list whole: the end of what it compared, and the zone to show it in.
    var deletionsChecked: DeletionCheckHorizon? = nil
    /// #590: the calendar the event was saved in (or, for a skipped create, the calendar the
    /// existing duplicate is in); the only calendar `create_events_batch` searches for similar events.
    var calendarIdentifier: String? = nil
    /// #591: that calendar's name, read off the same calendar object (no other read), for the
    /// `calendar` of a failed similar-events search.
    var calendarTitle: String? = nil
    /// #657: the event's availability read after the save (for a skipped create, the existing
    /// event's); nil when the calendar keeps none.
    var availability: String? = nil
    /// #657: the answer of the write's own support check for the value the call passed (made before
    /// the save, against the calendar the event is saved in); nil when the call passed none, or for a
    /// skipped create, which writes nothing.
    var availabilitySupported: Bool? = nil
    /// #628: the travel time in minutes read after the save (for a skipped create, the existing
    /// event's); nil when it cannot be read here.
    var travelTimeMinutes: Int? = nil
}

/// #506: what #503's deleted-occurrence check compared, on a series it could not list whole: every
/// slot the write reached before `until` (at or after now plus two years).
struct DeletionCheckHorizon: Sendable, Equatable {
    let until: Date
    let zone: TimeZone?
}

/// The occurrence an `update_event` call's `occurrence_date` matched (#383 verify).
struct MatchedOccurrence: Sendable, Equatable {
    let start: Date
    let zone: TimeZone?
}

/// `update_event`'s `occurrence_start`: the matched occurrence's start as ISO 8601 with the offset
/// of the zone it was matched in, this Mac's zone for a floating event (#383 verify).
enum OccurrenceStart {
    static func string(_ start: Date, zone: TimeZone?) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        formatter.timeZone = zone ?? .current
        return formatter.string(from: start)
    }
}

/// Narrow seam for the event write handlers (CLAUDE.md "Test Seam Convention"): #268, so a test
/// can return a saved event whose identifier differs from the one the call named; #372, so the
/// all-day offset warnings of `create_event`, `create_events_batch` and `update_event` are tested
/// through the handlers.
protocol EventWriteSource: Sendable {
    func updateEventValue(_ request: EventUpdateRequest) async throws -> EventWriteValue
    func createEventValue(_ request: EventCreateRequest) async throws -> EventCreateValue
    /// `create_events_batch`'s advisory lookup of existing events with a similar title (kept on the
    /// seam so a handler test does not read the host's calendars).
    /// #590: events similar to `title` in that calendar only, leaving out `excluding` (the batch's own events).
    func similarEventValues(title: String, calendarIdentifier: String, excluding: Set<String>, limit: Int) async throws -> [SimilarEventValue]
    /// #383: the zone `update_event` reads an offset-less `occurrence_date` in, the zone its search
    /// takes the day boundary in (`EventKitManager.occurrenceDateTimeZone`, shared with
    /// `delete_event` and `move_events_batch` since #270).
    func occurrenceDateTimeZone(identifier: String) async throws -> TimeZone?
}

/// An existing event `create_events_batch` names as similar to a batch title.
struct SimilarEventValue: Sendable, Equatable {
    let eventIdentifier: String?
    let title: String?
    let calendarTitle: String
    let startDate: Date
}

extension EventWriteValue {
    init(_ event: EKEvent, seriesIdentifier: String? = nil) {
        self.init(eventIdentifier: event.eventIdentifier, title: event.title, isAllDay: event.isAllDay,
                  startDate: event.startDate, endDate: event.endDate, seriesIdentifier: seriesIdentifier,
                  calendarIdentifier: event.calendar?.calendarIdentifier, calendarTitle: event.calendar?.title,
                  availability: EventAvailabilityInput.name(of: event.availability),
                  travelTimeMinutes: EventTravelTime.minutes(EventTravelTime.seconds(of: event)))
    }
}

extension EventKitManager: EventWriteSource {
    func updateEventValue(_ request: EventUpdateRequest) async throws -> EventWriteValue {
        let saved = try await updateEvent(
            identifier: request.identifier, fields: request.fields, title: request.title,
            startDate: request.startDate, endDate: request.endDate,
            notes: request.notes, location: request.location, url: request.url,
            calendarName: request.calendarName, calendarSource: request.calendarSource, calendarID: request.calendarID,
            isAllDay: request.isAllDay, alarmOffsets: request.alarmOffsets,
            recurrenceRule: request.recurrenceRule, clearRecurrence: request.clearRecurrence,
            structuredLocation: request.structuredLocation, span: request.span,
            occurrenceDate: request.occurrenceDate, applyToAll: request.applyToAll,
            timezone: request.timezone, clearTimezone: request.clearTimezone,
            skippedMidnightEndpoint: request.skippedMidnightEndpoint, availability: request.availability,
            travelTimeMinutes: request.travelTimeMinutes)
        var value = EventWriteValue(saved.event, seriesIdentifier: saved.seriesIdentifier)
        value.matchedOccurrence = saved.matchedOccurrence
        value.deletionsChecked = saved.deletionsChecked
        value.availabilitySupported = saved.availabilitySupported
        return value
    }

    func createEventValue(_ request: EventCreateRequest) async throws -> EventCreateValue {
        let result = try await createEvent(
            title: request.title, startDate: request.startDate, endDate: request.endDate,
            notes: request.notes, location: request.location, url: request.url,
            calendarName: request.calendarName, calendarSource: request.calendarSource, calendarID: request.calendarID,
            isAllDay: request.isAllDay, alarmOffsets: request.alarmOffsets,
            recurrenceRule: request.recurrenceRule, structuredLocation: request.structuredLocation,
            timezone: request.timezone, availability: request.availability, travelTimeMinutes: request.travelTimeMinutes)
        var event = EventWriteValue(result.event)
        event.availabilitySupported = result.availabilitySupported
        return EventCreateValue(event: event, isDuplicate: result.isDuplicate, existingSeriesIdentifier: result.seriesIdentifier)
    }

    func similarEventValues(title: String, calendarIdentifier: String, excluding: Set<String>, limit: Int) async throws -> [SimilarEventValue] {
        try await findSimilarEvents(title: title, calendarIdentifier: calendarIdentifier, excluding: excluding, limit: limit).map {
            SimilarEventValue(eventIdentifier: $0.eventIdentifier, title: $0.title,
                              calendarTitle: $0.calendar.title, startDate: $0.startDate)
        }
    }
}
