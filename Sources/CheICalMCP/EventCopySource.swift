import Foundation
import MCP

struct EventCopyValue: Sendable {
    let eventIdentifier: String?
    let title: String?
    /// Set when copy_event moved the event (`delete_original`), #226.
    var move: EventMoveResult? = nil
    /// A plain copy's fields the saved copy did not keep (#272); a move reports them in `move`.
    var notCarriedOver: [String] = []
}
/// #226: one move's outcome plus the event title for the response.
struct EventMoveValue: Sendable {
    let result: EventMoveResult
    let title: String?
}
/// #605: the target of `copy_event` and `move_events_batch`: a name, narrowed by a source, or an id.
struct TargetCalendar: Equatable {
    let name: String?
    let source: String?
    let id: String?

    init(_ arguments: [String: Value]) throws {
        name = arguments["target_calendar"]?.stringValue
        source = arguments["target_calendar_source"]?.stringValue
        id = arguments["target_calendar_id"]?.stringValue
        guard name != nil || id != nil else {
            throw ToolError.invalidParameter("target_calendar or target_calendar_id is required")
        }
    }

    /// The answer repeats the name and the id the call gave.
    var responseFields: [String: Any] {
        var fields: [String: Any] = [:]
        if let name { fields["target_calendar"] = name }
        if let id { fields["target_calendar_id"] = id }
        return fields
    }
}

protocol EventCopySource: Sendable {
    func copyEventValue(identifier: String, toCalendarName: String?, toCalendarSource: String?, toCalendarID: String?, deleteOriginal: Bool) async throws -> EventCopyValue
    func moveEventValue(identifier: String, occurrenceDate: Date?, span: EventMovePolicy.Span,
                        toCalendarName: String?, toCalendarSource: String?, toCalendarID: String?) async throws -> EventMoveValue
    /// The event's own time zone, for parsing occurrence dates the way `delete_event` does. Throws
    /// when calendar access fails (#270 verify), rather than returning a host-zone fallback.
    func eventTimeZone(identifier: String) async throws -> TimeZone?
}
extension EventKitManager: EventCopySource {
    func copyEventValue(identifier: String, toCalendarName: String?, toCalendarSource: String?, toCalendarID: String?, deleteOriginal: Bool) async throws -> EventCopyValue {
        if deleteOriginal {
            let moved = try await moveEventForCopyTool(identifier: identifier, toCalendarName: toCalendarName,
                                                       toCalendarSource: toCalendarSource, toCalendarID: toCalendarID)
            return EventCopyValue(eventIdentifier: moved.result.eventIdentifier, title: moved.title, move: moved.result)
        }
        let copied = try await copyEvent(identifier: identifier, toCalendarName: toCalendarName,
                                         toCalendarSource: toCalendarSource, toCalendarID: toCalendarID)
        return EventCopyValue(eventIdentifier: copied.event.eventIdentifier, title: copied.event.title,
                              notCarriedOver: copied.notCarriedOver)
    }
    func eventTimeZone(identifier: String) async throws -> TimeZone? {
        // The same lookup as delete_event (#270): access ensured first (verify round 2 #2), then
        // the refreshed event (#271).
        try await occurrenceDateTimeZone(identifier: identifier)
    }
    func moveEventValue(identifier: String, occurrenceDate: Date?, span: EventMovePolicy.Span,
                        toCalendarName: String?, toCalendarSource: String?, toCalendarID: String?) async throws -> EventMoveValue {
        let moved = try await moveEvent(identifier: identifier, occurrenceDate: occurrenceDate, span: span,
                                        toCalendarName: toCalendarName, toCalendarSource: toCalendarSource, toCalendarID: toCalendarID)
        return EventMoveValue(result: moved.result, title: moved.title)
    }
}
