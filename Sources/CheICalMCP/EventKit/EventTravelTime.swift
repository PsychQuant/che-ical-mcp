import CheICalMCPObjC
import EventKit
import MCP

/// #628: an event's travel time (Calendar's Travel Time field). EventKit has no public API for it;
/// `EKEvent` keeps it under the undocumented `travelTime` key, in seconds. Every read and write goes
/// through `CheICalEventTravelTime` / `CheICalEventSetTravelTime`, which check that the key exists
/// and catch an Objective-C exception in their own frame (as #288 does), so a macOS whose EventKit
/// drops the key gives `TRAVEL_TIME_UNSUPPORTED` instead of ending the process.
enum EventTravelTime {
    static let key = "travel_time_minutes"
    /// One day, in minutes.
    static let maxMinutes = 1440
    static let unsupportedMessage = "TRAVEL_TIME_UNSUPPORTED: this Mac's EventKit has no travel time on events (an undocumented field), so travel_time_minutes cannot be written. Nothing was written."

    /// The value of `key`, or nil when it is absent or JSON null; an integer from 0 to 1440, where 0
    /// clears the travel time. Anything else is refused before anything is written.
    static func parse(_ arguments: [String: Value]) throws -> Int? {
        guard let raw = arguments[key], raw != .null else { return nil }
        let minutes = try InputValidation.requireIntIfPresent(arguments, key: key, default: 0)
        guard (0...maxMinutes).contains(minutes) else {
            throw ToolError.invalidParameter("\(key) must be an integer from 0 to \(maxMinutes) (minutes; 0 clears it).")
        }
        return minutes
    }

    /// The travel time in seconds; nil when it cannot be read here, or is not a finite number of
    /// seconds from 0 to a year (review round 1: a NaN would trap the conversion to minutes).
    static func seconds(of event: EKEvent) -> Double? {
        var seconds: TimeInterval = 0
        var exceptionName: NSString?
        guard CheICalEventTravelTime(event, &seconds, &exceptionName), seconds.isFinite, (0...31_536_000).contains(seconds) else { return nil }
        return seconds
    }

    /// Whether two recorded travel times are the same for undo's comparisons: equal to the whole
    /// second, and the same when either could not be read (unknown is not a change, review round 1).
    static func same(_ one: Double?, _ other: Double?) -> Bool {
        guard let one, let other else { return true }
        // Review round 6: also the minutes the tools show (29.6 s and 30.4 s round alike).
        return one.rounded() == other.rounded() && minutes(one) == minutes(other)
    }

    /// Review round 2: both read, and equal to the whole second. "Already back at the value undo
    /// writes" and "the update left it as it was" need a value on both sides; unknown proves neither.
    static func sameKnown(_ one: Double?, _ other: Double?) -> Bool {
        guard let one, let other else { return false }
        return one.rounded() == other.rounded()
    }

    /// Whether the key is there to be written on this event; nothing is read or written. `updateEvent`
    /// asks before it assigns any field, so its refusal comes before the first write (#373).
    static func canWrite(_ event: EKEvent) -> Bool {
        CheICalEventCanSetTravelTime(event)
    }

    /// Writes `seconds`; false, with nothing written, when it cannot be written here.
    @discardableResult
    static func write(_ seconds: Double, to event: EKEvent) -> Bool {
        var exceptionName: NSString?
        return CheICalEventSetTravelTime(event, seconds, &exceptionName)
    }

    /// Whole minutes, as the tools give and take them.
    static func minutes(_ seconds: Double?) -> Int? {
        guard let seconds, seconds.isFinite else { return nil }
        return Int(exactly: (seconds / 60).rounded())
    }

    /// The response fields of a write that passed a value: the minutes read off the event after the
    /// save, and a note when they are not the value passed. Nothing for a call that passed none.
    static func responseFields(requested: Int?, saved: Int?, skipped: Bool) -> [String: Any] {
        guard let requested else { return [:] }
        var fields: [String: Any] = [:]
        if let saved { fields[key] = saved }
        guard saved != requested else { return fields }
        fields["travel_time_note"] = skipped
            ? "This call wrote nothing: the existing event was left as it is, travel time included."
            : "The event read back with \(saved.map { "\($0) minutes of" } ?? "no") travel time after the save, not \(requested) minutes."
        return fields
    }
}
