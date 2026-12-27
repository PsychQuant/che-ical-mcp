import CryptoKit
import Darwin
import Foundation
import MCP

/// #743: the judgement of the plugin's `PreToolUse` hook (`plugin/hooks/multi-day-guard.sh`), behind
/// `--check-event-input`. A timed event over whole days covers the calendar's week view from morning to night,
/// where an all-day event is one banner, so a call that would write one is refused before it runs:
/// - a row of 24 hours or longer with a whole-day shape: always. The same days as an all-day event say the same;
/// - any other row of 24 hours or longer: once. The same call of the same session passes the second time, for an
///   event that really runs without a break.
///
/// It lives in the server's binary so that a value is read by the parser the server uses (`FlexibleDate`) and
/// checked by the server's argument check (`ToolArgumentCheck`). What the server would refuse passes here.
/// Contract: openspec/specs/multi-day-period-guard/spec.md.
enum MultiDayGuard {
    static let option = "--check-event-input"

    private static let servers = ["mcp__plugin_che-ical-mcp_ical__", "mcp__che-ical-mcp__"]
    private static let day: TimeInterval = 86_400

    private struct HookInput: Decodable {
        let session: String?
        let tool: String
        let arguments: [String: Value]

        enum CodingKeys: String, CodingKey {
            case session = "session_id", tool = "tool_name", arguments = "tool_input"
        }
    }

    /// The first day of an all-day event and the day after its last, each as midnight UTC of that date.
    private struct Days {
        var first: Date
        var after: Date
        var length: TimeInterval { after.timeIntervalSince(first) }
    }

    private struct LongRow {
        let index: Int
        let start: String
        let end: String
        let days: Days?     // nil: clock times, no whole-day shape
    }

    /// What the hook prints: a deny object, or nil when the call passes. Input it cannot read passes.
    static func answer(to input: Data, dataDirectory: String?, macZone: TimeZone, now: Date) -> String? {
        guard let call = try? JSONDecoder().decode(HookInput.self, from: input),
              let server = servers.first(where: call.tool.hasPrefix) else { return nil }
        let tool = String(call.tool.dropFirst(server.count))
        guard ["create_event", "create_events_batch", "update_event"].contains(tool),
              (try? ToolArgumentCheck.check(tool: tool, arguments: call.arguments)) != nil else { return nil }

        let long = rows(of: tool, call.arguments).compactMap { judge($0.row, index: $0.index, macZone: macZone, now: now) }
        let periods = long.filter { $0.days != nil }
        guard !periods.isEmpty || (!long.isEmpty && isFirstRefusal(call, dataDirectory: dataDirectory, now: now)) else {
            return nil
        }
        return deny(reason(tool: tool, periods: periods, long: long))
    }

    /// The rows the server's argument check accepts, with their place in the batch.
    private static func rows(of tool: String, _ arguments: [String: Value]) -> [(index: Int, row: [String: Value])] {
        guard tool == "create_events_batch" else { return [(0, arguments)] }
        return (arguments["events"]?.arrayValue ?? []).enumerated().compactMap { index, value in
            guard let row = value.objectValue,
                  ToolArgumentCheck.rowProblem(tool: tool, rowsKey: "events", row: row, index: index, checksKeys: true) == nil
            else { return nil }
            return (index, row)
        }
    }

    // MARK: - One row

    /// The row when it is timed and 24 hours long or longer, with its days when it has a whole-day shape.
    private static func judge(_ row: [String: Value], index: Int, macZone: TimeZone, now: Date) -> LongRow? {
        guard let allDay = try? InputValidation.requireOptionalBool(row, key: "all_day") ?? false, !allDay,
              let start = row["start_time"]?.stringValue, let end = row["end_time"]?.stringValue else { return nil }
        var zone = macZone
        if let name = row["timezone"]?.stringValue {
            guard let named = TimeZone(identifier: name) else { return nil }
            zone = named
        }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        guard let from = try? FlexibleDate.parse(start, defaultTimezone: zone, now: now, iso: iso),
              let to = try? FlexibleDate.parse(end, defaultTimezone: zone, now: now, iso: iso),
              to.timeIntervalSince(from) >= day else { return nil }
        return LongRow(index: index, start: start, end: end, days: wholeDays(from, to, start, end, zone: zone))
    }

    // A clock reading is held as the date whose UTC reading it is, so a day is a multiple of 86,400 seconds.

    /// The days of a whole-day shape, on the clock of the read zone, else on the clocks the values are written with.
    private static func wholeDays(_ from: Date, _ to: Date, _ start: String, _ end: String, zone: TimeZone) -> Days? {
        let first = reading(of: from, in: zone)
        let covered = Days(first: midnight(first), after: midnight(reading(of: to.addingTimeInterval(-1), in: zone)) + day)
        if let days = shape(first, reading(of: to, in: zone)) {
            return first == days.first || !fits(days, from, to) ? covered : days
        }
        guard let startClock = writtenReading(start), let endClock = writtenReading(end),
              let days = shape(startClock, endClock) else { return nil }
        return fits(days, from, to) ? days : covered
    }

