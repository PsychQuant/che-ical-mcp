import EventKit
import MCP

/// #657: the `availability` argument of `create_event`, `create_events_batch` and `update_event`, and
/// the `availability` an event read or a write response reports.
enum EventAvailabilityInput {
    /// The values the argument takes, in the order texts list them.
    static let names = ["busy", "free", "tentative", "unavailable"]

    /// The value of `key`, or nil when it is absent or JSON null. Anything else than one of `names`
    /// is refused, so a misspelled value does not leave the calendar's default in place silently.
    static func parse(_ arguments: [String: Value], key: String = "availability") throws -> String? {
        guard let value = arguments[key], value != .null else { return nil }
        guard let text = value.stringValue, availability(named: text) != nil else {
            throw ToolError.invalidParameter("\(key) must be one of \(names.joined(separator: ", ")).")
        }
        return text
    }

    static func availability(named name: String) -> EKEventAvailability? {
        switch name {
        case "busy": return .busy
        case "free": return .free
        case "tentative": return .tentative
        case "unavailable": return .unavailable
        default: return nil
        }
    }

    /// The name of a stored value; nil for `.notSupported` (the calendar keeps no availability for
    /// its events) and for a value this server does not know.
    static func name(of availability: EKEventAvailability) -> String? {
        switch availability {
        case .busy: return "busy"
        case .free: return "free"
        case .tentative: return "tentative"
        case .unavailable: return "unavailable"
        case .notSupported: return nil
        @unknown default: return nil
        }
    }

    /// The response fields of a write that passed `availability`: the value read off the event after
    /// the save (left out when the calendar reports none), and a note when it is not the value asked
    /// for. Nothing for a call that did not pass it.
    static func responseFields(requested: String?, saved: String?, skipped: Bool) -> [String: Any] {
        guard let requested else { return [:] }
        var fields: [String: Any] = [:]
        if let saved { fields["availability"] = saved }
        if skipped {
            if saved != requested {
                fields["availability_note"] = "This call wrote nothing: the existing event was left as it is, availability included."
            }
        } else if saved != requested {
            fields["availability_note"] = saved == nil
                ? "This calendar keeps no availability for its events, so \(requested) was not written."
                : "This calendar does not support \(requested) for events, so its availability was not changed to it."
        }
        return fields
    }
}