    /// Midnights of far apart offsets, or one that comes twice: the days between them are not the days the row
    /// covers. A clock change puts them at most two hours from the length.
    private static func fits(_ days: Days, _ from: Date, _ to: Date) -> Bool {
        abs(days.length - to.timeIntervalSince(from)) <= 7_200
    }

    private static func shape(_ start: Date, _ end: Date) -> Days? {
        var days = Days(first: midnight(start), after: midnight(end))
        let startClock = start.timeIntervalSince(days.first), endClock = end.timeIntervalSince(days.after)
        // how long before the start's clock the end reads, midnight in between or not
        let gap = startClock - endClock + (endClock > startClock ? day : 0)
        guard startClock == 0 ? gap <= 60 : gap == 1 || gap == 60 else { return nil }
        if endClock > startClock { days.after += day }
        return days
    }

    private static func midnight(_ reading: Date) -> Date {
        Date(timeIntervalSince1970: (reading.timeIntervalSince1970 / day).rounded(.down) * day)
    }

    private static func reading(of date: Date, in zone: TimeZone) -> Date {
        date.addingTimeInterval(TimeInterval(zone.secondsFromGMT(for: date)))
    }

    /// The date and time a value with an offset shows, whatever spelling of the offset the server's parser takes;
    /// nil for a value without one.
    private static func writtenReading(_ text: String) -> Date? {
        guard let clock = text.firstMatch(of: /^\s*(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d)\s*[^\s\d]/)?.1 else { return nil }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        return iso.date(from: clock + "Z")
    }

    // MARK: - Once, then pass

    /// Records the refusal of this very call in this session, and says whether it is the first within a day. False
    /// also when it cannot be recorded: a refusal with no way through would block the event for good. The record is
    /// an empty file named by a hash, so nothing of the call is kept; nothing is ever removed.
    private static func isFirstRefusal(_ call: HookInput, dataDirectory: String?, now: Date) -> Bool {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let base = dataDirectory, base.hasPrefix("/"), let session = call.session, !session.isEmpty,
              let content = try? encoder.encode([.string(session), .string(call.tool), .object(call.arguments)] as [Value])
        else { return false }
        let name = SHA256.hash(data: content).map { String(format: "%02x", $0) }.joined()
        let path = base + "/multi-day-guard"
        mkdir(path, 0o700)   // fails when it is there; what is there is checked by the open
        let folder = open(path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard folder >= 0 else { return false }
        defer { close(folder) }

        var file = openat(folder, name, O_RDWR | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
        let isNew = file >= 0
        if !isNew { file = openat(folder, name, O_RDWR | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC) }
        guard file >= 0 else { return false }
        defer { close(file) }
        var info = stat()
        // locked until the close, so of two equal calls the second reads what the first has written
        guard flock(file, LOCK_EX) == 0, fstat(file, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_size == 0 else { return false }
        let seconds = now.timeIntervalSince1970
        let recorded = TimeInterval(info.st_mtimespec.tv_sec) + TimeInterval(info.st_mtimespec.tv_nsec) / 1e9
        guard isNew || seconds - recorded > day else { return false }
        let stamp = timespec(tv_sec: Int(seconds), tv_nsec: Int(seconds.truncatingRemainder(dividingBy: 1) * 1e9))
        return futimens(file, [stamp, stamp]) == 0
    }

    // MARK: - The answer

    private static func reason(tool: String, periods: [LongRow], long: [LongRow]) -> String {
        let isBatch = tool == "create_events_batch"
        let dates = FlexibleDate.formatter("yyyy-MM-dd", zone: .gmt)
        var lines = [periods.isEmpty
            ? "Refused: a timed event of 24 hours or longer. The calendar draws it as a block over every hour it covers:"
            : "Refused: a period of whole days in timed form. The calendar draws it as a block over every hour of those "
                + "days. Send it as an all-day event: end_time is the day after the last day, and no timezone, which the "
                + "server refuses with all_day:"]
        lines += (periods.isEmpty ? long : periods).map { row in
            let allDay = row.days.map {
                " -> all_day: true, start_time: \"\(dates.string(from: $0.first))\", end_time: \"\(dates.string(from: $0.after))\""
            }
            return "- \(isBatch ? "events[\(row.index)]: " : "")\(row.start) to \(row.end)\(allDay ?? "")"
        }
        if periods.isEmpty {
            lines.append("If this is a period of days, send it with all_day: true, date-only values and end_time the day "
                + "after the last day. If it is several sessions, send one event for each, or a recurring event when they "
                + "repeat. Only if the user gave these clock times and the event runs without a break, send the same call again unchanged: it then passes.")
        }
        lines.append(isBatch
            ? "Nothing of this batch was written: correct these rows and send the whole batch again."
            : "Nothing was written.")
        return lines.joined(separator: "\n")
    }

    private struct Answer: Encodable {
        struct Output: Encodable {
            let hookEventName = "PreToolUse"
            let permissionDecision = "deny"
            let permissionDecisionReason: String
        }
        let hookSpecificOutput: Output
    }

    private static func deny(_ reason: String) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(Answer(hookSpecificOutput: .init(permissionDecisionReason: reason))) else { return nil }
        return String(decoding: data, as: UTF8.self)
    }
}
