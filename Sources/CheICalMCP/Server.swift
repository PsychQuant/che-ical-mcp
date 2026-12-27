import CheMCPKit
import CoreLocation
import EventKit
import Foundation
import MCP

/// Safely extract a Date from DateComponents, ignoring week-based fields
/// that EventKit may add (weekOfYear, yearForWeekOfYear, weekday) which can
/// conflict with day-based fields and cause +7 day date shifts. (#18)
func safeDateFromComponents(_ components: DateComponents?) -> Date? {
    guard let dc = components else { return nil }

    var clean = DateComponents()
    clean.year = dc.year
    clean.month = dc.month
    clean.day = dc.day
    clean.hour = dc.hour
    clean.minute = dc.minute
    clean.second = dc.second
    clean.timeZone = dc.timeZone

    // If we have enough day-based fields, use them. #299: in the calendar the components carry,
    // else in the Gregorian calendar EventKit's components are in, never the host's region
    // calendar; the same rule as `ReminderDueInput`, `ReminderDueValue.chronologicalDate` and
    // `UndoPostStateFields`. A zone the components carry wins over the host zone.
    if dc.year != nil && dc.month != nil && dc.day != nil {
        var calendar = Calendar(identifier: dc.calendar?.identifier ?? .gregorian)
        calendar.timeZone = .current
        clean.era = dc.era
        return calendar.date(from: clean)
    }

    // Fallback: if no day-based fields, use the original .date
    return dc.date
}

/// MCP Server for EventKit integration. Requests can run at the same time, so it holds nothing that changes.
final class CheICalMCPServer: Sendable {
    private let server: Server
    /// #600: read on use (only `delete_reminder` with a `reminder_id` uses it), so building a server
    /// does not reach the live manager; under XCTest that stops the process (`LiveStoreGuard`).
    private var eventKitManager: EventKitManager { EventKitManager.shared }
    // #31: narrow `EventKitManaging` surface injected at init time so tests
    // can supply `FakeEventKitManager` for the cleanup handler without
    // having to fake the full 30-method EventKitManager surface. Production
    // uses the shared singleton (D1 in design.md: protocol covers only the
    // 3 methods the cleanup handler needs).
    private let reminderCleanupSource: any EventKitManaging
    private let eventCopySource: any EventCopySource
    private let eventWriteSource: any EventWriteSource
    private let eventDeletionSource: any EventDeletionSource
    private let calendarDeletionSource: any CalendarDeletionSource
    private let calendarWriteSource: any CalendarWriteSource
    /// #331: the date-range listing and batch deletes of `delete_events_batch`.
    private let eventBatchDeletionSource: any EventBatchDeletionSource
    private let duplicateSearchSource: any DuplicateSearchSource
    private let eventRangeReadSource: any EventRangeReadSource
    /// #490: `list_calendars`, as values copied on the manager's actor.
    private let calendarListSource: any CalendarListSource
    private let reminderWriteSource: any ReminderWriteSource
    private let reminderReadSource: any ReminderReadSource
    private let undoManager: CalendarUndoManager
    private let undoExecutionSource: any UndoExecutionSource
    private let reminderCompletionSource: any ReminderCompletionSource
    /// `nonisolated(unsafe)`: Foundation does not mark the class `Sendable`. It is set up in `init` and only read after
    /// that; `ConcurrentDateFormattingTests` uses it from many tasks.
    nonisolated(unsafe) private let dateFormatter: ISO8601DateFormatter

    /// Local time formatter for user-friendly display. Gregorian with ASCII digits whatever the
    /// host locale (#304).
    private let localDateFormatter = DateFormatter.machineReadable("yyyy-MM-dd'T'HH:mm:ss", zone: TimeZone.current)

    /// Format a date as local time in a specific timezone (#304: Gregorian, ASCII digits)
    private func formatLocal(_ date: Date, in tz: TimeZone?) -> String {
        DateFormatter.machineReadable("yyyy-MM-dd'T'HH:mm:ss", zone: tz ?? TimeZone.current).string(from: date)
    }

    /// All available tools
    private let tools: [Tool]

    /// Constructor with per-feature test seams.
    ///
    /// `reminderCleanupSource` is the canonical example of the "narrow `*Source`
    /// protocol" DI convention (#34, see `CLAUDE.md` "Test Seam Convention"):
    /// production code passes nothing → defaults to `EventKitManager.shared`;
    /// `CleanupHandlerTests` passes a `FakeEventKitManager`. New handlers that
    /// need a test fake should add their own narrow `*Source` parameter here
    /// rather than widening `EventKitManaging`.
    init(reminderCleanupSource: any EventKitManaging = EventKitManager.shared,
         reminderReadSource: any ReminderReadSource = EventKitManager.shared,
         eventCopySource: any EventCopySource = EventKitManager.shared,
         eventWriteSource: any EventWriteSource = EventKitManager.shared,
         eventDeletionSource: any EventDeletionSource = EventKitManager.shared,
         calendarDeletionSource: any CalendarDeletionSource = EventKitManager.shared,
         calendarWriteSource: any CalendarWriteSource = EventKitManager.shared,
         eventBatchDeletionSource: any EventBatchDeletionSource = EventKitManager.shared,
         duplicateSearchSource: any DuplicateSearchSource = EventKitManager.shared,
         eventRangeReadSource: any EventRangeReadSource = EventKitManager.shared,
         calendarListSource: any CalendarListSource = EventKitManager.shared,
         reminderWriteSource: any ReminderWriteSource = EventKitManager.shared,
         undoManager: CalendarUndoManager = .shared,
         reminderCompletionSource: any ReminderCompletionSource = EventKitManager.shared,
         undoExecutionSource: any UndoExecutionSource = EventKitManager.shared) async throws {
        self.reminderCleanupSource = reminderCleanupSource
        self.reminderReadSource = reminderReadSource
        self.reminderCompletionSource = reminderCompletionSource
        self.undoManager = undoManager
        self.undoExecutionSource = undoExecutionSource
        self.reminderWriteSource = reminderWriteSource
        self.eventCopySource = eventCopySource
        self.eventWriteSource = eventWriteSource
        self.eventDeletionSource = eventDeletionSource
        self.calendarDeletionSource = calendarDeletionSource
        self.calendarWriteSource = calendarWriteSource
        self.eventBatchDeletionSource = eventBatchDeletionSource
        self.duplicateSearchSource = duplicateSearchSource
        self.eventRangeReadSource = eventRangeReadSource
        self.calendarListSource = calendarListSource

        dateFormatter = ISO8601DateFormatter()
        dateFormatter.formatOptions = [.withInternetDateTime]

        // Define all tools
        tools = Self.defineTools()

        // Create server with tools capability
        server = Server(
            name: AppVersion.mcpServerName,
            version: AppVersion.current,
            capabilities: .init(tools: .init())
        )

        // Register handlers
        await registerHandlers()
    }

    /// Serves standard input and output until the input ends, and then ends the process. Requests that were read
    /// before that are answered first (#345).
    func run() async -> Never {
        await StdioServer.run(server)
    }

    // MARK: - Tool Definitions

    private static let timedSeriesUndoDescription = "#539: measured on iCloud, an occurrence edited while its timed series had no time zone carries its original time as wall-clock time, which this undo reads as an instant, so on a Mac not at offset 0 at that time such a record is usually no slot of the recreated series and none of the series' exceptions is applied; #539 stays open for that."
    private static let seriesDeleteForecastDescription = "A whole-series delete (span 'all' through the series' identifier, or span 'future' from its first occurrence) can add undo_note with the count of recorded edited occurrences whose slots are absent from the predicted restore listings (#539). It also adds undo_note, with no count, when the record holds a plain occurrence and an occurrence edited on its own at the series' first slot (for example where an edited occurrence's /RID= stays at its old slot while the whole series is moved later: the second occurrence after a move by one period), saying what the undo will do (#560): that it is refused, with the reason, which is decided from the record as the undo decides it before writing; or that the edited occurrence is expected back as a separate one-off event at its start, with its edit, the other recorded exceptions applied (the undo checks after writing that the recreated series starts at the recorded start, lists the slots the record holds, still leaves a slot missing from the record, and passes the same checks of the edited occurrence's start; where it does not, it deletes the recreated series again and refuses, keeping the entry). The decision reads an all-day series or one without a time zone in the host's time zone, at the delete and at the undo. This note is decided from the record and the recorded start without the rule model described next, though a failed capture or no recorded edit still give no note, and a delete through a stand-in gives it too, decided the same way, while a dry run does not (its capture does not run through a stand-in). The forecast models each recorded window of a simple daily or weekly rule from a proven first slot, without an offset change or an ambiguous window or rule-end boundary. It reads each saved time as undo does: timed RIDs as instants, all-day RIDs by local day, and occurrence date or start without a readable RID. The undo's check is expected to apply none of the recorded exceptions when a counted slot is missing. The count forecast is computed from the recurrence rule. The store may list different slots at undo. Undo decides from the actual recreated series, and the forecast assumes the time zone used for the rule is the same at undo. Reasons to skip the count forecast include a stand-in or an unproven first slot, failed capture or no recorded edit, multiple or unsupported rules, more than 20,000 expanded slots, and a kept slot absent from the model. A delete without the note can still come back from its rules alone."

    private static func seriesUndoTool(
        name: String, description: String, inputSchema: Value, annotations: Tool.Annotations
    ) -> Tool {
        let notes = name == "delete_event"
            ? timedSeriesUndoDescription + " " + seriesDeleteForecastDescription
            : timedSeriesUndoDescription
        return Tool(name: name, description: description + " " + notes, inputSchema: inputSchema, annotations: annotations)
    }

    // Exposed as `internal` (not `private`) so tests can enumerate the tool
    // list and verify every declared name is dispatched in `executeToolCall`.
    static func defineTools() -> [Tool] {
        [
            // Calendar Tools
            Tool(
                name: "list_calendars",
                description: "List all available calendars. Returns both event calendars and reminder lists. Each row carries entity_types: [\"event\"] or [\"reminder\"], the list the row was read from.",
                inputSchema: .object([
                    "type": .string("object"),
                    "properties": .object([
                        "type": .object([
                            "type": .string("string"),
                            "enum": .array([.string("event"), .string("reminder")]),
                            "description": .string("Filter by type: 'event' or 'reminder'; anything else is refused. If not provided, returns all calendars.")
                        ])
                    ])
                ]),
                annotations: .init(readOnlyHint: true, destructiveHint: false, openWorldHint: false)
            ),
            Tool(
                name: "create_calendar",
                description: "Create a new calendar or reminder list. If saving a reminder list reports an error but the list turns out to be saved, the call succeeds; when the store then holds some of its fields differently, the response's store_differs lists their keys, from `title` and `account`, and note says to check the list and that creating it again with the same parameters may make a second copy. Not undoable: the undo of it is refused and its entry discarded, so the next undo reverts the operation recorded before it.",
                inputSchema: .object([
                    "type": .string("object"),
                    "properties": .object([
                        "title": .object([
                            "type": .string("string"),
                            "description": .string("The name of the calendar, 1 to 255 characters and not only whitespace. The limit is not a promise that a long title stays: see #449.")
                        ]),
                        "type": .object([
                            "type": .string("string"),
                            "enum": .array([.string("event"), .string("reminder")]),
                            "description": .string("Type of calendar: 'event' or 'reminder'; anything else is refused")
                        ]),
                        "color": .object([
                            "type": .string("string"),
                            "description": .string("Optional hex color code (e.g., '#FF5733')")
                        ])
                    ]),
                    "required": .array([.string("title"), .string("type")])
                ]),
                annotations: .init(readOnlyHint: false, destructiveHint: false, openWorldHint: false)
            ),
            Tool(
                name: "delete_calendar",
                description: "Delete a calendar (or reminder list) by its identifier; not undoable: it deletes every event or reminder in the calendar, and the undo of it is refused and its entry discarded, so the next undo reverts the operation recorded before it. With require_empty true, a calendar that holds any event, or a list that holds any reminder (completed ones included), is refused and nothing is deleted; so is one whose reminders cannot be counted or that allows neither kind. What is not seen, and is deleted with the calendar: an event more than about 200 years from now (EventKit has no query for every event of a calendar), for example one typed with the year 0026; an event still on the server and not yet synced to this Mac (the check reads this Mac's calendar data); and a write by another app or a sync between the check and the deletion (no write by this server process can land there, except a create whose save failed and is still pending (#261), which this check does not see; a failed write of an existing reminder or list is not kept pending since #459). A passed check answers {action, id, checked_empty: true} plus searched_from and searched_to (the window searched, local time) for a calendar, or reminders_found: 0 for a list; a calendar that allows both kinds is checked for both and answers with both. Without require_empty the answer is {action, id}, as before. Pass only id and require_empty; null or another key is refused. A reminder list is deleted on a separate store, so a deletion that fails should leave the list and its reminders as they were (#459; measured for a reminder update and a batch row, not for a list deletion).",
                inputSchema: .object([
                    "type": .string("object"),
                    "properties": .object([
                        "id": .object([
                            "type": .string("string"),
                            "description": .string("The calendar identifier")
                        ]),
                        "require_empty": .object([
                            "type": .string("boolean"),
                            "description": .string("Refuse to delete when the calendar holds events within searched_from..searched_to (about 200 years each side of now), or the list holds reminders. Default false.")
                        ])
                    ]),
                    "required": .array([.string("id")])
                ]),
                annotations: .init(readOnlyHint: false, destructiveHint: true, openWorldHint: false)
            ),
            Tool(
                name: "update_calendar",
                description: "Update a calendar's properties (rename or change color). A reminder list is saved on a separate store, writing only the title or color the call changes, so a save that fails should change nothing (#459; measured for a reminder update, not for a list). Not undoable: the undo of it is refused and its entry discarded, so the next undo reverts the operation recorded before it; to revert a rename or color change, run update_calendar again.",
                inputSchema: .object([
                    "type": .string("object"),
                    "properties": .object([
                        "id": .object([
                            "type": .string("string"),
                            "description": .string("The calendar identifier")
                        ]),
                        "title": .object([
                            "type": .string("string"),
                            "description": .string("New calendar name, 1 to 255 characters and not only whitespace. The limit is not a promise that a long title stays: see #449.")
                        ]),
                        "color": .object([
                            "type": .string("string"),
                            "description": .string("New hex color code (e.g., '#FF5733')")
                        ])
                    ]),
                    "required": .array([.string("id")])
                ]),
                annotations: .init(readOnlyHint: false, destructiveHint: true, openWorldHint: false)
            ),

            // Event Tools
            Tool(
                name: "list_events",
                description: "List calendar events in a date range with optional filtering, sorting, and limiting. Supports flexible date formats: ISO8601 (2026-01-30T00:00:00+08:00), datetime (2026-01-30T00:00:00), date only (2026-01-30), or time only (14:00). Any date range is searched in full, in queries of at most four years each (EventKit returns only the first four years of one longer query); a range longer than 146,000 days (about 400 years) is refused with an error. Over a range longer than 1462 days, a read that passes about 200,000 event occurrences (about 2,000 a year over 100 years, all calendars read together; checked after each 1460-day part, which is read whole; limit does not lift it) stops with an error and returns nothing: narrow the range or give calendar_name. Over such a range, without limit at most 500 events are returned, the first in the requested sort, with metadata.default_limit. truncated: true whenever fewer events are returned than event_count, a limit's cut included; event_count is still the total. Each event reports item_timezone (the event's own time zone; null when floating, all-day events included); timezone is the event's time zone, or the host time zone when the event is floating; the *_local strings are in display_timezone when given, otherwise in timezone. Outside detail_level summary each event lists its time-based alarms as alarms, the shape list_reminders uses (relative minutes_before, measured from the start: positive = before the start, negative = after; or absolute absolute_date, with absolute_date_local in the zone of the other *_local strings; [] when none; location alarms are not listed). An occurrence reports the series' alarms unless it was edited on its own. The server corrects recognized all-day pairs for floating events and events whose time zone matches the process time zone. display_timezone controls rendering. Range membership uses the stored dates.",
                inputSchema: .object([
                    "type": .string("object"),
                    "properties": .object([
                        "start_date": .object([
                            "type": .string("string"),
                            "description": .string("Start date (e.g., 2026-01-30T00:00:00+08:00 or 2026-01-30)")
                        ]),
                        "end_date": .object([
                            "type": .string("string"),
                            "description": .string("End date (e.g., 2026-01-30T23:59:59+08:00 or 2026-01-30)")
                        ]),
                        "calendar_name": .object([
                            "type": .string("string"),
                            "description": .string("Optional calendar name to filter by")
                        ]),
                        "calendar_source": .object([
                            "type": .string("string"),
                            "description": .string("Calendar source (e.g., 'iCloud', 'Google'). Narrows a name that calendars of different accounts share. Calendars of one account that share a name can only be told apart by calendar_id.")
                        ]),
                        "calendar_id": .object([
                            "type": .string("string"),
                            "description": .string("Calendar id from list_calendars. Chooses one calendar even when several share a name and source; it must agree with calendar_name and calendar_source when those are given.")
                        ]),
                        "filter": .object([
                            "type": .string("string"),
                            "enum": .array([.string("all"), .string("past"), .string("future"), .string("all_day")]),
                            "description": .string("Filter events: 'all' (default), 'past' (ended before now), 'future' (starts after now), 'all_day' (all-day events only)")
                        ]),
                        "sort": .object([
                            "type": .string("string"),
                            "enum": .array([.string("asc"), .string("desc")]),
                            "description": .string("Sort by start date: 'asc' (default, earliest first), 'desc' (latest first)")
                        ]),
                        "limit": .object([
                            "type": .string("integer"),
                            "description": .string("Maximum number of events to return, at most 10000. When omitted, all of them, except over a range longer than 1462 days: at most 500. A limit does not lift the read bound.")
                        ]),
                        "detail_level": .object([
                            "type": .string("string"),
                            "enum": .array([.string("summary"), .string("standard")]),
                            "description": .string("Response detail: 'summary' (id, title, start_date, start_date_local, end_date, end_date_local, timezone, item_timezone, is_all_day, calendar — plus location when set) or 'standard' (all fields, default). Use 'summary' to reduce token usage; pass an explicit 'fields' array for finer-grained selection.")
                        ]),
                        "display_timezone": .object([
                            "type": .string("string"),
                            "description": .string("IANA timezone (e.g., 'America/Los_Angeles') for *_local fields. If omitted, each event uses its own timezone.")
                        ]),
                        "fields": .object([
                            "type": .string("array"),
                            "items": .object(["type": .string("string")]),
                            "description": .string("Field names to include per event (e.g., ['title', 'start_date_local', 'calendar']). Overrides detail_level. 'id' always included. Available: title, start_date, start_date_local, end_date, end_date_local, timezone, item_timezone, is_all_day, calendar, location, notes, url, is_recurring, recurrence_rules, event_recurrence_rules, structured_location, attendees, organizer, alarms, availability, travel_time_minutes")
                        ])
                    ]),
                    "required": .array([.string("start_date"), .string("end_date")])
                ]),
                annotations: .init(readOnlyHint: true, destructiveHint: false, openWorldHint: false)
            ),
            Tool(
                name: "create_event",
                description: "Create a new calendar event with optional reminders and recurrence. An all-day start_time or end_time given as YYYY-MM-DD uses the first instant of that day if the server process time zone skips its midnight.",
                inputSchema: .object([
                    "type": .string("object"),
                    "properties": .object([
                        "title": .object(["type": .string("string"), "description": .string("Event title")]),
                        "start_time": .object(["type": .string("string"), "description": .string("Start time in ISO8601 format with timezone (e.g., 2026-01-30T14:00:00+08:00). For an all-day event (all_day true) only the day counts, read in this Mac's time zone: send a date without an offset (a value with another offset is converted to this Mac's zone first, which can move it to another day; when it does, the result carries a warnings entry naming the field, its day in the written offset (written_day) and the day in this Mac's zone the request's dates are written with (host_day; a skipped duplicate writes nothing)).")]),
                        "end_time": .object(["type": .string("string"), "description": .string("End time in ISO8601 format with timezone (e.g., 2026-01-30T15:00:00+08:00). For an all-day event (all_day true) only the days count, read in this Mac's time zone: start_time names the first day; end_time is the day after the last day (exclusive, e.g. a one-night stay on 11-10 ends 11-11), the first day itself for a one-day event, or the last day at 23:59:59 as list_events returns it. Send all-day dates without an offset: a value with another offset is converted to this Mac's zone first, which can move it to another day. When it does, the event still uses this Mac's day and the result carries a warnings entry naming the field, its day in the written offset (written_day) and the day in this Mac's zone the request's dates are written with (host_day; a skipped duplicate writes nothing).")]),
                        "notes": .object(["type": .string("string"), "description": .string("Optional event notes")]),
                        "location": .object(["type": .string("string"), "description": .string("Optional event location")]),
                        "url": .object(["type": .string("string"), "description": .string("Optional event URL")]),
                        "calendar_name": .object(["type": .string("string"), "description": .string("Target calendar name (required unless calendar_id is given; use list_calendars to see available options)")]),
                        "calendar_source": .object(["type": .string("string"), "description": .string("Calendar source (e.g., 'iCloud', 'Google'). Narrows a name that calendars of different accounts share. Calendars of one account that share a name can only be told apart by calendar_id.")]),
                        "calendar_id": .object(["type": .string("string"), "description": .string("Calendar id from list_calendars. Chooses one calendar even when several share a name and source; it must agree with calendar_name and calendar_source when those are given.")]),
                        "all_day": .object(["type": .string("boolean"), "description": .string("Whether this is an all-day event. Mutually exclusive with timezone — all-day events are floating calendar days (#190). Its dates are whole days, read in this Mac's time zone: see start_time and end_time. Must be a JSON boolean; strings and numbers are rejected. Omit or JSON null = default.")]),
                        "alarms_minutes_offsets": .object([
                            "type": .string("array"),
                            "items": .object(["type": .string("integer")]),
                            "description": .string("List of minutes before the event to trigger reminders (integers from -525600 to 525600, one year)")
                        ]),
                        "recurrence": .object([
                            "type": .string("object"),
                            "description": .string("Recurrence rule. Example: {\"frequency\": \"weekly\", \"interval\": 1, \"days_of_week\": [2,6]} for every Monday and Friday. A key that is not one of this object's properties is refused and nothing is written, so a misspelled bound cannot leave the series open-ended."),
                            "properties": .object([
                                "frequency": .object([
                                    "type": .string("string"),
                                    "enum": .array([.string("daily"), .string("weekly"), .string("monthly"), .string("yearly")]),
                                    "description": .string("Recurrence frequency")
                                ]),
                                "interval": .object([
                                    "type": .string("integer"),
                                    "description": .string("Repeat every N units (default 1; an integer from 1 to 1000). E.g., interval=2 with frequency=weekly means every other week.")
                                ]),
                                "end_date": .object([
                                    "type": .string("string"),
                                    "description": .string("When to stop recurring. A date with a time is the instant given; a date only (YYYY-MM-DD) includes that day: it is stored as the day's last second, 23:59:59, in the event's timezone (else this Mac's), so that day's occurrence is kept (#584). Giving occurrence_count too is refused.")
                                ]),
                                "occurrence_count": .object([
                                    "type": .string("integer"),
                                    "description": .string("Maximum number of occurrences, an integer from 1 to 10000. Giving end_date too is refused. A yearly rule with days_of_week repeats in the start's month. With interval 1 and no days_of_month the rule refuses occurrence_count: use frequency monthly with interval 12 or end_date for those days, or yearly without days_of_week for once a year.")
                                ]),
                                "days_of_week": .object([
                                    "type": .string("array"),
                                    "items": .object(["type": .string("integer")]),
                                    "description": .string("Days to repeat (1=Sunday, 2=Monday, ..., 7=Saturday); used by every frequency, and the start has to fall on one of them")
                                ]),
                                "days_of_month": .object([
                                    "type": .string("array"),
                                    "items": .object(["type": .string("integer")]),
                                    "description": .string("Days of month to repeat (1-31), for monthly and yearly rules; refused on daily and weekly rules, which do not use them; the start has to fall on one of them")
                                ]),
                                "excluded_occurrence_dates": .object([
                                    "type": .string("array"),
                                    "items": .object(["type": .string("string")]),
                                    "description": .string("Occurrence dates to exclude from the series at creation (max 100; same date grammar as occurrence_date - date-only values use the event timezone). Applied with best-effort all-or-nothing semantics: on any failure the new series is removed via compensating delete (rollback failure itself is reported, never silent). Each date must resolve to an occurrence generated by the rule; the first occurrence cannot be excluded. Each date is the day the occurrence starts on: an occurrence that runs past midnight is removed by the day it starts, and a date it only runs into removes the occurrence starting on that day instead, or, when none starts on it, the create is rolled back with the no-occurrence error. On a retry that matches an existing series, an occurrence edited on its own that starts on an excluded date is a conflict, as an occurrence still there is (#534): it is recognised by its identifier, the series' identifier followed by /RID= (as on iCloud). One that was moved off that date, or whose identifier has another shape, is not detected, and the retry answers skipped. When the series' first occurrence was edited on its own in place, keeping its title and start, the retry is checked against the series named before /RID=, and its skipped answer and conflicts give the series' identifier (#544). Any other match that is an occurrence edited on its own, or one whose series does not read as a recurring series with that title, is not checked: the call fails without checking the dates and writes nothing. When the series' first occurrence was retitled on its own in place (same start and kind) and the series reads with the requested title and first slot, a recurring retry over it fails without creating anything (#578). When it was moved on its own off the requested start, a recurring retry fails without creating anything only when an occurrence at the second slot of the request's own rule names a series in the request's calendar, read with the requested title and kind, whose first-slot proof puts its first slot at the requested start (#585, not measured on a device); otherwise a second series is created. Only supported here and on create_events_batch.")
                                ])
                            ]),
                            "required": .array([.string("frequency")])
                        ]),
                        "timezone": .object(["type": .string("string"), "description": .string("IANA timezone identifier for the event (e.g., 'Europe/Berlin', 'America/New_York'). Sets the event's display timezone in Calendar.app.")]),
                        "travel_time_minutes": .object(["type": .string("integer"), "description": .string("Travel time before the event, in minutes, as Calendar's Travel Time field: an integer from 0 to 1440 (#628). EventKit has no public API for it; this server uses an undocumented EventKit key, and where that key is missing the call is refused with TRAVEL_TIME_UNSUPPORTED and nothing is written. The response's travel_time_minutes is the value read off the event after the save, with travel_time_note when it is not the value passed. Alarms relative to the start of travel are not set by this server.")]),
                        "availability": .object(["type": .string("string"), "enum": .array(EventAvailabilityInput.names.map { .string($0) }), "description": .string("How the event shows in free/busy: busy, free, tentative or unavailable (#657). Omit it to keep the calendar's default. The server treats JSON null as left out (the schema lists only the four strings: leave it out instead). It is set only when the calendar the event is saved in supports that value; the response gives the value read off the event after the save. When the call passes a value (not null), the response carries availability (left out when none is read) and availability_note: when the write's check found the calendar does not support the value, the note says only that; otherwise, when the value read back is another one or none, the note states what was read. A skipped duplicate writes nothing, availability included, and reports the existing event's value, except when it answers with the series' identifier in place of the matched occurrence's (#544, #578), where availability is left out.")]),
                        "structured_location": .object([
                            "type": .string("object"),
                            "description": .string("Structured location with coordinates. If provided, overrides the 'location' text field."),
                            "properties": .object([
                                "title": .object(["type": .string("string"), "description": .string("Location name (e.g., 'Office', 'Home')")]),
                                "latitude": .object(["type": .string("number"), "description": .string("Latitude, from -90 to 90. Give it with longitude or give neither: one without the other is refused")]),
                                "longitude": .object(["type": .string("number"), "description": .string("Longitude, from -180 to 180. Give it with latitude or give neither: one without the other is refused")]),
                                "radius": .object(["type": .string("number"), "description": .string("Radius in meters, greater than 0 (0 or less is refused); omit it to set none")])
                            ]),
                            "required": .array([.string("title")])
                        ])
                    ]),
                    "required": .array([.string("title"), .string("start_time"), .string("end_time")])
                ]),
                annotations: .init(readOnlyHint: false, destructiveHint: false, openWorldHint: false)
            ),
            Tool(
                name: "update_event",
                description: "Update an existing calendar event. When changing the event date, providing only start_time keeps the original duration of a timed event; an event that is all-day after the update keeps its number of days instead (see start_time), and turning an all-day event into a timed one needs both start_time and end_time. For recurring events, use 'span' to control whether changes apply to this occurrence, future occurrences, or all. An update that touches a recurring event (any span, or adding or removing recurrence) cannot be undone with undo, with one exception (#263): an update that \(SeriesUpdateUndo.restorableShape). \(SeriesUpdateUndo.restorableShapeNotes) See undo. The response's id is the event's identifier after the save. It changes (id_changed true, previous_id repeating the event_id you passed) in four cases only: calendar_name moves the event to another calendar and the store gives it a new identifier there (measured: a calendar in another account, and within a Google account another calendar of the same account; within an iCloud account the identifier stayed the same; Exchange was not measured) (an edit of one occurrence, occurrence_date with span 'this', with a new calendar is refused and writes nothing, since a new calendar moves the whole series; a calendar whose account cannot be read counts as another account); span 'future' from a later occurrence ends the series there and starts a new one, whose identifier id then is, also when event_id is the identifier of an occurrence edited on its own; span 'all' or 'future' with the identifier of an occurrence edited on its own that is the first occurrence left, after the first was deleted, gives what remains a new identifier; span 'all' through the series' identifier, when the series' first occurrence was edited on its own and still starts at its original time, or was deleted with the first occurrence left edited on its own, goes through that occurrence's identifier and answers it after the save as occurrence_id, and id changes when a new series starts there (after a deleted first occurrence). Otherwise id is event_id and id_changed is false. After a calendar change over the whole event (a one-off event, or a series with span 'all' through its own identifier), older undo entries of the event follow it to the new identifier (#484); a split of the series is not followed, nor is span 'future' from the series' first occurrence with calendar_name, which moved the whole series under a new identifier within a Google account while older entries kept the old one (#551). An edit of one occurrence (occurrence_date with span 'this') answers the series' identifier as id and adds occurrence_id, the identifier of that occurrence alone (on iCloud, the series identifier followed by /RID= and a number). Use occurrence_id with span 'this' to edit that occurrence, or span 'future' to update from it on, within the limits below. span 'all' with the identifier of an occurrence edited on its own would split the series while an earlier occurrence remains, so it is then refused and writes nothing (#416); use the id list_events shows for the occurrence that comes first in the series. A series whose first occurrence was deleted has no whole-series update unless its first occurrence left was edited on its own (#326). With span 'all' or 'future' through such an identifier, and with span 'all' through the series' identifier in the shape just named, title, notes, location and recurrence can be written (not recurrence with span 'all' after the series' first occurrence was deleted, through either identifier); start_time, end_time, all_day true, alarms, timezone, url and structured_location only in the shapes that were measured, which the refusal lists (among them: one field per call, or start_time with end_time, as a new time of day on the same date; a timed series repeating weekly on at most one day; the occurrence at its original start, edited only in title, notes, location or alarms; structured_location only while it has the series' location). all_day true there cannot be turned back through that identifier. On a series that has started, these routes take the started-series rules below (#451), as the series' identifier goes through that occurrence's own; timezone among them (#478). For anything else use span 'this', or the id of an occurrence not edited on its own. A title, notes or location the occurrence already holds is refused too, as it would reach no other occurrence, and so is a write that would start a new series from an occurrence holding its own location or alarms. With span 'this' or 'future' occurrence_date must be that occurrence's day. The series' identifier with occurrence_date reaches only an occurrence that is still addressed by the series' identifier (on iCloud and, through EventKit, Google, one that was not edited on its own), and one that starts on that day is resolved as before. When none does and an occurrence of the series that was edited on its own starts on that day, the call is refused, writes nothing, and the refusal gives that occurrence's identifier (#532: only an occurrence whose identifier is the series' identifier followed by /RID= is found, the shape read on iCloud and, through EventKit, on Google; its identifier is given only when /RID= is followed by digits alone and it passes the echo check on characters and length, and otherwise the text points to list_events); with span 'this' pass it as event_id without occurrence_date (measured on iCloud, where an occurrence edited on its own reports no recurrence rule of its own; where one does, the call asks for occurrence_date; Google and Exchange were not measured), and with span 'future' the refusal says which way is left and that a write through that identifier starts at that occurrence's original date, which this server does not read, so it can reach occurrences before that day and miss some after it; where the store recorded that occurrence at another time of day than the series, such a write moved the later occurrences to another day (#550). With span 'future' through such an identifier the update is refused and writes nothing when that occurrence is timed, has no time zone of its own and the /RID= digits at the end of its identifier or external identifier, read as an instant and as its original wall-clock time written as UTC, give two different instants on this Mac, which is so wherever the wall-clock time those digits give occurs once on this Mac, not skipped or repeated by a daylight-saving change, at an offset from UTC that is not 0 (#550; without such digits, or where those digits read as one instant both ways (as at offset 0 outside a daylight-saving change), this check does not refuse it, and what it does there was not measured; an occurrence that reads back with a time zone of its own is not refused; the check reads the occurrence that would be saved, also when occurrence_date selects it); the refusal names update_event with span 'this' for that occurrence only (where the store reports it as edited on its own, span 'this' there refuses a recurrence rule or clear_recurrence, making that timed occurrence all-day (#564), and a calendar_name other than its current calendar, each with an answer of its own; neither the route the rule answer gives (through the series' identifier) nor the one the calendar_name answer gives within one account (move_events_batch with span 'this') was measured for this shape, and across accounts the calendar_name answer gives routes for the whole series) and Calendar for the series or the part of it from an occurrence on. Span 'all' through the series' first occurrence edited on its own (its own identifier, or the series' identifier, below) makes the same save from that occurrence and is not refused by this check; that was not measured in this shape. An occurrence edited on its own and moved to another day is not selected through the series' identifier and the day it was moved off: the call answers for what starts on that day (another occurrence of the series, the refusal above for an edited one, or not found when nothing does), and list_events shows the moved occurrence under its own identifier. When no occurrence is on that day, the error names the day as a date in the event's time zone, this Mac's for an event with none (#535). When occurrence_date picked one occurrence (span 'this' or 'future'), the response adds occurrence_start, the start of the occurrence occurrence_date matched, before the update, as ISO 8601 with the offset of the event's time zone, so you can check which day was edited. When #503's check of occurrences deleted on their own went only up to a horizon, on a series it cannot list whole (open-ended, for example), the response adds deleted_occurrences_checked_until, the date before which every occurrence the write reaches was compared (at least two years from now, ISO 8601 with the offset of the event's time zone), and deleted_occurrences_note: an occurrence deleted on its own on or after that date was not checked and may have come back with the write, and undo does not remove it (#506). A start_time, timezone or all_day change over the rest of a series (span 'all', or 'future', which splits it) that may move an occurrence past the end of the series' rule is refused and writes nothing (#509; through the series' identifier with span 'all', when the first occurrence was moved on its own, any date written is checked, end_time alone included, as a move from its original slot): the rule's end is a fixed time that stays where it is while the occurrences move, so an occurrence that would start after it was dropped, with updated, and undo cannot bring it back (measured: a later time or day on a weekly series, a zone change across a daylight-saving change, a monthly series moved to the next month, and the series' rule passed again with the same end). It is also refused, pointing to Calendar, when the series or the occurrences near that end cannot be read, listed or placed, when the start moves later by more than a year, for an all-day series with an end (how its rule end compares with its days was not measured), when no occurrence of the series is found near that end, for a rule with weeks of the year or set positions and no day, and for a monthly or yearly series whose day comes from its start (months of the year alone do not fix it) and whose start is or would be on the 29th to 31st (such a rule skips a month without that day; this one also on a series with no end, open-ended or bounded by occurrence_count, with a time of day on the same day included, #513), and, through the series' identifier over the whole series, when the original slot of a first occurrence moved on its own cannot be shown. A recurrence passed in the call is checked against its own end_date; one with occurrence_count or no end skips that end check but is still subject to the month-end refusal (#513). To make that move, pass the series' rule in the same call as recurrence, with an end_date at or after the occurrence's new start (measured to keep every occurrence on a weekly series); #503 can still refuse that call when an occurrence of the series was deleted on its own. Through an occurrence edited on its own (#416) the call cannot also pass the rule, so that refusal points to Calendar, as it does for a rule with days of its own, for a series whose rule ended after an occurrence happened (#451) and through a series whose first occurrence was deleted (#326); from the last occurrence before the end, a new start after it points to span 'this' (on one of the rule's days for a rule with days of its own, #454). A date-only endpoint can use the first instant of a day whose midnight the server process time zone skips when the resulting event is all-day. An existing all-day event in another time zone refuses endpoints that need this fallback. An event that stays all-day uses the corrected pair for planning when it is floating or its zone matches the process zone, including equivalent aliases. occurrence_start shows the stored start of the matched occurrence.",
                inputSchema: .object([
                    "type": .string("object"),
                    "properties": .object([
                        "event_id": .object(["type": .string("string"), "description": .string("The event identifier")]),
                        "title": .object(["type": .string("string"), "description": .string("New title")]),
                        "start_time": .object(["type": .string("string"), "description": .string("New start time in ISO8601 format (e.g., 2026-01-31T14:00:00+08:00). On a recurring series that has started, with span all or span future from an occurrence that has already happened, only the time of day on that occurrence's own date may change, and from an occurrence still to come the start may not be before now; anything else is refused (#451). A change of the start, end, all_day or time zone that reaches more than one occurrence (span all, or span future) is refused unless it can be ruled out that one of those occurrences was deleted on its own (not when: the check cannot list the series whole (open-ended, ending about five years or more after its start, or with a count the check cannot place) and the listing does not reach two years from now without a gap from the first occurrence the write reaches, or the write also changes all_day, moves the series to another account or writes a new rule pattern, which need the whole series listed (#506; a series begun more than about nine years ago leaves a gap); the series cannot be listed, or its listing is empty; its first slot cannot be shown (read through the series' id after its first occurrence was deleted, through an occurrence's own id when the first slot is deleted or no single occurrence is listed at the series' start, through an occurrence edited on its own, or with a listed slot before it); an occurrence edited on its own is listed without its original slot in its id; a listed occurrence falls where the rule gives none; the series has a rule the check does not follow; or the series is all-day and its rule ends less than a day after an occurrence's start, or its rule gives more than 20,000 occurrences before the end of the listing), since it brought deleted occurrences back (#503). On a series the check cannot list whole, a change of the start, end or time zone is checked for deleted occurrences only up to the date the response reports as deleted_occurrences_checked_until (at least two years from now), so a pass there does not rule out an occurrence deleted on its own after that date, which comes back with the write (#506). The same check covers dates written over the whole series that equal the shown times of a first occurrence edited on its own, and a recurrence with another pattern (frequency, interval, days or count) over more than one occurrence (not measured). A start change over the rest of a series (span all, or span future) that may move an occurrence past the end of the series' rule, or of a recurrence passed in the call, is refused, as is one whose check cannot be done (#509; see the description); on a plain monthly or yearly series whose start is or would be on the 29th to 31st it is refused whether or not the series has an end (#513). If only start_time is provided, a timed event keeps its duration (an event that is all-day after the update keeps the number of days its range touches, an end at exactly midnight not counting that day (the same rule as end_time), counted in this Mac's time zone; turning an all-day event into a timed one needs both start_time and end_time and is refused with only one of them). For an all-day event (all_day true) only the day counts, read in this Mac's time zone: send a date without an offset (a value with another offset is converted to this Mac's zone first, which can move it to another day; when it does, the result carries a warnings entry naming the field, its day in the written offset (written_day) and the day in this Mac's zone the request's dates are written with (host_day; a skipped duplicate writes nothing)).")]),
                        "end_time": .object(["type": .string("string"), "description": .string("New end time in ISO8601 format (e.g., 2026-01-31T15:00:00+08:00). Provide this if you want to change the event duration; turning an all-day event into a timed one needs both start_time and end_time. For an all-day event (all_day true) only the days count, read in this Mac's time zone: start_time names the first day; end_time is the day after the last day (exclusive, e.g. a one-night stay on 11-10 ends 11-11), the first day itself for a one-day event, or the last day at 23:59:59 as list_events returns it. Send all-day dates without an offset: a value with another offset is converted to this Mac's zone first, which can move it to another day. When it does, the event still uses this Mac's day and the result carries a warnings entry naming the field, its day in the written offset (written_day) and the day in this Mac's zone the request's dates are written with (host_day; a skipped duplicate writes nothing). The same rule applies whether the event is already all-day or becomes all-day in this call.")]),
                        "notes": .object(["type": .string("string"), "description": .string("New notes")]),
                        "location": .object(["type": .string("string"), "description": .string("New location")]),
                        "all_day": .object(["type": .string("boolean"), "description": .string("Set to true for all-day events, false for timed events. Its dates are whole days, read in this Mac's time zone: see start_time and end_time. false on an all-day event with new times needs both start_time and end_time. Changing it over a whole series through the series' identifier (span all, or span future from the first occurrence) is refused while the series has an occurrence edited on its own, and when the scan cannot show where the series ends (no end, an end past about five years from its start, or a count whose last occurrence cannot be worked out) or cannot list it, as one cannot be ruled out; clearing the rule in the same call is not refused (#442). Changing it over more than one occurrence is also refused while an occurrence deleted on its own is found among them or cannot be ruled out (#503); the two-year check of #506 does not apply to all_day, so a series the check cannot list whole is refused through any identifier, the first occurrence's own id (#428) included. Changing it over the rest of a series whose rule has an end (span all, or span future) is refused too, since how an all-day rule's end compares with its days was not measured (#509), and on a plain monthly or yearly series whose start is or would be on the 29th to 31st it is refused whether or not the series has an end (#513). true on one occurrence that is timed (span 'this', through occurrence_date or the occurrence's own identifier) is refused and writes nothing (#564): measured on iCloud, an occurrence asked to be all-day on one day was stored over two days, from the day before, and answered updated; the cause is not known yet. Must be a JSON boolean; strings and numbers are rejected. Omit or JSON null = unchanged.")]),
                        "calendar_name": .object(["type": .string("string"), "description": .string("Move event to a different calendar. Another calendar can give the event a new identifier (measured: a calendar in another account, and another calendar within a Google account; within an iCloud account it stayed the same; Exchange was not measured): use the response's id (see id_changed). A whole series moved to a calendar of another account is refused, with nothing written, while one of its occurrences was deleted on its own or that cannot be ruled out, which includes every open-ended series (#503: the move is a create plus a delete, not measured).")]),
                        "calendar_source": .object(["type": .string("string"), "description": .string("Calendar source (e.g., 'iCloud', 'Google'). Narrows a name that calendars of different accounts share. Calendars of one account that share a name can only be told apart by calendar_id.")]),
                        "calendar_id": .object(["type": .string("string"), "description": .string("Calendar id from list_calendars. Chooses one calendar even when several share a name and source; it must agree with calendar_name and calendar_source when those are given. Here it names the calendar to move the event to, with the same effects as a new calendar_name.")]),
                        "url": .object(["type": .string("string"), "description": .string("Optional event URL")]),
                        "recurrence": .object([
                            "type": .string("object"),
                            "description": .string("Set or replace recurrence rule; on a recurring event pass span all, or span future with occurrence_date (a rule on one occurrence, span this, is refused). With span future from a later occurrence, occurrence_count is refused, as the store counts from the start of the original series: use end_date (#451). On a series that has started, a rule from an occurrence that has already happened must keep the series' pattern (frequency, interval, days_of_week, days_of_month) with its own bound or, while the series has occurrences to come, no bound, an end_date not in the past, or an occurrence_count no smaller than the series' own (#451). Cannot be combined with clear_recurrence. Example: {\"frequency\": \"weekly\", \"interval\": 1, \"days_of_week\": [2,6]} for every Monday and Friday. A key that is not one of this object's properties is refused and nothing is written, so a misspelled bound cannot leave the series open-ended."),
                            "properties": .object([
                                "frequency": .object([
                                    "type": .string("string"),
                                    "enum": .array([.string("daily"), .string("weekly"), .string("monthly"), .string("yearly")]),
                                    "description": .string("Recurrence frequency")
                                ]),
                                "interval": .object([
                                    "type": .string("integer"),
                                    "description": .string("Repeat every N units (default 1; an integer from 1 to 1000)")
                                ]),
                                "end_date": .object([
                                    "type": .string("string"),
                                    "description": .string("When to stop recurring. A date with a time is the instant given; a date only (YYYY-MM-DD) includes that day: it is stored as the day's last second, 23:59:59, in the call's timezone, else the event's own time zone (through an occurrence's own id, that occurrence's zone, the series' unless set elsewhere; a floating event, or one clear_timezone makes floating: this Mac's), so that day's occurrence is kept (#584). Giving occurrence_count too is refused.")
                                ]),
                                "occurrence_count": .object([
                                    "type": .string("integer"),
                                    "description": .string("Maximum number of occurrences, an integer from 1 to 10000. Giving end_date too is refused. A yearly rule with days_of_week repeats in the start's month. With interval 1 and no days_of_month the rule refuses occurrence_count: use frequency monthly with interval 12 or end_date for those days, or yearly without days_of_week for once a year.")
                                ]),
                                "days_of_week": .object([
                                    "type": .string("array"),
                                    "items": .object(["type": .string("integer")]),
                                    "description": .string("Days to repeat (1=Sunday, 2=Monday, ..., 7=Saturday); used by every frequency, and the start has to fall on one of them")
                                ]),
                                "days_of_month": .object([
                                    "type": .string("array"),
                                    "items": .object(["type": .string("integer")]),
                                    "description": .string("Days of month to repeat (1-31), for monthly and yearly rules; refused on daily and weekly rules, which do not use them; the start has to fall on one of them")
                                ])
                            ]),
                            "required": .array([.string("frequency")])
                        ]),
                        "alarms_minutes_offsets": .object([
                            "type": .string("array"),
                            "items": .object(["type": .string("integer")]),
                            "description": .string("List of minutes before the event to trigger reminders (integers from -525600 to 525600, one year). Replaces all existing alarms. Use empty array [] to remove all alarms.")
                        ]),
                        "clear_recurrence": .object([
                            "type": .string("boolean"),
                            "description": .string("Set to true to remove the recurrence rule from the event. A series takes span all, which leaves one event on its first day and deletes the other occurrences. Cannot be combined with recurrence, or with span this or future on a series; to end a series at an occurrence, pass recurrence with the series' whole rule and an end_date after that occurrence's start, with span all. Must be a JSON boolean; strings and numbers are rejected. Omit or JSON null = default.")
                        ]),
                        "structured_location": .object([
                            "type": .string("object"),
                            "description": .string("Structured location with coordinates. If provided, overrides the 'location' text field."),
                            "properties": .object([
                                "title": .object(["type": .string("string"), "description": .string("Location name (e.g., 'Office', 'Home')")]),
                                "latitude": .object(["type": .string("number"), "description": .string("Latitude, from -90 to 90. Give it with longitude or give neither: one without the other is refused")]),
                                "longitude": .object(["type": .string("number"), "description": .string("Longitude, from -180 to 180. Give it with latitude or give neither: one without the other is refused")]),
                                "radius": .object(["type": .string("number"), "description": .string("Radius in meters, greater than 0 (0 or less is refused); omit it to set none")])
                            ]),
                            "required": .array([.string("title")])
                        ]),
                        "timezone": .object(["type": .string("string"), "description": .string("IANA timezone identifier for the event (e.g., 'Europe/Berlin', 'America/New_York'). Sets the event's display timezone. On a recurring series that has started, with span all or span future from an occurrence that has already happened, any identifier other than the event's own (item_timezone) is refused: another spelling of the same zone counts as a change, and so does any zone, this Mac's included, on an event with no zone of its own (item_timezone null). The occurrences repeat at the new zone's wall-clock time, which moved happened ones and lost the last one of a counted series (#478). From an occurrence that has already happened, the event's own identifier is not written again. A zone change over more than one occurrence is also refused while an occurrence deleted on its own is found among them or cannot be ruled out (#503); on a series the check cannot list whole, deletions are checked only up to the date the response reports as deleted_occurrences_checked_until (at least two years from now), so a pass there does not rule out one deleted after that date, which comes back with the write (#506); and over the rest of a series when it may move an occurrence past the end of the series' rule, or when that cannot be checked (#509; a zone without daylight saving on a daily or weekly series keeps the instants), and on a plain monthly or yearly series whose start is or would be on the 29th to 31st it is refused whether or not the series has an end (#513): a zone change alone can move a start on the 1st to the 30th or 31st.")]),
                        "travel_time_minutes": .object(["type": .string("integer"), "description": .string("New travel time before the event, in minutes: an integer from 0 to 1440, 0 clearing it (#628). It uses an undocumented EventKit key; where that key is missing the call is refused with TRAVEL_TIME_UNSUPPORTED and nothing is written. The response's travel_time_minutes is the value read off the event after the save. Through the identifier of an occurrence edited on its own with span all or future it is refused (#416), and an update that writes it on a recurring event cannot be undone (it is not one of the fields #263's whole-series undo restores).")]),
                        "availability": .object(["type": .string("string"), "enum": .array(EventAvailabilityInput.names.map { .string($0) }), "description": .string("New free/busy value: busy, free, tentative or unavailable (#657). The server treats JSON null as left out (the schema lists only the four strings: leave it out instead). With calendar_name, the calendar checked is the new one. It is set only when the calendar the event is saved in supports that value; the response gives the value read off the event after the save. When the call passes a value (not null), the response carries availability (left out when none is read) and availability_note: when the write's check found the calendar does not support the value, the note says only that; otherwise, when the value read back is another one or none, the note states what was read. Through the identifier of an occurrence edited on its own with span all or future it is refused, as every field not listed for that route is (#416). An update that writes it on a recurring event cannot be undone: it is not one of the fields #263's whole-series undo restores (see undo). Measured on iCloud: a one-off event, a whole series (span all) and one occurrence (span this); undo after such a write was not measured.")]),
                        "clear_timezone": .object([
                            "type": .string("boolean"),
                            "description": .string("Set to true to remove the event's own time zone. The server clears the stored zone. On iCloud it read back floating (item_timezone null) immediately, after 90 seconds and after 10 minutes on 2026-11-13. On a Google calendar the series read a time zone again within 90 seconds (#541). Floating calendar times express local wall-clock time. A reader can adjust a time skipped at a daylight-saving change, and display_timezone controls the server's formatted local strings. On iCloud, an occurrence edited while its timed series had no time zone carried its original time as wall-clock time. This server reads a timed RID as an instant and an all-day RID by its local day. On iCloud on a Mac at +08:00, a whole-series time zone write on a series with such an occurrence was refused by the #503 check (#553): the nonzero offset makes this wall-clock reading differ from the intended instant, and the refusal names that cause. The check compares only the dates it lists (#506). Other changes, such as a move after the edit, can leave a stale slot even at UTC. Must be a JSON boolean; strings and numbers are rejected. Omit or JSON null = default. With span all or future, refused on a series that ends by a count of occurrences, or that this call gives a count, whose last occurrence it would drop, unless the result is all-day or the same call clears the rule (#455). Refused like timezone on a recurring series that has started, whatever the zone, as a counted series lost its last occurrence (#455, #478); on a started series with no zone, from an occurrence that has already happened, it writes nothing (a series ending by a count is refused first, #455).")
                        ]),
                        "span": .object([
                            "type": .string("string"),
                            "enum": .array([.string("this"), .string("future"), .string("all")]),
                            "description": .string("For recurring events: 'this' (default) updates only this occurrence, 'future' updates this and all future occurrences, 'all' updates the entire series")
                        ]),
                        "occurrence_date": .object([
                            "type": .string("string"),
                            "description": .string("For recurring events: the date of the specific occurrence to modify (e.g., '2026-03-28' or '2026-03-28T09:30:00+08:00'). Without an offset it is read in the event's current time zone, not in timezone (the zone the event gets); with an offset it is used as given, and its day is taken in the event's current time zone too. A floating or all-day series uses this Mac's time zone. The value names the day the occurrence starts on. An occurrence that runs past midnight is found by the day it starts on; a date or time on the following day, even a time inside that occurrence, selects the occurrence starting on that following day, if any. Required when span is 'this' or 'future' on recurring events.")
                        ])
                    ]),
                    "required": .array([.string("event_id")])
                ]),
                annotations: .init(readOnlyHint: false, destructiveHint: true, openWorldHint: false)
            ),
            seriesUndoTool(
                name: "delete_event",
                description: "Delete a calendar event. For recurring events, use the 'span' parameter (not 'delete_scope') to control scope. When span is 'this' or 'future' on a recurring event, occurrence_date is required to identify the specific occurrence. Span 'all' through the identifier of an occurrence edited on its own would delete that occurrence only, so it is refused and deletes nothing while another occurrence remains (#416); when the series can be listed, the refusal says which id and span delete it. With span 'this' or 'future' through such an identifier occurrence_date must be that occurrence's day. With span 'future' through such an identifier, or with span 'all' through the series' identifier when that goes through its first occurrence (below), the delete is refused and deletes nothing when that occurrence is timed, has no time zone of its own and the /RID= digits at the end of its identifier or external identifier, read as an instant and as its original wall-clock time written as UTC, give two different instants on this Mac, which is so wherever the wall-clock time those digits give occurs once on this Mac, not skipped or repeated by a daylight-saving change, at an offset from UTC that is not 0 (#549: in a timed series with no time zone that delete answered deleted and left the edited occurrence itself, measured on iCloud for one edited in place and for one moved later; without such digits, or where those digits read as one instant both ways (as at offset 0 outside a daylight-saving change), this check does not refuse it, and what it does there was not measured; the check reads the occurrence that would be removed, also when occurrence_date selects it); the refusal names delete_event with span 'this' for that occurrence only and Calendar for the series or the part of it from an occurrence on, and through the series' identifier it says which occurrence the delete would go through. The series' identifier with occurrence_date reaches only an occurrence that is still addressed by the series' identifier (on iCloud and, through EventKit, Google, one that was not edited on its own), and one that starts on that day is resolved as before. When none does and an occurrence of the series that was edited on its own starts on that day, the call is refused, deletes nothing, and the refusal gives that occurrence's identifier (#532: only an occurrence whose identifier is the series' identifier followed by /RID= is found, the shape read on iCloud and, through EventKit, on Google; its identifier is given only when /RID= is followed by digits alone and it passes the echo check on characters and length, and otherwise the text points to list_events); with span 'this' pass it as event_id without occurrence_date (measured on iCloud, where an occurrence edited on its own reports no recurrence rule of its own; where one does, the call asks for occurrence_date; Google and Exchange were not measured), and with span 'future' a delete through it starts at that occurrence's original date, which this server does not read, so it can delete occurrences before that day and leave some after it, and cannot be undone; where the store recorded that occurrence at another time of day than the series, such a delete removed that occurrence and the later ones, and an occurrence the rule shows on its day stayed (#550); in a timed series with no time zone that delete is refused where the occurrence's /RID= reads two ways, as said above (#549). An occurrence edited on its own and moved to another day is not selected through the series' identifier and the day it was moved off: the call answers for what starts on that day (another occurrence of the series, the refusal above for an edited one, or not found when nothing does), and list_events shows the moved occurrence under its own identifier. When no occurrence is on that day, the error names the day as a date in the event's time zone, this Mac's for an event with none (#535). Span 'all' through the series' identifier, when the series' first occurrence was edited on its own and still starts at its original time, or was deleted with the first occurrence left edited on its own, deletes the series with span 'future' from that occurrence, which removed every occurrence (measured on iCloud, open-ended series included); the response adds occurrence_id and undo_note, as that delete cannot be undone. Undo of a deleted occurrence (span 'this') restores it as a one-off event, because an occurrence cannot be put back into its series; an absolute-date alarm of the series becomes an alarm at its start. Undo of span 'future' recreates the series only when the delete started at the series' first occurrence and removed all of it; otherwise (it started at a later occurrence, the last one included, or event_id named an edited occurrence) that undo is refused and its history entry discarded, writing nothing. Undo of a whole-series delete (that case, or span 'all' outside the shape named above) recreates the series from its rules and then restores its exceptions inside the checked window (at most four years, from three years before the delete, or from one day before the first occurrence when that is later, moved earlier for a rule that ends sooner, a count included; for a count, also the four years from its first occurrence when the first window starts later): an occurrence deleted on its own earlier stays deleted, one edited on its own comes back as a separate one-off event that no longer belongs to the series; the undo text says how many of each. Not restored as exceptions, and said in the text: a first occurrence edited or deleted on its own (kept from the rule, so its edit is lost or its deleted occurrence comes back), an edited occurrence moved more than a year outside the window (its slot counts as deleted), a series whose exceptions could not be listed, and a record that does not match the recreated series (none is applied); exceptions outside that window come back from the rules alone. A record holding a plain and an edited occurrence at the series' first slot (#560) is decided before anything is written. First the undo is refused with nothing written and the entry kept, and discard_id gives it up, for a record read through a stand-in whose series has a rule that ends by count or whose edited occurrence starts before the stand-in (#662), more than one edited occurrence at the first slot, and more than one rule or one the undo does not follow. Those refusals come before the earlier path for a slot in the record that the rule does not give. The undo is then refused the same way where no rule slot inside the window is missing from the record (not kept, not another edited occurrence's slot as recorded), where the edited occurrence starts outside the window (before it, past its end, or between a count rule's two windows), or, read through a stand-in, where it does not start within a second of one of those missing slots. In a batch, a member refused by any of these checks refuses the whole batch before any calendar is read or anything written, restore_available included. Otherwise the edited occurrence comes back as a separate one-off event at its start, with its edit, no longer part of the series, as every other edited occurrence does; the series' first occurrence comes back from the rule, the slots missing from the record are removed as above, and the count of occurrences deleted on their own leaves out one of them, as the slot the edited occurrence is taken to have left. The record holds each edited occurrence's start and the slot it is recorded at, not its own slot (the slot its series gave it), so these are known limits, stated as conditions on the record: (a) that count is one too low for each recorded edited occurrence, the written-back one included, whose own slot is not a slot of the recreated series inside the window (for example an edit moved it across the window's edge, or its record is stale after a whole move); one too high for each edited occurrence recorded at a later plain occurrence's slot, except that one slot the record leaves unaccounted for is left out of the count for one such record that starts at it (each slot once, and the written-back record's start takes its slot first, #659); one too high for each further one recorded at a slot that another record names and no plain occurrence holds; and one too high for each edited occurrence whose own slot is inside the window but which was left out of the record (one moved more than a year outside it, which is never listed; one whose stale /RID= lies outside the window is recorded apart and written back at its start with its edit only when it starts inside the window at a slot the record leaves unaccounted for, #665); the same holds on the earlier path for every recorded occurrence but the colliding one; (b) such an occurrence whose own slot the recreated series has outside the window comes back beside a plain occurrence at that slot that was not there before the delete, as on the earlier path for every one but the colliding occurrence; (c) the checks above refuse even where nothing falls under (a) or (b): an edited occurrence starting outside the window, or, through a stand-in, not within a second of a missing slot (for example its time was edited, or its own slot is the slot another record is recorded at, in a chain of stale records). These limits exist because the record holds each edited occurrence's start, not the slot it left; recording that slot is tracked in #673. The answer gives that count and says it can be off by one or more, and that where the slot the written-back occurrence left is outside the window the series can also bring back a plain occurrence there; when the record holds other edited occurrences, it adds that the count can be off by one for each of them, in either direction. A refusal can leave a series deleted that the earlier undo would have restored as before (the record cannot tell those cases from the ones where it lost the edited occurrence). Where the recreated series does not list what was decided (every slot the record holds, a slot missing from the record, and the checks above against its own slots), it is deleted again and the undo refused, keeping the entry; in a batch, the members undone before it stay restored and the answer is the partial batch undo, which carries that refusal. If restoring them fails the recreated series and the one-off events are deleted again and the entry is kept for a retry; if that delete fails too, the error says so and the entry (in a batch, that member) is dropped. Undoing the earlier delete of an occurrence whose slot the restored series already holds (matched by the series' identifiers and the occurrence's original slot, not by title) writes nothing and says so. The check cannot tell that hold apart from an occurrence edited on its own before a whole-series move, whose identifier may still record its original slot (#660), as measured once on iCloud: when the deleted occurrence had been edited on its own and no occurrence that follows the series' rule (a plain one, under the recorded name, one an undo recreated from it, or one a rename of this server gave it) starts where it started, the undo is refused instead, writing nothing and keeping the entry; the answer names that start and the slot the record names, says the check cannot decide, says to look at both places, and says to give the entry up with discard_id before recreating the occurrence by hand. The accepted cost: such a record is refused also where its slot really came back and the held answer was right, for example an occurrence moved on its own whose slot the series brought back, or an occurrence whose slot the series brought back from its rules alone and whose occurrence at that slot was then edited again. For a split move's source the copy is not looked up.",
                inputSchema: .object([
                    "type": .string("object"),
                    "properties": .object([
                        "event_id": .object(["type": .string("string"), "description": .string("The event identifier")]),
                        "span": .object([
                            "type": .string("string"),
                            "enum": .array([.string("this"), .string("future"), .string("all")]),
                            "description": .string("For recurring events: 'this' (default) deletes only this occurrence, 'future' deletes this and all future occurrences, 'all' deletes the entire recurring series")
                        ]),
                        "occurrence_date": .object([
                            "type": .string("string"),
                            "description": .string("For recurring events: the date of the specific occurrence to act on (e.g., '2026-03-28' or '2026-03-28T09:30:00+08:00'): the day the occurrence starts on, in the event's time zone. An occurrence that runs past midnight is found by the day it starts on; a date or time on the following day, even a time inside that occurrence, selects the occurrence starting on that following day, if any. Required when span is 'this' or 'future' on recurring events.")
                        ])
                    ]),
                    "required": .array([.string("event_id")])
                ]),
                annotations: .init(readOnlyHint: false, destructiveHint: true, openWorldHint: false)
            ),

            // Undo/Redo Tools
            seriesUndoTool(
                name: "undo",
                description: "Undo the most recent recorded calendar or reminder operation. Returns what was undone. Refuses without writing anything when the event or reminder was changed after that operation in a way the undo would overwrite or delete, or, for a recurring event created here, when occurrences were edited on their own or could not be checked; the error names the changed fields and says what can be done. For the undo of an update_event on a one-off event or of an update_reminder, the error also lists, separately, the fields the update changed and the fields changed after it; when none of the later edits is in what the update changed (an event's start, end, all-day flag, time zone, alarms, calendar and availability count as one, and so do its location and place; a reminder's due date, start date, alarms, repetition, completion and list count as one), it says so, and undo with keep_later_edits set to true (ask the user first) restores only what the update changed, keeps the later edits, and names both; when a later edit is in what the update changed, or the update changed none of the fields undo restores, it runs as without it (#265). The record stays in undo_history: undo again once a changed field is changed back (a change made back through this server is an entry of its own above this one, which the next undo takes first: give it up with discard_id, then undo again), or pass its id as discard_id if the user agrees to give up that undo (the only choice for occurrences edited on their own, unchecked occurrences, or a series whose rule was shortened or whose first occurrence was deleted later). The undo of an update_reminder or delete_reminder is also refused, and its record kept, when the reminder list it restores into is not found under its recorded identifier; giving up the undo of a delete_reminder loses the deleted reminder. The undo of a delete_event, an update_event or a move of an event is refused the same way, its record kept, when the calendar it restores into is not found under its recorded identifier (judged after a Calendar access check and one re-read of the calendars, which can still show an older view); the error names the event, not the calendar or its account, and giving up the undo of a delete_event loses the deleted event. The undo of a delete_events_batch, delete_reminders_batch or cleanup_completed_reminders is refused before any write, its record kept whole, when the calendar or list of any of its items is missing or read-only (the error counts the items this stops and those whose calendar or list is in place); giving up that undo with discard_id drops every item of the entry. Called with restore_available set to true (ask the user first), such a batch instead restores the items whose calendar or list is in place and keeps an entry of only the others, under the same id (success: true, partial: true, kept: their count); a later undo restores them once their calendar or list is back, and discard_id then drops only them. When no item can be restored the refusal stands; restore_available changes nothing for any other undo (#287). A batch undo that fails part-way keeps only the items not yet restored. On a partial restore it keeps the kept items too. A batch undo, whether it finishes or stops part-way, names the first five restored reminders whose store holds fields differently, with their fields, then says how many more. When the undo of a delete_reminder recreates the reminder and the store then holds some of its fields differently (a save that reported an error but was written), the message names those fields and asks to check the reminder. Six refusals discard the record instead, writing nothing: a create_calendar, update_calendar or delete_calendar, which undo never reverts (its entry is recorded so that undo does not revert an older operation in its place; once it is discarded, the next undo reverts the operation recorded before it); an update_event that touched a recurring event (one occurrence, span future or all, or rules added or removed), which undo does not restore, except the whole-series update below; an update_event or a move of a one-off event that repeats or is an edited occurrence by the time of the undo (revert either in Calendar if wanted; the calendar it restores into is read first, so when that calendar is missing the missing-calendar refusal comes first and the record is kept); a delete_event span future that did not start at the series' first occurrence and remove it all, or a delete_events_batch that holds such a delete (refused before any of its events is restored); and two for recurring reminder completions whose identifier now resolves to another occurrence. The exception (#263): the undo of an update_event that \(SeriesUpdateUndo.restorableShape) (undo_history marks it with 'whole series; undo restores its' followed by the fields; any other whole-series update is listed as undo not available) writes those fields back across the series in one save, and only when the series still reads under its identifier as the same series, with the same rule, on iCloud, with the values the update left, and with exactly the occurrences edited or deleted on their own it had after the update; otherwise nothing is written and the entry is kept (discard_id gives it up). After the save it reads the series back; when that does not show the series as it was before the update, the error says what differs and the entry is discarded. keep_later_edits does not apply to it, and its redo writes nothing. \(SeriesUpdateUndo.restorableShapeNotes) Undo of a delete of one occurrence restores it as a one-off event, not into its series; undo of a whole-series delete (delete_event span future from the first occurrence, or span all) recreates the series from its rules and then restores its exceptions inside the checked window (at most four years, from three years before the delete, or from one day before the first occurrence when that is later, moved earlier for a rule that ends sooner, a count included; for a count, also the four years from its first occurrence when the first window starts later): an occurrence deleted on its own earlier stays deleted, one edited on its own comes back as a separate one-off event that no longer belongs to the series; the undo text says how many of each. Not restored as exceptions, and said in the text: a first occurrence edited or deleted on its own (kept from the rule, so its edit is lost or its deleted occurrence comes back), an edited occurrence moved more than a year outside the window (its slot counts as deleted), a series whose exceptions could not be listed, and a record that does not match the recreated series (none is applied); exceptions outside that window come back from the rules alone. A record holding a plain and an edited occurrence at the series' first slot (#560) is decided before anything is written. First the undo is refused with nothing written and the entry kept, and discard_id gives it up, for a record read through a stand-in whose series has a rule that ends by count or whose edited occurrence starts before the stand-in (#662), more than one edited occurrence at the first slot, and more than one rule or one the undo does not follow. Those refusals come before the earlier path for a slot in the record that the rule does not give. The undo is then refused the same way where no rule slot inside the window is missing from the record (not kept, not another edited occurrence's slot as recorded), where the edited occurrence starts outside the window (before it, past its end, or between a count rule's two windows), or, read through a stand-in, where it does not start within a second of one of those missing slots. In a batch, a member refused by any of these checks refuses the whole batch before any calendar is read or anything written, restore_available included. Otherwise the edited occurrence comes back as a separate one-off event at its start, with its edit, no longer part of the series, as every other edited occurrence does; the series' first occurrence comes back from the rule, the slots missing from the record are removed as above, and the count of occurrences deleted on their own leaves out one of them, as the slot the edited occurrence is taken to have left. The record holds each edited occurrence's start and the slot it is recorded at, not its own slot (the slot its series gave it), so these are known limits, stated as conditions on the record: (a) that count is one too low for each recorded edited occurrence, the written-back one included, whose own slot is not a slot of the recreated series inside the window (for example an edit moved it across the window's edge, or its record is stale after a whole move); one too high for each edited occurrence recorded at a later plain occurrence's slot, except that one slot the record leaves unaccounted for is left out of the count for one such record that starts at it (each slot once, and the written-back record's start takes its slot first, #659); one too high for each further one recorded at a slot that another record names and no plain occurrence holds; and one too high for each edited occurrence whose own slot is inside the window but which was left out of the record (one moved more than a year outside it, which is never listed; one whose stale /RID= lies outside the window is recorded apart and written back at its start with its edit only when it starts inside the window at a slot the record leaves unaccounted for, #665); the same holds on the earlier path for every recorded occurrence but the colliding one; (b) such an occurrence whose own slot the recreated series has outside the window comes back beside a plain occurrence at that slot that was not there before the delete, as on the earlier path for every one but the colliding occurrence; (c) the checks above refuse even where nothing falls under (a) or (b): an edited occurrence starting outside the window, or, through a stand-in, not within a second of a missing slot (for example its time was edited, or its own slot is the slot another record is recorded at, in a chain of stale records). These limits exist because the record holds each edited occurrence's start, not the slot it left; recording that slot is tracked in #673. The answer gives that count and says it can be off by one or more, and that where the slot the written-back occurrence left is outside the window the series can also bring back a plain occurrence there; when the record holds other edited occurrences, it adds that the count can be off by one for each of them, in either direction. A refusal can leave a series deleted that the earlier undo would have restored as before (the record cannot tell those cases from the ones where it lost the edited occurrence). Where the recreated series does not list what was decided (every slot the record holds, a slot missing from the record, and the checks above against its own slots), it is deleted again and the undo refused, keeping the entry; in a batch, the members undone before it stay restored and the answer is the partial batch undo, which carries that refusal. If restoring them fails the recreated series and the one-off events are deleted again and the entry is kept for a retry; if that delete fails too, the error says so and the entry (in a batch, that member) is dropped. Undoing the earlier delete of an occurrence whose slot the restored series already holds (matched by the series' identifiers and the occurrence's original slot, not by title) writes nothing and says so. The check cannot tell that hold apart from an occurrence edited on its own before a whole-series move, whose identifier may still record its original slot (#660), as measured once on iCloud: when the deleted occurrence had been edited on its own and no occurrence that follows the series' rule (a plain one, under the recorded name, one an undo recreated from it, or one a rename of this server gave it) starts where it started, the undo is refused instead, writing nothing and keeping the entry; the answer names that start and the slot the record names, says the check cannot decide, says to look at both places, and says to give the entry up with discard_id before recreating the occurrence by hand. The accepted cost: such a record is refused also where its slot really came back and the held answer was right, for example an occurrence moved on its own whose slot the series brought back, or an occurrence whose slot the series brought back from its rules alone and whose occurrence at that slot was then edited again. In a delete_events_batch undo, an occurrence's member is decided by the same rule when its turn comes, after its series' member was undone when the batch has one: written back when its recorded slot is not held then; refused when that slot is held and both conditions hold (the entry is kept with every member not yet undone, and discard_id gives up that whole entry); the held answer as before when that slot is held and an occurrence that follows the rule starts at its start. For example, with no series move the series' record normally has that slot as deleted on its own, so the occurrence is written back; after a whole-series move the record may name a stale slot that the recreated series holds, and the member is refused. For a split move's source the copy is not looked up. Only works for operations in the current server session. The undo of an in-place move, or of an update_event that changed the calendar of a one-off event and left it one-off, can give the event a new identifier where the store does that (measured within a Google account; for a calendar update also between iCloud and Google); the answer then ends with the new ID, and older entries of that event follow it (#484). The undo of a delete_event of a one-off event or of a whole series, of a delete_reminder, or of one member of a batch delete writes the item again; where the store gives it a new identifier, as iCloud did (a single undo's answer gives it as the new ID), older entries of that event or reminder follow it, so a further undo acts on the recreated item and is checked like any undo (#538, measured on iCloud). They do not follow a series whose occurrences edited on their own came back as separate events: its older entries keep the old identifier; when one of them is an entry whose undo looks the series up (its create, an update of it while it was one-off, an in-place move of the whole event, a whole-series update that undo could restore, #263; not the entry of a move by copy, whose undo restores the original first and looks the copy up only after that restore succeeded, reporting a copy it does not find as not found, or, for a split move whose occurrence's slot its series already holds, writes nothing and does not look the copy up), the answer of the delete's undo (a batch undo's too) says so, and the undo of such an entry that is not found answers that the series it names was recreated as a new one, so it can only be given up with discard_id; when the recreated series reads back under the removed identifier, no entry is flagged and nothing is said. Entries that name the series by the own identifier of one of its occurrences (a whole-series move made through it, #426) are neither moved nor flagged, and their undo, once the calendar it moves the series back to is found (a missing one is refused first), answers the generic not-found while the removed identifier no longer resolves (as on iCloud). The undo of one occurrence's delete, of a split move or of a move by copy moves no entry, and the undo of a delete moves no entry of a whole-series update that undo could restore (#263): it was recorded against the series as it was, with its occurrences. On a calendar hosted by Google, the alarms that the undo of a delete_event of a one-off event writes back come out as a copy's do (see copy_event; #317, measured); the undo of a series, an occurrence or a batch was not measured. An undo of an update_reminder, a keep_later_edits merge or a completion whose reminder is no longer at the occurrence it was checked at (completed or changed elsewhere in between) is refused with nothing written and the entry kept (#459).",
                inputSchema: .object([
                    "type": .string("object"),
                    "properties": .object([
                        "discard_id": .object(["type": .string("string"), "description": .string("Explicitly discard only the current top undo record with this UUID from undo_history. Does not modify events/reminders or create redo history; cannot be reversed. Omit for normal undo.")]),
                        "restore_available": .object(["type": .string("boolean"), "description": .string("#287: for a batch undo refused because some items' calendars or lists are missing or read-only, restore the items whose calendar or list is in place and keep only the others in the entry, under the same id. Ask the user first. Not with discard_id; no effect on any other undo. Default false.")]),
                        "keep_later_edits": .object(["type": .string("boolean"), "description": .string("#265: for the undo of an update_event on a one-off event or of an update_reminder that was refused because the item changed after the update, restore only the fields the update changed and keep the later edits, when none of them is in what the update changed (fields that move together count as one; the refusal says whether this applies). Ask the user first. Not with discard_id or restore_available; any other undo runs as without it. Default false.")])
                    ])
                ]),
                annotations: .init(readOnlyHint: false, destructiveHint: true, openWorldHint: false)
            ),
            Tool(
                name: "redo",
                description: "Redo the last undone operation. Only available after an undo. Only completions (complete_reminder) are written again. For any other record (a create, delete, update or move, or a batch of deletes) redo writes nothing, leaves the undo history unchanged, and answers success: false with the tool that repeats the operation; that entry is then removed from the redo history, and the next redo applies to whatever is then on top of it. Redo does not replay a create, delete, update or move by design: the tool that made it repeats it, with its own checks and its own undo entry. Redo of a completion refuses without writing anything when the reminder was changed after the undo; the redo entry is kept, except for a recurring reminder whose identifier now resolves to another occurrence, whose entry is discarded. A completion redo whose reminder is no longer at the occurrence it was checked at (completed or changed elsewhere in between) is refused with nothing written and the entry kept (#459).",
                inputSchema: .object([
                    "type": .string("object"),
                    "properties": .object([:])
                ]),
                annotations: .init(readOnlyHint: false, destructiveHint: true, openWorldHint: false)
            ),
            Tool(
                name: "undo_history",
                description: "List undoable operations with timestamps. Shows the undo stack (newest first) and redo stack.",
                inputSchema: .object([
                    "type": .string("object"),
                    "properties": .object([
                        "limit": .object([
                            "type": .string("integer"),
                            "description": .string("Maximum number of entries to return (default: 10)")
                        ])
                    ])
                ]),
                annotations: .init(readOnlyHint: true, destructiveHint: false, openWorldHint: false)
            ),

            // Reminder Tools
            Tool(
                name: "list_reminders",
                description: "List reminders from the Reminders app with optional filtering, sorting, and limiting. Includes has_recurrence, full public reminder_recurrence_rules (legacy alias recurrence_rules), due date precision, the start date (start, in the due shape; start_date/start_date_local) and time-based alarms (alarms: relative minutes_before, measured from the due date: positive = before the due date, negative = after; or absolute absolute_date; [] when none; location alarms stay in location_trigger). A date-only due (due.time null) is a day: is_overdue becomes true only once that day has ended in the host time zone, its due_date / due_date_local are 00:00 of the day in the host time zone, and a start stored as 00:00 without a time zone reads as a day in start (time null). Reports item_timezone (the reminder's own time zone; null when floating), where floating means the reminder stores no time zone; timezone is the host time zone, the zone of the *_local strings, not the reminder's.",
                inputSchema: .object([
                    "type": .string("object"),
                    "properties": .object([
                        "completed": .object(["type": .string("boolean"), "description": .string("Legacy filter: true=completed, false=incomplete, omit or JSON null=all. Must be a JSON boolean; strings and numbers are rejected even when 'filter' is supplied. Prefer using 'filter' parameter instead.")]),
                        "filter": .object([
                            "type": .string("string"),
                            "enum": .array([.string("all"), .string("incomplete"), .string("completed"), .string("overdue")]),
                            "description": .string("Filter reminders: 'all' (default), 'incomplete', 'completed', 'overdue' (incomplete with past due date; a date-only due only once its day has ended in the host time zone). Takes priority over 'completed' parameter.")
                        ]),
                        "sort": .object([
                            "type": .string("string"),
                            "enum": .array([.string("due_date"), .string("creation_date"), .string("priority"), .string("title")]),
                            "description": .string("Sort by: 'due_date' (default, nulls last; a date-only due sorts at the start of its day, before the timed dues of that day), 'creation_date', 'priority' (high→low), 'title' (alphabetical)")
                        ]),
                        "limit": .object([
                            "type": .string("integer"),
                            "description": .string("Maximum number of reminders to return")
                        ]),
                        "calendar_name": .object(["type": .string("string"), "description": .string("Optional reminder list name")]),
                        "calendar_source": .object(["type": .string("string"), "description": .string("Calendar source (e.g., 'iCloud', 'Google'). Narrows a name that lists of different accounts share. Lists of one account that share a name can only be told apart by calendar_id.")]),
                        "calendar_id": .object(["type": .string("string"), "description": .string("Reminder list id from list_calendars (type='reminder'). Chooses one list even when several share a name and source; it must agree with calendar_name and calendar_source when those are given.")])
                    ])
                ]),
                annotations: .init(readOnlyHint: true, destructiveHint: false, openWorldHint: false)
            ),
            Tool(
                name: "create_reminder",
                description: "Create a new reminder. A due_date given as a bare date (YYYY-MM-DD) makes a date-only reminder: a date with no time, as Reminders.app makes one; with a time it is a timed reminder in the host time zone. A create with a due date returns date_sync, as update_reminder does, with aligned judged on the saved reminder: for a bare date, false when the due reads back with a time or missing; for a time, false when the due reads back without its time or time zone even after it is written again around the start and saved a second time (as update_reminder does); for either, false when the reminder cannot be re-read. The duplicate check counts a bare date as 00:00 of that day, so a reminder with the same title at 00:00 of that day (how earlier versions stored a bare date) makes the call answer skipped, and its note says to use update_reminder with the bare date to make that one date-only. If the save reports an error but the reminder turns out to be saved, the call succeeds; when the store then holds some of its fields differently, the response's store_differs lists their keys, from `title`, `list`, `notes`, `priority`, `completion`, `url`, `start`, `due`, `due time zone`, `alarm count` and `recurrence rule count`, and note says to check the reminder and that creating it again with the same parameters may make a second copy.",
                inputSchema: .object([
                    "type": .string("object"),
                    "properties": .object([
                        "title": .object(["type": .string("string"), "description": .string("Reminder title")]),
                        "notes": .object(["type": .string("string"), "description": .string("Optional notes")]),
                        "due_date": .object(["type": .string("string"), "description": .string("Optional due date. A bare date (2026-01-30) makes a date-only reminder, with no time; for a time, ISO8601 with timezone (e.g., 2026-01-30T17:00:00+08:00)")]),
                        "priority": .object(["type": .string("integer"), "description": .string("Priority: 0=none, 1=high, 5=medium, 9=low; an integer from 0 to 9, anything else is refused, not clamped. Omit or JSON null = 0")]),
                        "calendar_name": .object(["type": .string("string"), "description": .string("Target reminder list name (required unless calendar_id is given; use list_calendars with type='reminder' to see available options)")]),
                        "calendar_source": .object(["type": .string("string"), "description": .string("Calendar source (e.g., 'iCloud', 'Google'). Narrows a name that lists of different accounts share. Lists of one account that share a name can only be told apart by calendar_id.")]),
                        "calendar_id": .object(["type": .string("string"), "description": .string("Reminder list id from list_calendars (type='reminder'); required unless calendar_name is given. Chooses one list even when several share a name and source; it must agree with calendar_name and calendar_source when those are given.")]),
                        "recurrence": .object([
                            "type": .string("object"),
                            "description": .string("Recurrence rule. Example: {\"frequency\": \"daily\"} for daily reminder. A key that is not one of this object's properties is refused and nothing is written, so a misspelled bound cannot leave the series open-ended."),
                            "properties": .object([
                                "frequency": .object([
                                    "type": .string("string"),
                                    "enum": .array([.string("daily"), .string("weekly"), .string("monthly"), .string("yearly")]),
                                    "description": .string("Recurrence frequency")
                                ]),
                                "interval": .object([
                                    "type": .string("integer"),
                                    "description": .string("Repeat every N units (default 1; an integer from 1 to 1000)")
                                ]),
                                "end_date": .object([
                                    "type": .string("string"),
                                    "description": .string("When to stop recurring. A date with a time is the instant given; a date only (YYYY-MM-DD) is stored as the last second of that day, 23:59:59, in this Mac's time zone, also when the due date has another zone (#584; whether Reminders then keeps that day's occurrence was not measured). Giving occurrence_count too is refused.")
                                ]),
                                "occurrence_count": .object([
                                    "type": .string("integer"),
                                    "description": .string("Maximum number of occurrences, an integer from 1 to 10000. Giving end_date too is refused.")
                                ]),
                                "days_of_week": .object([
                                    "type": .string("array"),
                                    "items": .object(["type": .string("integer")]),
                                    "description": .string("Days to repeat (1=Sunday, 2=Monday, ..., 7=Saturday); used by every frequency")
                                ]),
                                "days_of_month": .object([
                                    "type": .string("array"),
                                    "items": .object(["type": .string("integer")]),
                                    "description": .string("Days of month to repeat (1-31), for monthly and yearly rules; refused on daily and weekly rules, which do not use them")
                                ])
                            ]),
                            "required": .array([.string("frequency")])
                        ]),
                        "tags": .object([
                            "type": .string("array"),
                            "items": .object(["type": .string("string")]),
                            "description": .string("Tags for the reminder (stored as #hashtag text in notes, searchable via MCP). Example: [\"grocery\", \"urgent\"]")
                        ]),
                        "alarms_minutes_offsets": .object([
                            "type": .string("array"),
                            "items": .object(["type": .string("integer")]),
                            "description": .string("Relative alarms, in minutes before the due date (positive = before, negative = after; integers from -525600 to 525600, one year). Writes only the relative alarms: absolute-date alarms and the location trigger are not changed. Needs a due_date with a time: refused without a due date (the alarm would never fire) and on a date-only reminder (when Reminders fires it there has not been measured), and nothing is created. On a recurring reminder EventKit is expected to move the alarm with each occurrence; that is not yet checked on a device. The response lists the relative alarms read back as alarms_minutes_offsets (minutes before); a skipped duplicate gets alarms_applied false; if the reminder cannot be re-read after the save, or store_differs lists alarm count, alarms_minutes_offsets is left out and alarms_read_back is false with alarms_read_back_note. \(ReminderRelativeAlarms.alarmNoteCondition) \(ReminderRelativeAlarms.alarmDisplayNote)")
                        ]),
                        "location_trigger": .object([
                            "type": .string("object"),
                            "description": .string("Location-based trigger. Reminder fires when entering or leaving the geofence."),
                            "properties": .object([
                                "title": .object(["type": .string("string"), "description": .string("Location name (e.g., 'Home', 'Office')")]),
                                "latitude": .object(["type": .string("number"), "description": .string("Latitude, from -90 to 90")]),
                                "longitude": .object(["type": .string("number"), "description": .string("Longitude, from -180 to 180")]),
                                "radius": .object(["type": .string("number"), "description": .string("Geofence radius in meters, greater than 0 (default 100 when omitted; 0 or less is refused, not replaced)")]),
                                "proximity": .object([
                                    "type": .string("string"),
                                    "enum": .array([.string("enter"), .string("leave")]),
                                    "description": .string("When to trigger: 'enter' when arriving, 'leave' when departing. Required, and exactly one of these two: another value, including another case such as 'Leave', is refused")
                                ])
                            ]),
                            "required": .array([.string("title"), .string("latitude"), .string("longitude"), .string("proximity")])
                        ])
                    ]),
                    "required": .array([.string("title")])
                ]),
                annotations: .init(readOnlyHint: false, destructiveHint: false, openWorldHint: false)
            ),
            Tool(
                name: "update_reminder",
                description: "Update an existing reminder. The save commits on a separate store and writes only the fields the call changes, so a save that fails at commit changes nothing (#459, measured); a save that lands but cannot be read back answers writeStoreReadBackFailed and keeps its undo record. EventKit refusals 18, 23 and 26 left nothing behind and answer as a plain error. A failed second save of a due date (see date_sync) answers with aligned false and no error; it ran on the separate store too and is dropped with it. Changing due_date moves the start date and any absolute-date alarm by the same amount (in the rows measured, the Reminders.app list showed the earliest time-based alarm, relative or absolute); clear_due_date also clears the start date and removes absolute-date alarms. A due_date given as a bare date (YYYY-MM-DD) makes the reminder date-only instead, with no time: the start date is set to that day, also when it was set apart from the due date, and absolute-date alarms are removed, since Reminders.app would go on showing the earliest one's time; relative and location alarms are kept (if relative alarms remain, the response's alarms_note says so, see alarms_minutes_offsets); date_sync counts the removed alarms, and the response's note says how many and that undo restores them while this server is running, if the reminder has not been changed since. Giving the reminder's own date removes its time. realign_to_due instead puts them onto the due date, new or current, whatever it moved by: use it to repair a reminder whose alarm already disagrees with its due date. Relative and location alarms are unchanged; a moved alarm is written as a new alarm and keeps only its sound and email. The response's date_sync reports what moved and aligned: whether, on the saved reminder, the start date and the earliest absolute-date alarm agree with the due date. A start agrees on the due's day for a date-only due; for a timed due it agrees at the due instant, or on the due's day at midnight or without a time (that is how a date-only start is stored). An alarm set apart on purpose reads false, and so does a timed due that could only be saved without its time or zone, or a reminder that could not be read back after the save. Only updates that touch the due date (due_date, realign_to_due), the rule (recurrence, clear_recurrence) or the relative alarms (alarms_minutes_offsets) are read back after saving. The response's id is the reminder's identifier after the save; id_changed says whether it differs from reminder_id (a move to a list in another account may change it), and previous_id (only when it changed) repeats the reminder_id you passed. An update that makes the reminder date-only or undated while it keeps relative alarms adds alarms_note. recurrence replaces the reminder's recurrence rule and does not move the due date (recurrence_note says when the due is not on the rule's days), and clear_recurrence removes it; clear_due_date on a reminder that keeps repeating is refused (pass clear_recurrence with it).",
                inputSchema: .object([
                    "type": .string("object"),
                    "properties": .object([
                        "reminder_id": .object(["type": .string("string"), "description": .string("The reminder identifier")]),
                        "title": .object(["type": .string("string"), "description": .string("New title")]),
                        "notes": .object(["type": .string("string"), "description": .string("New notes")]),
                        "due_date": .object(["type": .string("string"), "description": .string("New due date. A bare date (2026-01-30) makes the reminder date-only (see the tool description); for a time, ISO8601 with timezone (e.g., 2026-01-30T17:00:00+08:00)")]),
                        "clear_due_date": .object([
                            "type": .string("boolean"),
                            "description": .string("Set to true to remove due date from reminder Must be a JSON boolean; strings and numbers are rejected. Omit or JSON null = default.")
                        ]),
                        "realign_to_due": .object([
                            "type": .string("boolean"),
                            "description": .string("Set to true to put the start date and absolute-date alarms onto the due date (due_date if given, otherwise the current one) instead of moving them by the change. Relative alarms stay, so an early relative alarm still sets what the Reminders.app list shows. The earliest absolute-date alarm lands on the due date and later ones keep their spacing after it, so with several alarms a stale one earlier than an intended early alarm pushes the early alarm past the due date; with a date-only due they move to its day and keep their time. A start that already agrees with the due date (any time on its day for a date-only due; the due instant, or its day at midnight or without a time, for a timed due) is left as it is; any other start is set to the due date. Cannot be combined with clear_due_date; fails when the reminder has no due date and none is given. With a bare-date due_date it changes nothing further: absolute-date alarms are removed. Must be a JSON boolean; strings and numbers are rejected. Omit or JSON null = default.")
                        ]),
                        "priority": .object(["type": .string("integer"), "description": .string("New priority: 0=none, 1=high, 5=medium, 9=low; an integer from 0 to 9, anything else is refused before any field is written. Omit or JSON null = left as it is")]),
                        "calendar_name": .object(["type": .string("string"), "description": .string("Move reminder to a different list. A list in another account may give the reminder a new identifier: use the response's id (see id_changed).")]),
                        "calendar_source": .object(["type": .string("string"), "description": .string("Calendar source (e.g., 'iCloud', 'Google'). Narrows a name that lists of different accounts share. Lists of one account that share a name can only be told apart by calendar_id.")]),
                        "calendar_id": .object(["type": .string("string"), "description": .string("Reminder list id from list_calendars (type='reminder'). Chooses one list even when several share a name and source; it must agree with calendar_name and calendar_source when those are given.")]),
                        "alarms_minutes_offsets": .object([
                            "type": .string("array"),
                            "items": .object(["type": .string("integer")]),
                            "description": .string("Replaces only the relative alarms, in minutes before the due date (positive = before, negative = after; integers from -525600 to 525600, one year); [] removes them. Absolute-date alarms and the location trigger are not changed (unlike update_event, whose list replaces all alarms). A non-empty list needs the reminder to have a due date with a time after the call: refused without one and on a date-only reminder (when Reminders fires it there has not been measured), and nothing is written. The response lists the relative alarms read back as alarms_minutes_offsets, with alarms_differ and alarms_note when they are not the ones asked for; if the reminder cannot be re-read after the save, alarms_minutes_offsets is left out and alarms_read_back is false with alarms_read_back_note. \(ReminderRelativeAlarms.alarmNoteCondition) \(ReminderRelativeAlarms.alarmDisplayNote) A call with due_date or realign_to_due and no alarms_minutes_offsets gets the same note on the same condition; a call that touches neither, such as a title change, gets none, and neither does a date-only reminder, so no note does not mean the list shows the due time. When a call without alarms_minutes_offsets changes the due date (due_date or clear_due_date) and the saved reminder is date-only or has no due date while it keeps relative alarms, they stay (nothing else is written) and alarms_note says how many are left, that they cannot fire as before (no due date, or a date-only one whose firing is not measured) and that alarms_minutes_offsets: [] removes them, unless the reminder could not be re-read after the save (date_sync.aligned false).")
                        ]),
                        "location_trigger": .object([
                            "type": .string("object"),
                            "description": .string("Location-based trigger. Reminder fires when entering or leaving the geofence."),
                            "properties": .object([
                                "title": .object(["type": .string("string"), "description": .string("Location name (e.g., 'Home', 'Office')")]),
                                "latitude": .object(["type": .string("number"), "description": .string("Latitude, from -90 to 90")]),
                                "longitude": .object(["type": .string("number"), "description": .string("Longitude, from -180 to 180")]),
                                "radius": .object(["type": .string("number"), "description": .string("Geofence radius in meters, greater than 0 (default 100 when omitted; 0 or less is refused, not replaced)")]),
                                "proximity": .object([
                                    "type": .string("string"),
                                    "enum": .array([.string("enter"), .string("leave")]),
                                    "description": .string("When to trigger: 'enter' when arriving, 'leave' when departing. Required, and exactly one of these two: another value, including another case such as 'Leave', is refused")
                                ])
                            ]),
                            "required": .array([.string("title"), .string("latitude"), .string("longitude"), .string("proximity")])
                        ]),
                        "recurrence": .object([
                            "type": .string("object"),
                            "description": .string("Replaces the reminder's recurrence rule (same object as create_reminder's recurrence, without excluded_occurrence_dates); the identifier stays. It does not move the due date: when the due date is not on the new rule's days, the pending occurrence stays on it, and the response adds recurrence_note (after it is completed the reminder repeats on the rule's days: measured on iCloud for a weekly rule, expected for other rules); pass due_date to update_reminder to move it. days_of_week is used by every frequency and days_of_month by monthly and yearly. Needs a due date after the call (the request's or the stored one); refused on a completed reminder. The response reads back has_recurrence, reminder_recurrence_rules and due from the saved reminder after re-reading it (recurrence_read_back false, with recurrence_read_back_note, when it cannot be re-read). Cannot be combined with clear_recurrence. Undo restores the previous rule. A key that is not one of this object's properties is refused and nothing is written, so a misspelled bound cannot leave the series open-ended."),
                            "properties": .object([
                                "frequency": .object([
                                    "type": .string("string"),
                                    "enum": .array([.string("daily"), .string("weekly"), .string("monthly"), .string("yearly")]),
                                    "description": .string("Recurrence frequency")
                                ]),
                                "interval": .object([
                                    "type": .string("integer"),
                                    "description": .string("Repeat every N units (default 1; an integer from 1 to 1000)")
                                ]),
                                "end_date": .object([
                                    "type": .string("string"),
                                    "description": .string("When to stop recurring. A date with a time is the instant given; a date only (YYYY-MM-DD) is stored as the last second of that day, 23:59:59, in this Mac's time zone, also when the due date has another zone (#584; whether Reminders then keeps that day's occurrence was not measured). Giving occurrence_count too is refused.")
                                ]),
                                "occurrence_count": .object([
                                    "type": .string("integer"),
                                    "description": .string("Maximum number of occurrences, an integer from 1 to 10000. Giving end_date too is refused.")
                                ]),
                                "days_of_week": .object([
                                    "type": .string("array"),
                                    "items": .object(["type": .string("integer")]),
                                    "description": .string("Days to repeat (1=Sunday, 2=Monday, ..., 7=Saturday); used by every frequency")
                                ]),
                                "days_of_month": .object([
                                    "type": .string("array"),
                                    "items": .object(["type": .string("integer")]),
                                    "description": .string("Days of month to repeat (1-31), for monthly and yearly rules; refused on daily and weekly rules, which do not use them")
                                ])
                            ]),
                            "required": .array([.string("frequency")])
                        ]),
                        "clear_recurrence": .object([
                            "type": .string("boolean"),
                            "description": .string("Set to true to remove the reminder's recurrence rule, making it one-off; the due date stays. A repeating reminder must have a due date, so clear_due_date on a reminder that keeps repeating is refused: pass clear_recurrence with it to make the reminder one-off without a due date. Cannot be combined with recurrence. Must be a JSON boolean; strings and numbers are rejected. Omit or JSON null = default.")
                        ]),
                        "clear_location_trigger": .object([
                            "type": .string("boolean"),
                            "description": .string("Set to true to remove the reminder's location trigger. Cannot be combined with location_trigger (which replaces it): the pair is refused and nothing is written. Must be a JSON boolean; strings and numbers are rejected. Omit or JSON null = default.")
                        ]),
                        "tags": .object([
                            "type": .string("array"),
                            "items": .object(["type": .string("string")]),
                            "description": .string("Replace existing tags with these new tags (stored as #hashtag text in notes). Example: [\"grocery\", \"urgent\"]")
                        ]),
                        "clear_tags": .object([
                            "type": .string("boolean"),
                            "description": .string("Set to true to remove all tags from the reminder. Cannot be combined with tags (which replaces them): the pair is refused and nothing is written. Must be a JSON boolean; strings and numbers are rejected. Omit or JSON null = default.")
                        ])
                    ]),
                    "required": .array([.string("reminder_id")])
                ]),
                annotations: .init(readOnlyHint: false, destructiveHint: true, openWorldHint: false)
            ),
            Tool(
                name: "complete_reminder",
                description: "Mark a reminder as completed or incomplete. The save commits on a separate store, so a save that fails at commit should change nothing (#459; not measured for the rollover of a repeating reminder); a save that lands but cannot be read back answers writeStoreReadBackFailed and keeps its undo record. A repeating reminder that another app completed or changed after this server read it, so that the separate store holds another occurrence, is refused with nothing written. EventKit refusals 18, 23 and 26 left nothing behind and answer as a plain error. Read operation.status for write success; legacy is_completed is the saved object state. Recurring reminders may advance to another incomplete occurrence. next_occurrence reports confirmed or unknown; never retry completion just because the next occurrence is unknown. Annotated destructive: completing a recurring reminder advances the series irreversibly, and undo cannot restore a consumed occurrence once the identifier has rolled over. The hint is tool-wide, so clients that gate on it also prompt before reopening or completing a non-recurring reminder. After a confirmed rollover, next_occurrence.alarms_minutes_offsets lists the next occurrence's relative alarms (minutes before its due date), read after re-reading it (next_occurrence.alarms_read_back false with alarms_read_back_note when it cannot be re-read or changed in between); with any other next_occurrence.status these fields are absent. alarms_note names relative alarms that appeared on that read and were not there before the completion; one written by another app or a sync would look the same. This call sets only the completion fields, yet on iCloud the save that rolls over a repeating reminder with a location trigger leaves a 0-minute relative alarm on the next occurrence and on the completed copy; whether that alarm fires or shows in Reminders.app is not checked. The completed copy gets a new identifier and is not read.",
                inputSchema: .object([
                    "type": .string("object"),
                    "properties": .object([
                        "reminder_id": .object(["type": .string("string"), "description": .string("The reminder identifier")]),
                        "completed": .object(["type": .string("boolean"), "description": .string("true=completed, false=incomplete (omit or JSON null = true). Must be a JSON boolean; strings and numbers are rejected before any write.")])
                    ]),
                    "required": .array([.string("reminder_id")])
                ]),
                annotations: .init(readOnlyHint: false, destructiveHint: true, openWorldHint: false)
            ),
            Tool(
                name: "delete_reminder",
                description: "Delete a reminder. The deletion commits on a separate store, so a deletion that fails should leave the reminder as it was (#459; measured for a reminder update and a batch row, not for this tool).",
                inputSchema: .object([
                    "type": .string("object"),
                    "properties": .object([
                        "reminder_id": .object(["type": .string("string"), "description": .string("The reminder identifier")])
                    ]),
                    "required": .array([.string("reminder_id")])
                ]),
                annotations: .init(readOnlyHint: false, destructiveHint: true, openWorldHint: false)
            ),
            Tool(
                name: "search_reminders",
                description: "Search reminders by keyword(s) in title or notes, or filter by tag. Supports single keyword or multiple keywords with AND/OR matching. Includes has_recurrence, full public reminder_recurrence_rules (legacy alias recurrence_rules), due date precision, the start date (start, in the due shape; start_date/start_date_local) and time-based alarms (alarms: relative minutes_before, measured from the due date: positive = before the due date, negative = after; or absolute absolute_date; [] when none; location alarms stay in location_trigger). For a date-only due (due.time null), due_date / due_date_local are 00:00 of the day in the host time zone, and a start stored as 00:00 without a time zone reads as a day in start (time null). Reports item_timezone (the reminder's own time zone; null when floating), where floating means the reminder stores no time zone; timezone is the host time zone, the zone of the *_local strings, not the reminder's.",
                inputSchema: .object([
                    "type": .string("object"),
                    "properties": .object([
                        "keyword": .object(["type": .string("string"), "description": .string("Single search keyword (case-insensitive). Use this OR keywords, not both.")]),
                        "keywords": .object([
                            "type": .string("array"),
                            "items": .object(["type": .string("string")]),
                            "description": .string("Multiple search keywords (use with match_mode). Example: [\"grocery\", \"urgent\"]")
                        ]),
                        "match_mode": .object([
                            "type": .string("string"),
                            "enum": .array([.string("any"), .string("all")]),
                            "description": .string("'any' = OR (matches if ANY keyword found, default), 'all' = AND (matches only if ALL keywords found)")
                        ]),
                        "tag": .object(["type": .string("string"), "description": .string("Filter by tag (without # prefix). Example: \"grocery\"")]),
                        "calendar_name": .object(["type": .string("string"), "description": .string("Optional reminder list name to filter by")]),
                        "calendar_source": .object(["type": .string("string"), "description": .string("Calendar source (e.g., 'iCloud', 'Google'). Narrows a name that lists of different accounts share. Lists of one account that share a name can only be told apart by calendar_id.")]),
                        "calendar_id": .object(["type": .string("string"), "description": .string("Reminder list id from list_calendars (type='reminder'). Chooses one list even when several share a name and source; it must agree with calendar_name and calendar_source when those are given.")]),
                        "completed": .object(["type": .string("boolean"), "description": .string("Filter: true=completed, false=incomplete, omit or JSON null=all. Must be a JSON boolean; strings and numbers are rejected.")]),
                        "limit": .object([
                            "type": .string("integer"),
                            "description": .string("Maximum number of reminders to return")
                        ])
                    ])
                ]),
                annotations: .init(readOnlyHint: true, destructiveHint: false, openWorldHint: false)
            ),

            // New Feature Tools

            // Feature 2: Search Events (enhanced with multi-keyword support)
            Tool(
                name: "search_events",
                description: "Search events by keyword(s) in title, notes, or location. Supports single keyword or multiple keywords with AND/OR matching. Without date range, defaults to ±2 years from today. Tip: To find past events beyond 2 years, always specify start_date. The response includes searched_range so you can verify coverage. The range is searched in full, in queries of at most four years each; a range longer than 146,000 days (about 400 years) is refused with an error. With only start_date or only end_date the other side stays two years from today, so such a range can be longer than 1462 days. Over a range longer than 1462 days, a read that passes about 200,000 event occurrences (about 2,000 a year over 100 years, all calendars read together; checked after each 1460-day part, which is read whole, before keywords are matched; limit does not lift it) stops with an error and returns nothing: narrow the range or give calendar_name. Over such a range, without limit at most 500 events are returned, with default_limit. truncated: true whenever fewer events are returned than event_count, a limit's cut included; event_count is still the total. Any such cut, on any range, keeps the events closest to today, sorted by start, and says so in truncation_note. Each event reports item_timezone (the event's own time zone; null when floating, all-day events included); timezone is the event's time zone, or the host time zone when the event is floating; the *_local strings are in display_timezone when given, otherwise in timezone. Outside detail_level summary each event lists its time-based alarms as alarms, the shape list_reminders uses (relative minutes_before, measured from the start: positive = before the start, negative = after; or absolute absolute_date, with absolute_date_local in the zone of the other *_local strings; [] when none; location alarms are not listed). An occurrence reports the series' alarms unless it was edited on its own. Event search matches stored dates. The response corrects recognized all-day pairs for events without a time zone or with the process time zone. display_timezone controls rendering.",
                inputSchema: .object([
                    "type": .string("object"),
                    "properties": .object([
                        "keyword": .object(["type": .string("string"), "description": .string("Single search keyword (case-insensitive). Use this OR keywords, not both.")]),
                        "keywords": .object([
                            "type": .string("array"),
                            "items": .object(["type": .string("string")]),
                            "description": .string("Multiple search keywords (use with match_mode). Example: [\"meeting\", \"project\"]")
                        ]),
                        "match_mode": .object([
                            "type": .string("string"),
                            "enum": .array([.string("any"), .string("all")]),
                            "description": .string("'any' = OR (matches if ANY keyword found, default), 'all' = AND (matches only if ALL keywords found)")
                        ]),
                        "start_date": .object(["type": .string("string"), "description": .string("Optional start date in ISO8601 format with timezone (e.g., 2026-01-01T00:00:00+08:00)")]),
                        "end_date": .object(["type": .string("string"), "description": .string("Optional end date in ISO8601 format with timezone (e.g., 2026-12-31T23:59:59+08:00)")]),
                        "calendar_name": .object(["type": .string("string"), "description": .string("Optional calendar name to filter by")]),
                        "calendar_source": .object(["type": .string("string"), "description": .string("Calendar source (e.g., 'iCloud', 'Google'). Narrows a name that calendars of different accounts share. Calendars of one account that share a name can only be told apart by calendar_id.")]),
                        "calendar_id": .object(["type": .string("string"), "description": .string("Calendar id from list_calendars. Chooses one calendar even when several share a name and source; it must agree with calendar_name and calendar_source when those are given.")]),
                        "limit": .object([
                            "type": .string("integer"),
                            "description": .string("Maximum number of events to return, at most 10000: those closest to today, sorted by start. When omitted, all of them, except over a range longer than 1462 days: at most 500. A limit does not lift the read bound.")
                        ]),
                        "detail_level": .object([
                            "type": .string("string"),
                            "enum": .array([.string("summary"), .string("standard")]),
                            "description": .string("Response detail: 'summary' (id, title, start_date, start_date_local, end_date, end_date_local, timezone, item_timezone, is_all_day, calendar — plus location when set) or 'standard' (all fields, default). Use 'summary' to reduce token usage; pass an explicit 'fields' array for finer-grained selection.")
                        ]),
                        "display_timezone": .object([
                            "type": .string("string"),
                            "description": .string("IANA timezone (e.g., 'America/Los_Angeles') for *_local fields. If omitted, each event uses its own timezone.")
                        ]),
                        "fields": .object([
                            "type": .string("array"),
                            "items": .object(["type": .string("string")]),
                            "description": .string("Field names to include per event (e.g., ['title', 'start_date_local', 'calendar']). Overrides detail_level. 'id' always included. Available: title, start_date, start_date_local, end_date, end_date_local, timezone, item_timezone, is_all_day, calendar, location, notes, url, is_recurring, recurrence_rules, event_recurrence_rules, structured_location, attendees, organizer, alarms, availability, travel_time_minutes")
                        ])
                    ])
                ]),
                annotations: .init(readOnlyHint: true, destructiveHint: false, openWorldHint: false)
            ),

            // Feature 3: Quick Time Range
            Tool(
                name: "list_events_quick",
                description: "List events with quick time range shortcuts. Supports international week definitions. Each event reports item_timezone (the event's own time zone; null when floating, all-day events included); timezone is the event's time zone, or the host time zone when the event is floating; the *_local strings are in display_timezone when given, otherwise in timezone. Outside detail_level summary each event lists its time-based alarms as alarms, the shape list_reminders uses (relative minutes_before, measured from the start: positive = before the start, negative = after; or absolute absolute_date, with absolute_date_local in the zone of the other *_local strings; [] when none; location alarms are not listed). An occurrence reports the series' alarms unless it was edited on its own. Quick ranges use stored dates for membership. The server corrects recognized pairs for floating all-day events and all-day events in the process time zone. display_timezone controls rendering.",
                inputSchema: .object([
                    "type": .string("object"),
                    "properties": .object([
                        "range": .object([
                            "type": .string("string"),
                            "enum": .array([
                                .string("today"), .string("tomorrow"),
                                .string("this_week"), .string("next_week"),
                                .string("this_month"), .string("next_7_days"), .string("next_30_days")
                            ]),
                            "description": .string("Quick time range shortcut")
                        ]),
                        "week_starts_on": .object([
                            "type": .string("string"),
                            "enum": .array([
                                .string("system"), .string("monday"), .string("sunday"), .string("saturday")
                            ]),
                            "description": .string("First day of week for this_week/next_week calculations. 'system' uses locale settings (default), 'monday' for ISO 8601/Europe/Asia, 'sunday' for US/Japan, 'saturday' for Middle East.")
                        ]),
                        "calendar_name": .object(["type": .string("string"), "description": .string("Optional calendar name to filter by")]),
                        "calendar_source": .object(["type": .string("string"), "description": .string("Calendar source (e.g., 'iCloud', 'Google'). Narrows a name that calendars of different accounts share. Calendars of one account that share a name can only be told apart by calendar_id.")]),
                        "calendar_id": .object(["type": .string("string"), "description": .string("Calendar id from list_calendars. Chooses one calendar even when several share a name and source; it must agree with calendar_name and calendar_source when those are given.")]),
                        "limit": .object([
                            "type": .string("integer"),
                            "description": .string("Maximum number of events to return")
                        ]),
                        "detail_level": .object([
                            "type": .string("string"),
                            "enum": .array([.string("summary"), .string("standard")]),
                            "description": .string("Response detail: 'summary' (id, title, start_date, start_date_local, end_date, end_date_local, timezone, item_timezone, is_all_day, calendar — plus location when set) or 'standard' (all fields, default). Use 'summary' to reduce token usage; pass an explicit 'fields' array for finer-grained selection.")
                        ]),
                        "display_timezone": .object([
                            "type": .string("string"),
                            "description": .string("IANA timezone (e.g., 'America/Los_Angeles') for *_local fields. If omitted, each event uses its own timezone.")
                        ]),
                        "fields": .object([
                            "type": .string("array"),
                            "items": .object(["type": .string("string")]),
                            "description": .string("Field names to include per event (e.g., ['title', 'start_date_local', 'calendar']). Overrides detail_level. 'id' always included. Available: title, start_date, start_date_local, end_date, end_date_local, timezone, item_timezone, is_all_day, calendar, location, notes, url, is_recurring, recurrence_rules, event_recurrence_rules, structured_location, attendees, organizer, alarms, availability, travel_time_minutes")
                        ])
                    ]),
                    "required": .array([.string("range")])
                ]),
                annotations: .init(readOnlyHint: true, destructiveHint: false, openWorldHint: false)
            ),

            // Feature 4: Batch Create Events
            Tool(
                name: "create_events_batch",
                description: "PREFERRED: Create multiple events in a single call. Use this instead of calling create_event multiple times - it's faster and more reliable. Returns detailed results for each event. Also returns similar_events hints: existing events with similar titles in the calendar each written row went to, searched once per title and calendar; no other calendar is read and a failed row gets no hint (#590). A search that fails is listed in similar_events_errors, one {title, calendar, calendar_id, error} entry per failed title and calendar: calendar is the name of the calendar searched and calendar_id its identifier (#591). Each all-day item's date-only endpoints can use the first instant of a day whose midnight the server process time zone skips. Similar-event hints show stored dates.",
                inputSchema: .object([
                    "type": .string("object"),
                    "properties": .object([
                        "events": .object([
                            "type": .string("array"),
                            "description": .string("Array of event objects to create"),
                            "items": .object([
                                "type": .string("object"),
                                "properties": .object([
                                    "title": .object(["type": .string("string")]),
                                    "start_time": .object(["type": .string("string"), "description": .string("For an all-day event (all_day true) only the day counts, read in this Mac's time zone: send a date without an offset (a value with another offset is converted to this Mac's zone first, which can move it to another day; when it does, the result carries a warnings entry naming the field, its day in the written offset (written_day) and the day in this Mac's zone the request's dates are written with (host_day; a skipped duplicate writes nothing)).")]),
                                    "end_time": .object(["type": .string("string"), "description": .string("For an all-day event (all_day true) only the days count, read in this Mac's time zone: start_time names the first day; end_time is the day after the last day (exclusive, e.g. a one-night stay on 11-10 ends 11-11), the first day itself for a one-day event, or the last day at 23:59:59 as list_events returns it. Send all-day dates without an offset: a value with another offset is converted to this Mac's zone first, which can move it to another day. When it does, the event still uses this Mac's day and the result carries a warnings entry naming the field, its day in the written offset (written_day) and the day in this Mac's zone the request's dates are written with (host_day; a skipped duplicate writes nothing).")]),
                                    "notes": .object(["type": .string("string")]),
                                    "location": .object(["type": .string("string")]),
                                    "calendar_name": .object(["type": .string("string"), "description": .string("Target calendar name (required unless calendar_id is given)")]),
                                    "calendar_source": .object(["type": .string("string"), "description": .string("Calendar source (e.g., 'iCloud', 'Google'). Narrows a name that calendars of different accounts share. Calendars of one account that share a name can only be told apart by calendar_id.")]),
                                    "calendar_id": .object(["type": .string("string"), "description": .string("Calendar id from list_calendars. Chooses one calendar even when several share a name and source; it must agree with calendar_name and calendar_source when those are given.")]),
                                    "all_day": .object(["type": .string("boolean"), "description": .string("Whether this is an all-day event. Its dates are whole days, read in this Mac's time zone: see start_time and end_time. Must be a JSON boolean; strings and numbers are rejected. Omit or JSON null = default.")]),
                                    "recurrence": .object([
                                        "type": .string("object"),
                                        "description": .string("Recurrence rule. Any other key than these fails this item, so a misspelled bound cannot leave the series open-ended."),
                                        "properties": .object([
                                            "frequency": .object(["type": .string("string"), "enum": .array([.string("daily"), .string("weekly"), .string("monthly"), .string("yearly")])]),
                                            "interval": .object(["type": .string("integer"), "description": .string("Repeat every N units (default 1; an integer from 1 to 1000)")]),
                                            "end_date": .object(["type": .string("string"), "description": .string("When to stop recurring. A date with a time is the instant given; a date only (YYYY-MM-DD) includes that day: it is stored as the day's last second, 23:59:59, in the item's timezone (else this Mac's), so that day's occurrence is kept (#584). Giving occurrence_count too fails this item.")]),
                                            "occurrence_count": .object(["type": .string("integer"), "description": .string("Maximum number of occurrences, an integer from 1 to 10000. Giving end_date too fails this item. A yearly rule with days_of_week repeats in the start's month. With interval 1 and no days_of_month the rule refuses occurrence_count: use frequency monthly with interval 12 or end_date for those days, or yearly without days_of_week for once a year.")]),
                                            "days_of_week": .object(["type": .string("array"), "items": .object(["type": .string("integer")]), "description": .string("Days to repeat (1=Sunday, 2=Monday, ..., 7=Saturday); the start has to fall on one of them")]),
                                            "days_of_month": .object(["type": .string("array"), "items": .object(["type": .string("integer")]), "description": .string("Days of month to repeat (1-31), for monthly and yearly rules; refused on daily and weekly rules, which do not use them; the start has to fall on one of them")]),
                                            "excluded_occurrence_dates": .object(["type": .string("array"), "items": .object(["type": .string("string")]), "description": .string("Occurrence dates to exclude at creation (max 100, occurrence_date grammar, best-effort all-or-nothing via compensating delete; first occurrence not excludable). Each date is the day the occurrence starts on: an occurrence that runs past midnight is removed by the day it starts, and a date it only runs into removes the occurrence starting on that day instead, or, when none starts on it, the create is rolled back with the no-occurrence error. On a retry that matches an existing series, an occurrence edited on its own that starts on an excluded date is a conflict, as an occurrence still there is (#534): it is recognised by its identifier, the series' identifier followed by /RID= (as on iCloud). One that was moved off that date, or whose identifier has another shape, is not detected, and the retry answers skipped. When the series' first occurrence was edited on its own in place, keeping its title and start, the retry is checked against the series named before /RID=, and its skipped answer and conflicts give the series' identifier (#544). Any other match that is an occurrence edited on its own, or one whose series does not read as a recurring series with that title, is not checked: the call fails without checking the dates and writes nothing. When the series' first occurrence was retitled on its own in place (same start and kind) and the series reads with the requested title and first slot, a recurring retry over it fails without creating anything (#578). When it was moved on its own off the requested start, a recurring retry fails without creating anything only when an occurrence at the second slot of the request's own rule names a series in the request's calendar, read with the requested title and kind, whose first-slot proof puts its first slot at the requested start (#585, not measured on a device); otherwise a second series is created.")])
                                        ]),
                                        "required": .array([.string("frequency")])
                                    ]),
                                    "timezone": .object(["type": .string("string"), "description": .string("IANA timezone identifier (e.g., 'Europe/Berlin')")]),
                                    "travel_time_minutes": .object(["type": .string("integer"), "description": .string("As create_event's travel_time_minutes: minutes from 0 to 1440, through an undocumented EventKit key; where it is missing the item fails with TRAVEL_TIME_UNSUPPORTED (#628).")]),
                                    "availability": .object(["type": .string("string"), "enum": .array(EventAvailabilityInput.names.map { .string($0) }), "description": .string("As create_event's availability: busy, free, tentative or unavailable, written only where the calendar supports it; an item that passes a value gets availability and availability_note as create_event's, availability left out when none is read and when a skipped item answers with the series' identifier in place of the matched occurrence's (#544, #578) (#657).")]),
                                    "structured_location": .object([
                                        "type": .string("object"),
                                        "description": .string("Structured location with coordinates, checked as create_event's: latitude from -90 to 90 and longitude from -180 to 180, both or neither; radius in meters, greater than 0. A value outside these fails this item"),
                                        "properties": .object([
                                            "title": .object(["type": .string("string")]),
                                            "latitude": .object(["type": .string("number")]),
                                            "longitude": .object(["type": .string("number")]),
                                            "radius": .object(["type": .string("number")])
                                        ]),
                                        "required": .array([.string("title")])
                                    ])
                                ]),
                                "required": .array([.string("title"), .string("start_time"), .string("end_time")])
                            ])
                        ])
                    ]),
                    "required": .array([.string("events")])
                ]),
                annotations: .init(readOnlyHint: false, destructiveHint: false, openWorldHint: false)
            ),

            // Feature 5: Conflict Check
            Tool(
                name: "check_conflicts",
                description: "Check for overlapping events in a time range. The range is searched in full, in queries of at most four years each; a range longer than 146,000 days (about 400 years) is refused with an error. Over a range longer than 1462 days, a read that passes about 200,000 event occurrences (about 2,000 a year over 100 years, all calendars read together; checked after each 1460-day part, which is read whole) stops with an error and returns nothing: narrow the range, or give calendar_name, and other calendars are then not checked. Each event reports item_timezone (the event's own time zone; null when floating, all-day events included); timezone is the event's time zone, or the host time zone when the event is floating, the zone of the *_local strings. Each event lists its time-based alarms as alarms, the shape list_reminders uses (relative minutes_before, measured from the start: positive = before the start, negative = after; or absolute absolute_date, with absolute_date_local in the zone of the other *_local strings; [] when none; location alarms are not listed). An occurrence reports the series' alarms unless it was edited on its own. Conflict checks use stored dates for overlap. The reply corrects recognized all-day pairs only for floating events and events with the process time zone.",
                inputSchema: .object([
                    "type": .string("object"),
                    "properties": .object([
                        "start_time": .object(["type": .string("string"), "description": .string("Start time to check in ISO8601 format with timezone (e.g., 2026-01-30T14:00:00+08:00)")]),
                        "end_time": .object(["type": .string("string"), "description": .string("End time to check in ISO8601 format with timezone (e.g., 2026-01-30T15:00:00+08:00)")]),
                        "calendar_name": .object(["type": .string("string"), "description": .string("Optional calendar name to filter by")]),
                        "calendar_source": .object(["type": .string("string"), "description": .string("Calendar source (e.g., 'iCloud', 'Google'). Narrows a name that calendars of different accounts share. Calendars of one account that share a name can only be told apart by calendar_id.")]),
                        "calendar_id": .object(["type": .string("string"), "description": .string("Calendar id from list_calendars. Chooses one calendar even when several share a name and source; it must agree with calendar_name and calendar_source when those are given.")]),
                        "exclude_event_id": .object(["type": .string("string"), "description": .string("Optional event ID to exclude from check (useful for updates)")])
                    ]),
                    "required": .array([.string("start_time"), .string("end_time")])
                ]),
                annotations: .init(readOnlyHint: true, destructiveHint: false, openWorldHint: false)
            ),

            // Feature 6: Copy Event
            Tool(
                name: "copy_event",
                description: "Copy an event to another calendar. The copy is a new event with a new identifier; recurrence, attendees and the event's own structured location (its coordinates) are not copied. Availability (busy, free, tentative, unavailable) is copied when the target calendar supports the value; otherwise the copy gets the calendar's default. The result lists not_carried_over (structured_location, availability, travel_time) when the copy did not keep them. Alarms are copied with their date or offset (when the event is a recurring series whose first occurrence was deleted, the copy is of its first remaining occurrence, and an alarm with an absolute date is put at that occurrence's start instead), location (coordinates and radius), email address and sound; a procedure alarm (one that opens a file or runs a script) becomes a plain alarm at the same time. On a calendar hosted by Google, measured (#317): within about a minute of the save an absolute alarm reads back as a relative alarm at the same time, and a copied location alarm becomes a plain alarm at the event's start, which the response cannot see; relative alarms are kept. Google never listed an email alarm, nor the location alarm of an event that was not copied, though this Mac still reads both, and reading back shows only this Mac's view. Both also held for an event this server did not write. Other non-iCloud accounts, and delete_original true, were not measured. If saving the copy fails while it carries location, email or sound alarms, which some calendars refuse, the error gives the failure code and names those alarm kinds (location_alarms, email_alarms, alarm_sounds) as a possible cause; the original is not removed. With delete_original true the event is moved instead, the same way as move_events_batch (in place first; new_id equals event_id unless id_changed is true; the result reports method, and not_carried_over when a fallback copy did not keep structured_location, availability or travel_time (availability is kept when the target calendar supports the value): only those keys are listed there, since a move that would drop recurrence or attendees is refused and a procedure alarm turned plain is not reported; a move to the event's own calendar writes nothing and reports action unchanged); recurring events are refused here, use move_events_batch with span and occurrence_dates. When a move falls back to copy and delete, undo restores the deleted original and then removes the copy; a copy changed since the move, given attendees, not found, recorded without an identifier, or not checkable is not removed, nor when its removal fails, and the answer says so. If deletion fails after a fallback copy, inspect the target calendar before retrying. Without delete_original, the undo of a copy deletes the copy, and is refused (its entry kept) when the copy was changed since. Copy refuses recognized skipped-midnight all-day pairs that can widen the event (#568).",
                inputSchema: .object([
                    "type": .string("object"),
                    "properties": .object([
                        "event_id": .object(["type": .string("string"), "description": .string("The event identifier to copy")]),
                        "target_calendar": .object(["type": .string("string"), "description": .string("Target calendar name to copy to (required unless target_calendar_id is given)")]),
                        "target_calendar_source": .object(["type": .string("string"), "description": .string("Target calendar source (e.g., 'iCloud', 'Google'). Narrows a name that calendars of different accounts share. Calendars of one account that share a name can only be told apart by target_calendar_id.")]),
                        "target_calendar_id": .object(["type": .string("string"), "description": .string("Target calendar id from list_calendars; required unless target_calendar is given. Chooses one calendar even when several share a name and source; it must agree with target_calendar and target_calendar_source when those are given.")]),
                        "delete_original": .object(["type": .string("boolean"), "description": .string("If true, delete the original event after copying (effectively a move) Must be a JSON boolean; strings and numbers are rejected. Omit or JSON null = default.")])
                    ]),
                    "required": .array([.string("event_id")])
                ]),
                annotations: .init(readOnlyHint: false, destructiveHint: true, openWorldHint: false)
            ),

            // Feature 7: Move Events Batch
            Tool(
                name: "move_events_batch",
                description: "PREFERRED: Move multiple events to another calendar in a single call. Each event is moved in place (calendar reassigned), which keeps recurrence, attendees and every other field; the identifier stayed the same within an iCloud account, changed within a Google account, and changes across accounts, so read each result's id_changed and new_event_id. If an in-place move fails, the event is copied and the original removed, unless it has recurrence or attendees, in which case it is refused with a reason. For a recurring event, span 'this' (default) moves only the occurrence named in occurrence_dates, split out of the series; span 'all' moves the whole series (an occurrence date with span 'all' is refused). A series' identifier with an occurrence date reaches only an occurrence that is still addressed by the series' identifier (on iCloud and, through EventKit, Google, one that was not edited on its own), and one that starts on that day is resolved as before. When none does and an occurrence of the series that was edited on its own starts on that day, that row is refused, nothing is moved, and its error gives that occurrence's identifier (#532: only an occurrence whose identifier is the series' identifier followed by /RID= is found, the shape read on iCloud and, through EventKit, on Google; its identifier is given only when /RID= is followed by digits alone and it passes the echo check on characters and length, and otherwise the text points to list_events), to pass in event_ids with the day it starts, read in that occurrence's own time zone, as its occurrence_dates entry. In a timed series with no time zone, that move was not measured for an occurrence whose /RID= reads two ways (#666). An occurrence edited on its own and moved to another day is not selected through the series' identifier and the day it was moved off: the row answers for what starts on that day (another occurrence of the series, the refusal above for an edited one, or that no occurrence falls on occurrence_date when nothing does), and list_events shows the moved occurrence under its own identifier. A whole series moved to a calendar of another account is refused, with nothing written, while one of its occurrences was deleted on its own or that cannot be ruled out, which includes every open-ended series (#503: the move is a create plus a delete, not measured). An event already in the target calendar is reported unchanged and nothing is written. Each result reports method (in_place / copied / split / unchanged), id_changed and any not_carried_over fields. not_carried_over lists only recurrence (a split occurrence becomes a one-off), absolute_alarms (a split occurrence's absolute-date alarms become alarms at its start), structured_location, availability (a copy keeps availability when the target calendar supports the value) and travel_time; a procedure alarm turned plain is not listed. If saving a copy fails while it carries location, email or sound alarms, which some calendars refuse, that event's error gives the failure code and names those alarm kinds as a possible cause; the original is not removed. Undo of an in-place move moves the event back; undo of a split or a fallback copy restores the original first and then removes the copy only when it is unchanged; a copy changed since the move, given attendees, not found, recorded without an identifier, or not checkable is not removed, nor when its removal fails; when the split occurrence's series, or one an undo recreated from it, already holds that occurrence's original slot in the original calendar (matched by the series' identifiers and the original slot, not by title; an occurrence of the series moved off its slot within a year still holds it), nothing is recreated and the copy is not looked up or removed, and if the occurrence had been edited on its own, the copy is the only version with that edit and the answer says to keep it if the edit should stay; the answer says which. When that occurrence had been edited on its own and no occurrence that follows the series' rule starts where it started, the undo cannot tell whether it is back (#660): it is refused instead, nothing is written, the copy is not looked up, and the entry is kept; the answer names the start and the original slot. A split or fallback copy refuses recognized skipped-midnight all-day pairs that can widen the event (#568).",
                inputSchema: .object([
                    "type": .string("object"),
                    "properties": .object([
                        "event_ids": .object([
                            "type": .string("array"),
                            "items": .object(["type": .string("string")]),
                            "description": .string("Array of event IDs to move")
                        ]),
                        "target_calendar": .object(["type": .string("string"), "description": .string("Target calendar name to move events to (required unless target_calendar_id is given)")]),
                        "target_calendar_source": .object(["type": .string("string"), "description": .string("Target calendar source (e.g., 'iCloud', 'Google'). Narrows a name that calendars of different accounts share. Calendars of one account that share a name can only be told apart by target_calendar_id.")]),
                        "target_calendar_id": .object(["type": .string("string"), "description": .string("Target calendar id from list_calendars; required unless target_calendar is given. Chooses one calendar even when several share a name and source; it must agree with target_calendar and target_calendar_source when those are given.")]),
                        "span": .object([
                            "type": .string("string"),
                            "enum": .array([.string("this"), .string("all")]),
                            "description": .string("For recurring events: 'this' (default) moves one occurrence (requires occurrence_dates); 'all' moves the whole series in place.")
                        ]),
                        "occurrence_dates": .object([
                            "type": .string("array"),
                            "items": .object(["type": .array([.string("string"), .string("null")])]),
                            "description": .string("Index-aligned with event_ids: the date of the occurrence to move for each recurring event with span 'this' (e.g., '2026-10-21' or '2026-10-21T10:00:00+08:00'): the day the occurrence starts on, in the event's time zone; null for the others. An occurrence that runs past midnight is found by the day it starts on; a date or time on the following day, even a time inside that occurrence, selects the occurrence starting on that following day, if any. Must have the same length as event_ids when given. A value that cannot be read fails the call; a value whose event lookup failed fails that row only.")
                        ])
                    ]),
                    "required": .array([.string("event_ids")])
                ]),
                annotations: .init(readOnlyHint: false, destructiveHint: true, openWorldHint: false)
            ),

            // Feature 8: Delete Events Batch
            Tool(
                name: "delete_events_batch",
                description: "Delete multiple events. Two modes: (1) by event_ids - delete specific events, (2) by calendar + date range - delete all events matching criteria; with only before_date or only after_date the open side is searched 100 years out, and the response reports searched_from and searched_to; over a range wider than 1462 days, which every one-sided range is, more than 2000 deletions are refused, dry run included, and nothing is deleted, and the read itself stops with an error, nothing deleted, once it passes about 200,000 event occurrences (about 2,000 a year over 100 years, checked after each 1460-day part, which is read whole): give both after_date and before_date, at most 1460 days apart; span all and span future count each series once (an occurrence edited on its own that has its own id counts once more, unless with span all its listed series' row takes it), and the dry run reports the count as deletions. Over such a range the dry-run preview lists at most 2000 events (preview_truncated). Span all deletes each listed series whole, and span future each listed series from the slot of its earliest listed occurrence to its end (an occurrence edited on its own is removed from its original slot, which can be before searched_from; in a timed series with no time zone, where that occurrence is the earliest listed one, delete_event's same delete was measured to leave it, #549, and this row is not refused there, #647), both including occurrences outside searched_from / searched_to. By event_ids, span all through the identifier of an occurrence edited on its own would delete that occurrence only, so while another occurrence the call does not name remains that row is refused, in the dry run too, and the other rows go on (#416); when the series can be listed, the row says which id and span delete it. With span all, a row with the series' own identifier, when its first occurrence was edited on its own and still starts at its original time, or was deleted with the first occurrence left edited on its own, and that occurrence starts no later than the next occurrence's slot or another occurrence's shown start, deletes the series from that occurrence with span 'future', as delete_event does (#436). That delete cannot be undone: the dry-run row gives occurrence_id and an undo_note; the real call lists it under through_first_occurrence with an undo_note and leaves it out of the call's undo, which restores the other rows, or, when no other row was deleted, is refused and dropped as delete_event's is. When that occurrence reports recurrence rules of its own (not measured), the row is refused; it is refused too, in the dry run as well, where delete_event refuses span 'future' through that occurrence's identifier (one edited to start after another occurrence, or, #549, a timed one with no time zone of its own whose /RID= reads as two different times on this Mac). By date range, with span all, an occurrence edited on its own is refused the same way, in the dry run too, while another occurrence of its series is not listed (#427). When the series' own identifier is listed too and its row deletes on its own, an occurrence whose id has a /RID= part is left to that row, which deletes the series with it; otherwise the occurrence's row runs first, as by event_ids. By date range too, a series' row goes through its first occurrence as by event_ids, and the dry run marks it with occurrence_id and undo_note. With span future the response counts as already_removed the listed occurrences an earlier one removed with its series. By event_ids with span this or future the rows run in the given order, and the dry run runs them the same way, with one exception, described below (#452): an id repeated after a row that deleted it, or after a row the earlier delete took, fails with 'Event not found: an earlier row of this call deleted it'. With span future the id of an occurrence edited on its own (it ends in /RID=...) deletes that occurrence and the later occurrences of its series (in a timed series with no time zone, delete_event's same delete was measured to leave that occurrence, #549; this row is not refused there, #647); its dry-run row says so with also_deletes_later_occurrences and an undo_note, and the real call lists it under following_occurrences_deleted with an undo_note, because such a delete makes the call's undo refuse and drop its record, restoring none of its rows (both marks read /RID= in the id, an iCloud form, #416). Every row is looked up first. The exception: a later occurrence's own id of that series that resolves and that the earlier delete reaches is shown in the dry run as covered_by_earlier_row, with its dates, and counted in covered_by_earlier_rows, not in already_removed, because the dry run cannot see that delete; the real call counts it in already_removed when its lookup no longer finds it (taken as removed with the series), or deletes it as a row of its own (succeeded, and listed under following_occurrences_deleted too, which its dry-run row does not show) when the store kept it. So, when no row of the real call fails for another reason (a lookup that raises is one), the dry run's rows without an error equal the real call's succeeded plus already_removed, and covered_by_earlier_rows equals already_removed plus those kept rows; this was checked for occurrences edited in place, not for a deleting occurrence moved before a later row's shown start. A /RID= slot before 2001 (a negative number) is not read, so such a delete covers no later row. An occurrence id that never resolved, or that resolves to an event with rules, fails in both. The series' own id after such a delete from its first occurrence fails in both: the dry run refuses it (as it does a bare recurring id, which needs an occurrence date) and the real call no longer finds it. Use dry_run=true (default) to preview before deleting. Preview event rows give event_id, dates and any applicable refusal, route or undo fields. Use list_events for titles and full event details. Undo restores the batch's events, each as delete_event's undo would: a deleted occurrence of a recurring event comes back as a one-off event, and a series removed whole (span 'future' from its first occurrence, or span 'all') is recreated from its rules with its exceptions inside the checked window (at most four years, around the time of the delete; for a count, also the four years from its first occurrence) restored (an occurrence deleted on its own earlier stays deleted, one edited on its own comes back as a separate one-off event), and exceptions outside that window, a first occurrence edited or deleted on its own, a series that could not be listed and a record that does not match the recreated series (#539: the record of an occurrence edited while its timed series had no time zone, read as an instant, is usually no slot of the recreated series on a Mac not at offset 0, as delete_event says), come back from the rules alone (a record that holds a plain and an edited occurrence at the series' first slot is restored or refused as delete_event's undo says, #560; a refused member refuses the whole batch before any calendar is read or any of its events restored, restore_available does not apply, and the entry is kept), while an edited occurrence moved more than a year outside the window is not restored and its slot counts as deleted, which the undo text says (if restoring the exceptions and deleting the recreated series again both fail, that member is dropped from the batch); undoing the earlier delete of an occurrence whose slot the restored series already holds (matched by the series' identifiers and the occurrence's original slot, not by title) writes nothing and says so, except (#660) where that occurrence had been edited on its own and no occurrence that follows the series' rule starts where it started (also where the series was never deleted and still holds that slot): the check cannot tell whether it is back, so that member's undo is refused, writing nothing; the members undone before it stay undone, and the entry keeps the members not yet undone, this one included; discard_id gives up that entry with every member it still holds. An occurrence's member is decided by the same rule when its turn comes, after its series' member was undone when the batch has one: written back when its recorded slot is not held then; refused as above when that slot is held and both conditions hold; the held answer as before when that slot is held and an occurrence that follows the rule starts at its start. For example, with no series move the series' record normally has that occurrence's slot as deleted on its own (rows of identifiers with /RID= run before the series' row), so it is written back; after a whole-series move the record may name a stale slot that the recreated series holds, and it is refused although its real slot stayed deleted. A batch holding a span 'future' delete that delete_event's undo would refuse is refused before any of its events is restored, and its history entry is discarded. The undo is also refused before any of its events is restored, and its history entry kept whole, when the calendar of any of its events is missing or read-only; giving up that undo with discard_id drops every event of the batch. If a restore still fails part-way, the entry keeps only the events not yet restored. A whole-series delete can add a forecast to rules_alone_on_undo with event_id and undo_note, under the same eligibility conditions as delete_event (#539), including the note on an edited occurrence recorded at the series' first slot (#560), which a real delete gives through a stand-in too; when a row's undo would be refused, the call's undo is refused whole, so no row gives a forecast and the call's own undo_note says so (#560), real and dry run, and the rows of rules_alone_on_undo (named for #539) then hold none of this and a dry run gives only for a row whose preview capture ran, never through a stand-in (the README lists what that capture needs). A recorded delete of an occurrence and the following ones suppresses all forecasts for the call because undo refuses that batch before restoring any row. In a span all dry run an eligible series row can show undo_note. By date range, a returned row shows the note when its listed ID is the series ID, or when its listed /RID= ID inherits the series row's answer. The dry run skips the forecast after an earlier successful row of the same series, after an earlier successful row whose series it cannot identify (including a deletion through the first edited occurrence), or when the forecast would exceed 16 additional store listings per call. The count forecast (#539) is computed from the recurrence rule; the #560 note is decided from the record as the undo decides it, and the rule's projection only decides whether a dry run's preview capture runs. The store may list different slots at undo. A later delete can use a differently placed capture window. A span future dry run gives no forecast. A delete without the note can still come back from its rules alone. Dry-run rows correct recognized all-day pairs for events with no time zone or with the process time zone. Selection and deletion use the stored dates. The corrected dates in a row can fall outside the searched range.",
                inputSchema: .object([
                    "type": .string("object"),
                    "properties": .object([
                        "event_ids": .object([
                            "type": .string("array"),
                            "items": .object(["type": .string("string")]),
                            "description": .string("Mode 1: Array of event identifiers to delete")
                        ]),
                        "calendar_name": .object([
                            "type": .string("string"),
                            "description": .string("Mode 2: Calendar name to delete events from (use with before_date/after_date); required in this mode unless calendar_id is given")
                        ]),
                        "calendar_source": .object([
                            "type": .string("string"),
                            "description": .string("Calendar source (e.g., 'iCloud', 'Google'). Narrows a name that calendars of different accounts share. Calendars of one account that share a name can only be told apart by calendar_id.")
                        ]),
                        "calendar_id": .object([
                            "type": .string("string"),
                            "description": .string("Mode 2: Calendar id from list_calendars; required in this mode unless calendar_name is given. Chooses one calendar even when several share a name and source; it must agree with calendar_name and calendar_source when those are given.")
                        ]),
                        "before_date": .object([
                            "type": .string("string"),
                            "description": .string("Mode 2: Delete events before this date (supports flexible formats)")
                        ]),
                        "after_date": .object([
                            "type": .string("string"),
                            "description": .string("Mode 2: Delete events after this date (supports flexible formats)")
                        ]),
                        "dry_run": .object([
                            "type": .string("boolean"),
                            "description": .string("Preview deletion without actually deleting (default: true). Set to false to execute deletion. Must be a JSON boolean; strings and numbers are rejected. Omit or JSON null = default.")
                        ]),
                        "span": .object([
                            "type": .string("string"),
                            "enum": .array([.string("this"), .string("future"), .string("all")]),
                            "description": .string("For recurring events: 'this' (default) deletes only this occurrence, 'future' deletes this and all future occurrences, 'all' deletes the entire recurring series")
                        ])
                    ])
                ]),
                annotations: .init(readOnlyHint: false, destructiveHint: true, openWorldHint: false)
            ),

            // Feature 9: Find Duplicate Events
            Tool(
                name: "find_duplicate_events",
                description: "Find duplicate events across calendars. Useful before merging calendars to avoid duplicates. Matches by title (case-insensitive) and time (with configurable tolerance). Only events in different calendars are compared. A name that matches no calendar, or fewer than two calendars, is refused and nothing is returned; calendars_checked lists the calendars read, with the account where two share a title. Each side of a pair gives calendar and calendar_source. The range is searched in full, in queries of at most four years each; a range longer than 146,000 days (about 400 years) is refused with an error. Over a range longer than 1462 days, a read that passes about 200,000 event occurrences (about 2,000 a year over 100 years, all calendars read together; checked after each 1460-day part, which is read whole) stops with an error and returns nothing: narrow the range; naming fewer calendars in calendar_names, at least two, also reads less. Over such a range the search also stops with an error, returning nothing, once it passes 2,000,000 comparisons (a large tolerance_minutes over two calendars of one repeating event); narrow the range or the tolerance. Duplicate matching and response dates use the stored event dates.",
                inputSchema: .object([
                    "type": .string("object"),
                    "properties": .object([
                        "calendar_names": .object([
                            "type": .string("array"),
                            "items": .object(["type": .string("string")]),
                            "description": .string("Calendar names to compare, matched as the other tools match them: the exact title, or ignoring case when no title matches exactly. A name two accounts share reads both; this tool has no calendar_source. Give titles from list_calendars, not a label from calendars_checked. If empty or omitted, compares ALL calendars, which must be at least two.")
                        ]),
                        "start_date": .object([
                            "type": .string("string"),
                            "description": .string("Start date in ISO8601 format with timezone (e.g., 2026-01-01T00:00:00+08:00)")
                        ]),
                        "end_date": .object([
                            "type": .string("string"),
                            "description": .string("End date in ISO8601 format with timezone (e.g., 2026-12-31T23:59:59+08:00)")
                        ]),
                        "tolerance_minutes": .object([
                            "type": .string("integer"),
                            "description": .string("Time tolerance in minutes for matching (default: 5). Events within this time difference are considered duplicates.")
                        ])
                    ]),
                    "required": .array([.string("start_date"), .string("end_date")])
                ]),
                annotations: .init(readOnlyHint: true, destructiveHint: false, openWorldHint: false)
            ),

            // Reminder Batch Operations
            Tool(
                name: "create_reminders_batch",
                description: "PREFERRED: Create multiple reminders in a single call. Use this instead of calling create_reminder multiple times - it's faster and more reliable. Returns detailed results for each reminder; a result may carry store_differs and note, as create_reminder does, and creating that reminder again with the same parameters may make a second copy. A due_date given as a bare date (YYYY-MM-DD) makes a date-only reminder, as in create_reminder. A created row with a due date, bare or timed, carries date_sync, as create_reminder's result does.",
                inputSchema: .object([
                    "type": .string("object"),
                    "properties": .object([
                        "reminders": .object([
                            "type": .string("array"),
                            "description": .string("Array of reminder objects to create. A key that is not one of a row's properties fails that row and nothing is written for it; recurrence and location_trigger are not accepted here, use create_reminder for those."),
                            "items": .object([
                                "type": .string("object"),
                                "properties": .object([
                                    "title": .object(["type": .string("string")]),
                                    "notes": .object(["type": .string("string")]),
                                    "due_date": .object(["type": .string("string"), "description": .string("Due date: a bare date (2026-01-30) for a date-only reminder, or ISO8601 with timezone for a time")]),
                                    "priority": .object(["type": .string("integer"), "description": .string("Priority: 0=none, 1=high, 5=medium, 9=low; an integer from 0 to 9, anything else is refused, not clamped. Omit or JSON null = 0")]),
                                    "calendar_name": .object(["type": .string("string"), "description": .string("Target reminder list name (required unless calendar_id is given)")]),
                                    "calendar_source": .object(["type": .string("string"), "description": .string("Calendar source (e.g., 'iCloud', 'Google'). Narrows a name that lists of different accounts share.")]),
                                    "calendar_id": .object(["type": .string("string"), "description": .string("Reminder list id from list_calendars (type='reminder'); required unless calendar_name is given. Chooses one list even when several share a name and source; it must agree with calendar_name and calendar_source when those are given.")]),
                                    "tags": .object([
                                        "type": .string("array"),
                                        "items": .object(["type": .string("string")]),
                                        "description": .string("Tags (stored as #hashtags)")
                                    ]),
                                    "alarms_minutes_offsets": .object([
                                        "type": .string("array"),
                                        "items": .object(["type": .string("integer")]),
                                        "description": .string("Relative alarms for this reminder, as create_reminder: minutes before the due date (integers from -525600 to 525600, one year), only the relative alarms, refused without a timed due date (date-only included) for that row; alarms_read_back as create_reminder. \(ReminderRelativeAlarms.alarmNoteCondition) \(ReminderRelativeAlarms.alarmDisplayNote)")
                                    ])
                                ]),
                                "required": .array([.string("title")])
                            ])
                        ])
                    ]),
                    "required": .array([.string("reminders")])
                ]),
                annotations: .init(readOnlyHint: false, destructiveHint: false, openWorldHint: false)
            ),
            Tool(
                name: "delete_reminders_batch",
                description: "PREFERRED: Delete multiple reminders in a single call. Rows are deleted on one separate store per call, dropped after a row fails, so a row that fails with a code stays as it was (#459, measured); a row the separate store cannot do answers write_store_lookup_failed, or write_store_busy when the store opened for it sees no data once a row has been deleted; until a row has been deleted, a store that is busy or sees no data refuses the whole call (writeStoreBusy), and nothing is deleted. Use this instead of calling delete_reminder multiple times - it's faster and more reliable. Returns detailed success/failure counts. The call is one undo entry: one undo recreates every reminder it deleted, one save at a time within that undo call, each under a new identifier and with what the undo snapshot records (not subtasks). The undo is refused before any reminder is recreated, and its history entry kept whole, when the list of any of its reminders is missing or read-only; giving up that undo with discard_id drops every reminder of the call. If a recreate still fails part-way, the entry keeps only the reminders not yet recreated.",
                inputSchema: .object([
                    "type": .string("object"),
                    "properties": .object([
                        "reminder_ids": .object([
                            "type": .string("array"),
                            "items": .object(["type": .string("string")]),
                            "description": .string("Array of reminder identifiers to delete")
                        ])
                    ]),
                    "required": .array([.string("reminder_ids")])
                ]),
                annotations: .init(readOnlyHint: false, destructiveHint: true, openWorldHint: false)
            ),

            // Tag Tools
            Tool(
                name: "list_reminder_tags",
                description: "List all unique tags used across reminders. Tags are #hashtag text stored in reminder notes (MCP-level, not native Reminders.app tags). Returns tag names and usage counts.",
                inputSchema: .object([
                    "type": .string("object"),
                    "properties": .object([
                        "calendar_name": .object(["type": .string("string"), "description": .string("Optional: only scan tags from this reminder list")]),
                        "calendar_source": .object(["type": .string("string"), "description": .string("Calendar source (e.g., 'iCloud', 'Google'). Narrows a name that lists of different accounts share.")]),
                        "calendar_id": .object(["type": .string("string"), "description": .string("Reminder list id from list_calendars (type='reminder'). Chooses one list even when several share a name and source; it must agree with calendar_name and calendar_source when those are given.")]),
                        "include_completed": .object(["type": .string("boolean"), "description": .string("Include completed reminders (default: false, only scans incomplete) Must be a JSON boolean; strings and numbers are rejected. Omit or JSON null = default.")])
                    ])
                ]),
                annotations: .init(readOnlyHint: true, destructiveHint: false, openWorldHint: false)
            ),

            // Cleanup Tool
            Tool(
                name: "cleanup_completed_reminders",
                description: "Delete completed reminders in a single call. Rows are deleted on one separate store per call, dropped after a row fails, so a row that fails with a code stays as it was (#459, measured); a row the separate store cannot do answers write_store_lookup_failed, or write_store_busy when the store opened for it sees no data once a row has been deleted; until a row has been deleted, a store that is busy or sees no data refuses the whole call (writeStoreBusy), and nothing is deleted. Intended for periodic cleanup (e.g. daily) without needing an external scheduler. \n\nBLAST RADIUS: without calendar_name and calendar_id, this affects every reminder list across every connected account (iCloud, Google, Exchange, local). Use dry_run=true (default) to preview scope before deleting. \n\nThe call is one undo entry, however many reminders it deleted, and it becomes the newest one: recording it clears the redo history, and only the newest 50 undo entries are kept, so a frequent scheduled cleanup pushes older entries out. One undo recreates every reminder it deleted (up to limit, or every reminder_ids entry), one save at a time within that undo call, each under a new identifier and with what the undo snapshot records (not subtasks). The undo is refused before any reminder is recreated, and its history entry kept whole, when the list of any of its reminders is missing or read-only; giving up that undo with discard_id drops every reminder of the call. If a recreate still fails part-way, the entry keeps only the reminders not yet recreated. \n\nPreview response returns only reminder_id (no titles) to avoid echoing untrusted content; pipe through list_reminders if you need full reminder details. \n\nTwo input modes: (1) FILTER — supply calendar_name or calendar_id, either with calendar_source, or none of them, and the handler re-derives the reminder list on every call. Best for automations. (2) BINDING — supply reminder_ids and the handler acts on exactly those IDs. Best for interactive callers who read a preview and want the execute call to match it verbatim. When reminder_ids is supplied, filter parameters (calendar_name, calendar_source, calendar_id, limit) are ignored.",
                inputSchema: .object([
                    "type": .string("object"),
                    "properties": .object([
                        "calendar_name": .object(["type": .string("string"), "description": .string("Optional (filter mode): scope cleanup to this reminder list only. Without it and calendar_id, all lists on all accounts are cleaned. Ignored when reminder_ids is supplied.")]),
                        "calendar_source": .object(["type": .string("string"), "description": .string("Calendar source (e.g., 'iCloud', 'Google'). Only meaningful together with calendar_name or calendar_id — narrows a name that lists of different accounts share; lists of one account that share a name can only be told apart by calendar_id. calendar_source alone (without calendar_name or calendar_id) is rejected because EventKit cannot scope cleanup to 'any calendar from this source'.")]),
                        "calendar_id": .object(["type": .string("string"), "description": .string("Reminder list id from list_calendars (type='reminder'). Chooses one list even when several share a name and source; it must agree with calendar_name and calendar_source when those are given. Ignored when reminder_ids is supplied.")]),
                        "dry_run": .object(["type": .string("boolean"), "description": .string("Preview deletion without actually deleting (default: true). Set to false to execute deletion. Must be a JSON boolean; strings and numbers are rejected. Omit or JSON null = default.")]),
                        "limit": .object(["type": .string("integer"), "description": .string("Maximum number of reminders to process in this call (default: 1000). If more completed reminders exist, the response includes remaining so callers know to re-invoke. Use to cap blast radius on large backlogs and to avoid multi-MB responses / long-running delete loops. Ignored when reminder_ids is supplied.")]),
                        "reminder_ids": .object([
                            "type": .string("array"),
                            "items": .object(["type": .string("string")]),
                            "description": .string("Optional (binding mode): exact list of reminder identifiers to delete. When supplied, filter parameters are ignored and the handler operates on this exact list. Any ID that is no longer completed, no longer exists, or fails to delete surfaces in the response failures[] array. Typical use: caller runs dry_run=true with filters, reads preview, then runs dry_run=false with reminder_ids taken from the preview to guarantee the execute call matches what was previewed.")
                        ])
                    ])
                ]),
                annotations: .init(readOnlyHint: false, destructiveHint: true, openWorldHint: false)
            ),
        ]
    }

    // MARK: - Handler Registration

    private func registerHandlers() async {
        // List Tools handler
        await server.setHandler(for: ListTools.self) { [tools] _, _ in
            ListTools.Result(tools: tools)
        }

        // Call Tool handler
        await server.setHandler(for: CallTool.self) { [weak self] params, _ in
            guard let self = self else {
                return CallTool.Result(content: [.text("Server unavailable")], isError: true)
            }
            return await self.handleToolCall(name: params.name, arguments: params.arguments ?? [:])
        }
    }

    // MARK: - Tool Call Handler

    private func handleToolCall(name: String, arguments: [String: Value]) async -> CallTool.Result {
        do {
            let result = try await executeToolCall(name: name, arguments: arguments)
            let content = UntrustedContentWrapper.readTools.contains(name)
                ? UntrustedContentWrapper.wrap(result)
                : result
            return CallTool.Result(content: [.text(content)])
        } catch {
            // Outer catch (#37 spec R8). Per-batch handlers route their own
            // catches through writeFailureLog; this catch fires only when an
            // error escapes ALL inner handling — so a framework error here
            // means the operator's last debug channel is stderr. Delegates to
            // `writeFailureLog` (#72) so the #41 / R7 trusted-branch carve-out,
            // `escapeForStderr`, and any future hardening (#73 ANSI/NUL,
            // thread-safety) are inherited from a single site instead of
            // duplicated here.
            let code = EventKitErrorSanitizer.writeFailureLog(
                handler: "handleToolCall",
                identifier: name,
                error: error
            )
            return CallTool.Result(content: [.text("Error: \(code)")], isError: true)
        }
    }

    /// Test-only access to the private `handleToolCall` so #37 spec R8
    /// (outer-catch dispatch) can be pinned end-to-end. Production callers
    /// continue to invoke via the MCP `CallTool` handler registered in
    /// `start()`.
    func handleToolCallForTesting(name: String, arguments: [String: Value]) async -> CallTool.Result {
        await handleToolCall(name: name, arguments: arguments)
    }

    func executeToolCall(name: String, arguments: [String: Value]) async throws -> String {
        try ToolArgumentCheck.check(tool: name, arguments: arguments)
        switch name {
        // Calendar Tools
        case "list_calendars":
            return try await handleListCalendars(arguments: arguments)
        case "create_calendar":
            return try await handleCreateCalendar(arguments: arguments)
        case "delete_calendar":
            return try await handleDeleteCalendar(arguments: arguments)
        case "update_calendar":
            return try await handleUpdateCalendar(arguments: arguments)

        // Event Tools
        case "list_events":
            return try await handleListEvents(arguments: arguments)
        case "create_event":
            return try await handleCreateEvent(arguments: arguments)
        case "update_event":
            return try await handleUpdateEvent(arguments: arguments)
        case "delete_event":
            return try await handleDeleteEvent(arguments: arguments)

        // Undo/Redo Tools
        case "undo":
            return try await handleUndo(arguments: arguments)
        case "redo":
            return try await handleRedo()
        case "undo_history":
            return try await handleUndoHistory(arguments: arguments)

        // Reminder Tools
        case "list_reminders":
            return try await handleListReminders(arguments: arguments)
        case "create_reminder":
            return try await handleCreateReminder(arguments: arguments)
        case "update_reminder":
            return try await handleUpdateReminder(arguments: arguments)
        case "complete_reminder":
            return try await handleCompleteReminder(arguments: arguments)
        case "delete_reminder":
            return try await handleDeleteReminder(arguments: arguments)
        case "search_reminders":
            return try await handleSearchReminders(arguments: arguments)

        // New Feature Tools
        case "search_events":
            return try await handleSearchEvents(arguments: arguments)
        case "list_events_quick":
            return try await handleListEventsQuick(arguments: arguments)
        case "create_events_batch":
            return try await handleCreateEventsBatch(arguments: arguments)
        case "check_conflicts":
            return try await handleCheckConflicts(arguments: arguments)
        case "copy_event":
            return try await handleCopyEvent(arguments: arguments)
        case "move_events_batch":
            return try await handleMoveEventsBatch(arguments: arguments)
        case "delete_events_batch":
            return try await handleDeleteEventsBatch(arguments: arguments)
        case "find_duplicate_events":
            return try await handleFindDuplicateEvents(arguments: arguments)
        case "create_reminders_batch":
            return try await handleCreateRemindersBatch(arguments: arguments)
        case "delete_reminders_batch":
            return try await handleDeleteRemindersBatch(arguments: arguments)
        case "list_reminder_tags":
            return try await handleListReminderTags(arguments: arguments)
        case "cleanup_completed_reminders":
            return try await handleCleanupCompletedReminders(arguments: arguments)

        default:
            throw ToolError.unknownTool(name)
        }
    }

    // MARK: - Calendar Handlers

    private func handleListCalendars(arguments: [String: Value]) async throws -> String {
        let entityType: EKEntityType?
        // PR #457 verify: any other string, `Reminder` included, used to list every calendar.
        switch arguments["type"]?.stringValue {
        case nil: entityType = nil
        case "event": entityType = .event
        case "reminder": entityType = .reminder
        default: throw ToolError.invalidParameter("type must be 'event' or 'reminder'")
        }

        // #490: values copied on the manager's actor.
        let calendars = try await calendarListSource.listCalendarValues(for: entityType)
        return try formatJSON(calendars.map(\.listedRow))
    }

    private func handleCreateCalendar(arguments: [String: Value]) async throws -> String {
        guard let title = arguments["title"]?.stringValue else {
            throw ToolError.invalidParameter("title is required")
        }
        guard let typeStr = arguments["type"]?.stringValue else {
            throw ToolError.invalidParameter("type is required")
        }

        // #449: any other string used to make an event calendar.
        let entityType: EKEntityType
        switch typeStr {
        case "event": entityType = .event
        case "reminder": entityType = .reminder
        default: throw ToolError.invalidParameter("type must be 'event' or 'reminder'")
        }
        try InputValidation.validateCalendarTitle(title)
        let color = arguments["color"]?.stringValue

        let result = try await calendarWriteSource.writeNewCalendar(title: title, entityType: entityType, color: color)

        if result.isDuplicate {
            return try actionResult(["action": "skipped", "reason": "duplicate", "calendar": result.title, "id": result.identifier])
        }
        let fields: [String: Any] = ["action": "created", "calendar": result.title, "id": result.identifier]
        return try actionResult(fields.merging(NewObjectSave.responseFields(result.storeDiffers)) { $1 })
    }

    private func handleDeleteCalendar(arguments: [String: Value]) async throws -> String {
        guard let id = arguments["id"]?.stringValue else {
            throw ToolError.invalidParameter("id is required")
        }
        // #328 (PR #413 round 2): this switch guards an irreversible delete, so null must not fall
        // back to the unchecked delete. A misspelled key is refused at dispatch (#448).
        if case .null? = arguments["require_empty"] {
            throw ToolError.invalidParameter("require_empty must be true or false; null is not accepted here, since it would skip the emptiness check. Nothing was deleted.")
        }
        let requireEmpty = try InputValidation.requireOptionalBool(arguments, key: "require_empty") ?? false
        let checked = try await calendarDeletionSource.deleteCalendar(identifier: id, requireEmpty: requireEmpty)
        var result: [String: Any] = ["action": "deleted", "id": id]
        if let checked {
            // #328: what was searched, so "empty" never reads as empty outside the window.
            result["checked_empty"] = true
            if let searched = checked.searched {
                result["searched_from"] = EventRangeQuery.localText(searched.start)
                result["searched_to"] = EventRangeQuery.localText(searched.end)
            }
            if let reminders = checked.reminders { result["reminders_found"] = reminders }
        }
        return try actionResult(result)
    }

    // MARK: - Event Handlers

    private func handleListEvents(arguments: [String: Value]) async throws -> String {
        guard let startStr = arguments["start_date"]?.stringValue else {
            throw ToolError.invalidParameter("start_date is required")
        }
        let startDate = try parseFlexibleDate(startStr)
        guard let endStr = arguments["end_date"]?.stringValue else {
            throw ToolError.invalidParameter("end_date is required")
        }
        let endDate = try parseFlexibleDate(endStr)

        let calendarName = arguments["calendar_name"]?.stringValue
        let calendarSource = arguments["calendar_source"]?.stringValue
        let calendarID = arguments["calendar_id"]?.stringValue   // #604
        let filterMode = arguments["filter"]?.stringValue ?? "all"
        let sortMode = arguments["sort"]?.stringValue ?? "asc"
        let limit = try InputValidation.requireOptionalLimit(arguments)
        let detailLevel = try InputValidation.validateDetailLevel(arguments)
        let displayTimezone = try InputValidation.parseDisplayTimezone(arguments)
        let fields = try InputValidation.parseFieldsFilter(arguments)

        // #490: values copied on the manager's actor.
        // PR #495 round 1: filter, sort and limit run on the manager's actor over light keys
        // (start, end, all-day), and only the kept rows are copied whole.
        let searched = EventRangeQuery.Span(start: startDate, end: endDate)
        let picked = try await eventRangeReadSource.listEventValues(
            startDate: startDate,
            endDate: endDate,
            calendarName: calendarName,
            calendarSource: calendarSource,
            calendarID: calendarID
        ) { keys -> (keep: [Int], info: (totalInRange: Int, totalAfterFilter: Int, defaultLimit: Int?)) in
            var events = keys
            let now = Date()

            // Apply filter
            switch filterMode {
            case "past":
                events = events.filter { $0.end < now }
            case "future":
                events = events.filter { $0.start > now }
            case "all_day":
                events = events.filter { $0.isAllDay }
            default:
                break
            }

            // Apply sort
            if sortMode == "desc" {
                events.sort { $0.start > $1.start }
            } else {
                events.sort { $0.start < $1.start }
            }

            // Apply limit. #332: over a wide range (`wideRangeDays`), no caller limit means at most
            // `EventRangeQuery.defaultWideOutput` rows. `truncated` says rows were left out, whoever
            // cut them; `default_limit` that the default did.
            let (rows, defaultLimit) = EventRangeQuery.bounded(events, requested: limit, searched: searched)
            return (rows.map(\.index), (keys.count, events.count, defaultLimit))
        }
        let rows = picked.values
        let (totalInRange, totalAfterFilter, defaultLimit) = picked.info

        let result = rows.map { formatEventDict($0, detailLevel: detailLevel, displayTimezone: displayTimezone, fields: fields) }

        var metadata: [String: Any] = [
            "total_in_range": totalInRange,
            "total_after_filter": totalAfterFilter,
            "filter": filterMode,
            "sort": sortMode
        ]
        if let limit = limit { metadata["limit"] = limit }
        if let defaultLimit { metadata["default_limit"] = defaultLimit }

        // #107: unified top-level <entity>_count semantic — pre-limit total
        // (taken from totalAfterFilter, before any prefix truncation).
        // Callers compute truncation via `event_count - len(events)` per
        // search_events existing pattern.
        var response: [String: Any] = [
            "event_count": totalAfterFilter,
            "events": result,
            "metadata": metadata
        ]
        if rows.count < totalAfterFilter { response["truncated"] = true }
        // F3 (#101): echo the raw user input ("UTC" stays "UTC") rather than
        // displayTimezone.identifier (Foundation normalizes UTC to GMT).
        if displayTimezone != nil,
           let raw = arguments["display_timezone"]?.stringValue {
            response["display_timezone"] = raw
        }
        return try formatJSON(response)
    }

    private func handleCreateEvent(arguments: [String: Value]) async throws -> String {
        guard let title = arguments["title"]?.stringValue else {
            throw ToolError.invalidParameter("title is required")
        }
        // Parse timezone first — naive datetimes (no offset) use this as default
        let timezone = try parseTimezone(from: arguments)

        guard let startStr = arguments["start_time"]?.stringValue else {
            throw ToolError.invalidParameter("start_time is required")
        }
        let allowSkippedMidnight = arguments["all_day"] == .bool(true) && timezone == nil
        let startDate = try parseFlexibleDate(startStr, defaultTimezone: timezone, allowSkippedMidnight: allowSkippedMidnight)
        guard let endStr = arguments["end_time"]?.stringValue else {
            throw ToolError.invalidParameter("end_time is required")
        }
        let endDate = try parseFlexibleDate(endStr, defaultTimezone: timezone, allowSkippedMidnight: allowSkippedMidnight)

        let notes = arguments["notes"]?.stringValue
        let location = arguments["location"]?.stringValue
        let url = arguments["url"]?.stringValue
        try InputValidation.validateEventTextInput(title: title, notes: notes, location: location, url: url)

        let calendarName = arguments["calendar_name"]?.stringValue
        let calendarSource = arguments["calendar_source"]?.stringValue
        let calendarID = arguments["calendar_id"]?.stringValue   // #604
        let isAllDay = try InputValidation.requireOptionalBool(arguments, key: "all_day") ?? false
        try rejectAllDayTimezoneConflict(allDay: isAllDay, timezone: timezone)   // #190

        let alarmOffsets = try InputValidation.parseAlarmOffsets(arguments)   // #333: shared with the reminder tools

        let recurrenceRule = try parseRecurrenceRule(from: arguments, defaultTimezone: timezone, allowsExclusions: true)
        let structuredLocation = try parseStructuredLocation(from: arguments)
        let availability = try EventAvailabilityInput.parse(arguments)   // #657
        let travelTimeMinutes = try EventTravelTime.parse(arguments)   // #628

        let result = try await eventWriteSource.createEventValue(EventCreateRequest(
            title: title,
            startDate: startDate,
            endDate: endDate,
            notes: notes,
            location: location,
            url: url,
            calendarName: calendarName,
            calendarSource: calendarSource,
            calendarID: calendarID,
            isAllDay: isAllDay,
            alarmOffsets: alarmOffsets,
            recurrenceRule: recurrenceRule,
            structuredLocation: structuredLocation,
            timezone: timezone,
            availability: availability,
            travelTimeMinutes: travelTimeMinutes
        ))

        // #182 — response contract: normalized excluded days + count. Present whenever
        // the request carried the field (including [] and idempotent skipped retries —
        // verify finding #12: created and skipped shapes stay congruent).
        var payload: [String: Any]
        if result.isDuplicate {
            payload = ["action": "skipped", "reason": "duplicate", "title": result.event.title ?? title, "id": result.answeredIdentifier ?? "unknown"]
        } else {
            payload = ["action": "created", "title": result.event.title ?? title, "id": result.event.eventIdentifier ?? "unknown"]
        }
        if let excluded = recurrenceRule?.excludedOccurrenceDates {
            payload["excluded_occurrence_dates"] = excluded.map { EventKitManager.formatExclusionDay($0, timezone: timezone) }
            payload["exclusion_count"] = excluded.count
        }
        payload.merge(EventAvailabilityInput.responseFields(
            requested: availability, saved: result.existingSeriesIdentifier == nil ? result.event.availability : nil,
            skipped: result.isDuplicate, supported: result.event.availabilitySupported)) { $1 }   // #657
        payload.merge(EventTravelTime.responseFields(
            requested: travelTimeMinutes, saved: result.existingSeriesIdentifier == nil ? result.event.travelTimeMinutes : nil,
            skipped: result.isDuplicate)) { $1 }   // #628
        // #372: an all-day date whose written offset puts it on another day than this Mac's zone
        // (created and skipped alike).
        if isAllDay {
            let host = Calendar.gregorian(in: .current)
            payload.merge(AllDayOffsetWarning.responseFields(
                AllDayOffsetWarning.warnings(start: startDate, startText: startStr, end: endDate, endText: endStr, host: host),
                hostZone: host.timeZone, skipped: result.isDuplicate)) { $1 }
        }
        return try actionResult(payload)
    }

    private func handleUpdateEvent(arguments: [String: Value]) async throws -> String {
        guard let eventId = arguments["event_id"]?.stringValue else {
            throw ToolError.invalidParameter("event_id is required")
        }

        // Parse timezone first — naive datetimes (no offset) use this as default
        let timezone = try parseTimezone(from: arguments)

        let title = arguments["title"]?.stringValue
        let startText = arguments["start_time"]?.stringValue
        let endText = arguments["end_time"]?.stringValue
        let mayBeAllDay = arguments["all_day"] != .bool(false) && timezone == nil
        var skippedMidnightEndpoint: String?
        func parseEndpoint(_ text: String) throws -> Date {
            do {
                return try parseFlexibleDate(text, defaultTimezone: timezone)
            } catch {
                guard mayBeAllDay, let date = FlexibleDate.firstInstant(ofDay: text, in: .current) else { throw error }
                skippedMidnightEndpoint = skippedMidnightEndpoint ?? text
                return date
            }
        }
        let startDate = try startText.map(parseEndpoint)
        let endDate = try endText.map(parseEndpoint)
        let notes = arguments["notes"]?.stringValue
        let location = arguments["location"]?.stringValue
        let url = arguments["url"]?.stringValue
        try InputValidation.validateEventTextInput(title: title, notes: notes, location: location, url: url)

        let calendarName = arguments["calendar_name"]?.stringValue
        let calendarSource = arguments["calendar_source"]?.stringValue
        let calendarID = arguments["calendar_id"]?.stringValue   // #604
        let isAllDay = try InputValidation.requireOptionalBool(arguments, key: "all_day")
        try rejectAllDayTimezoneConflict(allDay: isAllDay ?? false, timezone: timezone)   // #190 — same-request pairing
        let spanStr = arguments["span"]?.stringValue ?? "this"
        let span: EKSpan
        switch spanStr {
        case "future": span = .futureEvents
        case "all": span = .futureEvents  // "all" on update = modify entire series from master
        default: span = .thisEvent
        }

        let alarmOffsets = try InputValidation.parseAlarmOffsets(arguments)   // #333: shared with the reminder tools

        var recurrenceRule = try parseRecurrenceRule(from: arguments, defaultTimezone: timezone)
        let clearRecurrence = try InputValidation.requireOptionalBool(arguments, key: "clear_recurrence") ?? false
        // PR #439 verify: clear_recurrence goes first in the manager, so the rule would be dropped.
        if recurrenceRule != nil && clearRecurrence {
            throw ToolError.invalidParameter(ReminderRecurrenceWrite.bothMessage)
        }
        let structuredLocation = try parseStructuredLocation(from: arguments)
        let availability = try EventAvailabilityInput.parse(arguments)   // #657
        let travelTimeMinutes = try EventTravelTime.parse(arguments)   // #628
        let clearTimezone = try InputValidation.requireOptionalBool(arguments, key: "clear_timezone") ?? false
        if clearTimezone && timezone != nil {
            throw ToolError.invalidParameter("Cannot specify both timezone and clear_timezone")
        }

        // #383: a value without offset is read in the event's current zone, the zone updateEvent's
        // findOccurrence takes the day boundary in, as delete_event and move_events_batch do (#270);
        // not in `timezone`, the zone the event gets after the update. Last, after every check that
        // needs no calendar (verify round 1): the lookup ensures calendar access and reads the store.
        let occurrenceDate: Date? = try await OccurrenceDateInput.resolve(
            arguments["occurrence_date"]?.stringValue, iso: dateFormatter, span: spanStr,
            zoneLookup: { try await self.eventWriteSource.occurrenceDateTimeZone(identifier: eventId) })
        // #584 (PR #596 verify round 1): without `timezone`, a date-only recurrence end is the last
        // second of that day in the zone the event keeps, the stored one (the zone `occurrence_date`
        // is read in), not this Mac's; a floating event, or one `clear_timezone` makes floating, this
        // Mac's. With `timezone`, the zone the event gets (read by `parseRecurrenceRule`).
        if timezone == nil, let rule = recurrenceRule,
           let endText = arguments["recurrence"]?.objectValue?["end_date"]?.stringValue,
           FlexibleDate.endOfDay(ofDateOnly: endText, in: .current) != nil {
            let zone = clearTimezone ? nil : try await eventWriteSource.occurrenceDateTimeZone(identifier: eventId)
            recurrenceRule = rule.withEndDate(FlexibleDate.endOfDay(ofDateOnly: endText, in: zone ?? .current) ?? rule.endDate)
        }

        let event = try await eventWriteSource.updateEventValue(EventUpdateRequest(
            identifier: eventId,
            fields: Set(arguments.filter { $0.value != .null }.keys),
            title: title,
            startDate: startDate,
            endDate: endDate,
            notes: notes,
            location: location,
            url: url,
            calendarName: calendarName,
            calendarSource: calendarSource,
            calendarID: calendarID,
            isAllDay: isAllDay,
            alarmOffsets: alarmOffsets,
            recurrenceRule: recurrenceRule,
            clearRecurrence: clearRecurrence,
            structuredLocation: structuredLocation,
            span: span,
            occurrenceDate: occurrenceDate,
            applyToAll: spanStr == "all",
            timezone: timezone,
            clearTimezone: clearTimezone,
            skippedMidnightEndpoint: skippedMidnightEndpoint,
            availability: availability,
            travelTimeMinutes: travelTimeMinutes
        ))

        // #268: the identifier after the save (a move to another account's calendar changes it).
        var response: [String: Any] = ["action": "updated", "title": event.title ?? ""]
        response.merge(UpdatedIdentifier.responseFields(input: eventId, saved: event.eventIdentifier,
                                                        seriesIdentifier: event.seriesIdentifier)) { $1 }
        response.merge(EventAvailabilityInput.responseFields(requested: availability, saved: event.availability, skipped: false,
                                                             supported: event.availabilitySupported)) { $1 }   // #657
        response.merge(EventTravelTime.responseFields(requested: travelTimeMinutes, saved: event.travelTimeMinutes, skipped: false)) { $1 }   // #628
        // #383 verify: the start of the occurrence occurrence_date matched, before the update.
        if let matched = event.matchedOccurrence {
            response["occurrence_start"] = OccurrenceStart.string(matched.start, zone: matched.zone)
        }
        // #506: on a series #503's check could not list whole, how far it checked for deletions.
        if let checked = event.deletionsChecked {
            let until = OccurrenceStart.string(checked.until, zone: checked.zone)
            response["deleted_occurrences_checked_until"] = until
            response["deleted_occurrences_note"] = DeletedOccurrenceCheck.horizonNote(checkedUntil: until)
        }
        // #372: only when the event is all-day after the update, and only for the fields the call
        // gave; the other end of the range is the saved event's.
        if event.isAllDay, startDate != nil || endDate != nil {
            let host = Calendar.gregorian(in: .current)
            response.merge(AllDayOffsetWarning.responseFields(
                AllDayOffsetWarning.warnings(start: startDate ?? event.startDate, startText: startText,
                                             end: endDate ?? event.endDate, endText: endText, host: host),
                hostZone: host.timeZone)) { $1 }
        }
        return try actionResult(response)
    }

    /// #428 verify r1: what `delete_event` span 'all' adds when it went through the series' first
    /// occurrence edited on its own (`SeriesDeleteRoute.firstEditedOccurrence`).
    static let seriesDeletedThroughOccurrenceNote = "The occurrence that comes first in this series was edited on its own, so the series was deleted from that occurrence (occurrence_id) with span 'future', which removes every occurrence. That delete cannot be undone: undo refuses it and drops its record."

    /// #436 (PR #465 verify r1): the batch's counterpart of `seriesDeletedThroughOccurrenceNote`.
    static let batchSeriesDeletedThroughOccurrenceNote = "The series in through_first_occurrence had their first occurrence edited on its own, so each was deleted from that occurrence (occurrence_id) with span 'future', which removes every occurrence. Those deletes cannot be undone and are left out of this call's undo, which restores only the other rows."

    /// PR #465 verify r2: the note when no other row was deleted, so the call has no undo of its own.
    static let batchOnlySeriesDeletedThroughOccurrenceNote = "The series in through_first_occurrence had their first occurrence edited on its own, so each was deleted from that occurrence (occurrence_id) with span 'future', which removes every occurrence. Those deletes cannot be undone, and no other row of this call was deleted: undo refuses this call's record and drops it, as for delete_event, and restores nothing."
    /// PR #465 verify r2: a dry-run row the real call deletes that way.
    /// #452 review r1 item 3: a row that deletes an occurrence by its own id with span future, which
    /// `batchMemberUndoRefusal` makes refuse the whole batch's undo.
    static let batchPreviewFollowingOccurrencesNote = "This row deletes this occurrence and the later occurrences of its series with span 'future'. That delete cannot be undone, and it makes this call's undo refuse: the undo record would be dropped and none of this call's rows restored."
    static let batchFollowingOccurrencesDeletedNote = "The rows in following_occurrences_deleted deleted an occurrence and the later occurrences of its series with span 'future'. Those deletes cannot be undone, and undo refuses this call's record and drops it, so none of this call's rows is restored."
    static let batchPreviewThroughOccurrenceNote = "This row deletes the series from its first occurrence (occurrence_id), edited on its own, with span 'future'. That delete cannot be undone."

    /// #539 step 6: what a whole-series delete adds when its undo is expected to apply none of the
    /// recorded exceptions (`RulesAloneOnUndo`): a forecast, read at the delete; the restore decides. In
    /// `delete_event`'s answer and in a row of `rules_alone_on_undo` of `delete_events_batch`.
    /// #560: a collision of an edited record with the series' first slot has its own note, in the words the undo uses
    /// (`CollisionYield.reason`, `UndoOperation.writtenBackPlace`).
    static func rulesAloneUndoNote(_ forecast: RulesAloneOnUndo) -> String {
        if let collision = forecast.collision { return collisionNote(collision, subject: "this series") }
        return "Undo is expected to bring this series back from its rules alone: " + rulesAloneReason(forecast)
    }

    /// #539 step 6: the dry-run row's counterpart, read before anything is deleted.
    static func batchPreviewRulesAloneNote(_ forecast: RulesAloneOnUndo) -> String {
        if let collision = forecast.collision { return collisionNote(collision, subject: "this row's series", dryRun: true) }
        return "Undo of this row would be expected to bring the series back from its rules alone: " + rulesAloneReason(forecast)
    }

    /// #560 (verify r6 row 2): the call's note when a recorded row's undo is refused, which refuses the whole call's
    /// undo: no row is restored, and no row gives a forecast.
    static func batchCollisionRefusedNote(_ refusal: CollisionYield.Refusal) -> String {
        "The undo of this call will be refused, writing nothing and restoring none of its rows, and restore_available does not apply: in one of the series it deleted, " + CollisionYield.reason(refusal) + ". Giving that undo up with discard_id drops every row of it."
    }

    /// #560 (verify r6 row 2): the dry run's counterpart, read before anything is deleted.
    static func batchPreviewCollisionRefusedNote(_ refusal: CollisionYield.Refusal) -> String {
        "The undo of this call would be refused, writing nothing and restoring none of its rows, and restore_available would not apply: in one of the series it would delete, " + CollisionYield.reason(refusal) + "."
    }

    /// #560: the advance note of a collision. A refusal is decided as the undo decides it before it writes, so it is
    /// stated without a condition; a write-back is checked again after the write against the recreated series.
    static func collisionNote(_ decision: CollisionYield.Decision, subject: String, dryRun: Bool = false) -> String {
        let will = dryRun ? "would be" : "is"
        switch decision {
        case .refuse(let refusal):
            return "Undo of \(subject) \(will) refused, writing nothing and keeping its entry: " + CollisionYield.reason(refusal) + "."
        case .writeBack, .none:
            return "Undo \(will) expected to restore \(subject) with its recorded exceptions: " + CollisionYield.collisionClause
                + ", so that occurrence is expected to come back " + UndoOperation.writtenBackPlace
                + "; if the recreated series does not start at the recorded start, does not list the slots the record holds, leaves no slot missing from the record or fails the checks of that occurrence's start against its own slots, the undo deletes it again and is refused, keeping its entry (#560)."
        }
    }

    /// #539 step 6: the reason. PR #558 fix round 4: the restore is `main`'s, whose check applies none of
    /// the recorded exceptions when a recorded slot is no slot of the recreated series (verify finding L7:
    /// the count is of the recorded edits). Round 5 (Q9): it says only what that check establishes, the
    /// exceptions not applied, not that every edited or deleted occurrence comes back.
    private static func rulesAloneReason(_ forecast: RulesAloneOnUndo) -> String {
        return "\(forecast.edits) recorded occurrence(s) edited on their own have an original time, as recorded from a readable RID or otherwise the occurrence date or start, that is absent from the predicted restore listings. The forecast is computed from the recurrence rule, and the store may list different slots at undo. If those slots are absent, undo applies none of the recorded exceptions."
    }

    /// #539 step 6: the rows of `rules_alone_on_undo`, each with its note.
    static func rulesAloneRows(_ rows: [RulesAloneForecast.Row]) -> [[String: Any]] {
        rows.map { ["event_id": $0.identifier, "undo_note": rulesAloneUndoNote($0.forecast)] }
    }

    private func handleDeleteEvent(arguments: [String: Value]) async throws -> String {
        guard let eventId = arguments["event_id"]?.stringValue else {
            throw ToolError.invalidParameter("event_id is required")
        }

        // A value without offset is read in the event's own zone, to match findOccurrence's day
        // boundary; the zone is read after access is ensured and from the refreshed event (#270,
        // #271). OccurrenceDateInput decides from the span and the value whether it is needed.
        let spanStr = arguments["span"]?.stringValue ?? "this"
        let occurrenceDate: Date? = try await OccurrenceDateInput.resolve(
            arguments["occurrence_date"]?.stringValue, iso: dateFormatter, span: spanStr,
            zoneLookup: { try await self.eventDeletionSource.occurrenceDateTimeZone(identifier: eventId) })

        if spanStr == "all" {
            var response: [String: Any] = ["action": "deleted", "id": eventId, "span": "all"]
            // #539 step 6: the two routes exclude each other, so the two notes never meet.
            switch try await eventDeletionSource.deleteEventSeries(identifier: eventId) {
            case .firstEditedOccurrence(let occurrence):
                response["occurrence_id"] = occurrence
                response["undo_note"] = Self.seriesDeletedThroughOccurrenceNote
            case .series(let unplacedEdits):
                if let unplacedEdits { response["undo_note"] = Self.rulesAloneUndoNote(unplacedEdits) }
            }
            return try actionResult(response)
        }

        let span: EKSpan = spanStr == "future" ? .futureEvents : .thisEvent
        let unplacedEdits = try await eventDeletionSource.deleteEvent(identifier: eventId, span: span, occurrenceDate: occurrenceDate)
        var response: [String: Any] = ["action": "deleted", "id": eventId, "span": spanStr]
        // #539 step 6: span future from the first occurrence that removed the whole series.
        if let unplacedEdits { response["undo_note"] = Self.rulesAloneUndoNote(unplacedEdits) }
        return try actionResult(response)
    }

    // MARK: - Undo/Redo Handlers

    private func handleUndo(arguments: [String: Value]) async throws -> String {
        // #287: opt-in partial restore of a refused batch; checked before discard_id, which it cannot join.
        let restoreAvailable = try InputValidation.requireOptionalBool(arguments, key: "restore_available") ?? false
        if restoreAvailable, arguments["discard_id"] != nil {
            throw ToolError.invalidParameter("restore_available cannot be combined with discard_id. Nothing was written or discarded.")
        }
        // #265: opt-in merge of an update-undo; it joins neither discard_id nor restore_available.
        let keepLaterEdits = try InputValidation.requireOptionalBool(arguments, key: "keep_later_edits") ?? false
        if keepLaterEdits, arguments["discard_id"] != nil || restoreAvailable {
            throw ToolError.invalidParameter("keep_later_edits cannot be combined with discard_id or restore_available. Nothing was written or discarded.")
        }
        if let value = arguments["discard_id"] {
            guard let text = value.stringValue, let id = UUID(uuidString: text) else {
                throw ToolError.invalidParameter("discard_id must be a nonempty UUID string from undo_history")
            }
            let result = try await undoManager.discardUndo(expectedID: id)
            return try actionResult(["action": "discarded_undo", "success": true,
                                     "id": result.id, "description": result.description,
                                     "undo_available": result.undoCount, "redo_available": result.redoCount])
        }
        guard let record = try await undoManager.beginUndo() else {
            return try actionResult(["action": "undo", "success": false, "message": "Nothing to undo"])
        }
        // #191 — catch scope covers ONLY the execution (R2 fix): a response-
        // serialization failure after a SUCCESSFUL undo must not restore the
        // record (the operation really was undone). The active history record prevents
        // another undo/redo or explicit discard while execution is suspended.
        let message: String
        do {
            message = keepLaterEdits
                ? try await undoExecutionSource.executeUndoKeepingLaterEdits(record.operation)
                : try await undoExecutionSource.executeUndo(record.operation, restoreAvailable: restoreAvailable)
        } catch let kept as UndoBatchKeptUnavailable {
            // #287: some members restored; the ones whose calendar or list is missing or read-only
            // are kept, under the same id. A success that kept some items.
            // PR #496 round 1: the restored items leave a redo record, as a whole batch undo does.
            await undoManager.finishPartialUndo(record, kept: .batch(kept.kept), restored: .batch(kept.restored))
            return try actionResult(["action": "undo", "success": true, "partial": true, "kept": kept.kept.count,
                                     "message": kept.message])
        } catch let stopped as UndoBatchPartialRestoreStoppedError {
            // #287 + #248 A: stopped part-way on the restorable members; the kept members and the ones
            // not yet restored stay, under the same id (never empty).
            await undoManager.restoreFailedUndo(record, remaining: .batch(stopped.remaining))
            throw stopped
        } catch let partial as UndoBatchPartiallyUndoneError {
            // #248 A: some members of a batch were restored before one failed. Put back only the
            // members not yet restored, under the same id, so a retry does not recreate the
            // restored ones a second time.
            // With nothing left (the last member dropped), the record is discarded instead.
            if partial.remaining.isEmpty {
                await undoManager.discardFailedUndo(record)
            } else {
                await undoManager.restoreFailedUndo(record, remaining: .batch(partial.remaining))
            }
            throw partial
        } catch let missing as UndoTargetMissingError where record.seriesNotFollowed {
            // #538: the entry names a series that the undo of its delete recreated as a new series
            // without moving this entry (its edited occurrences came back as separate events). Put
            // back as every not-found is, then answered in words that say so instead of the generic
            // not-found, which reads like a lost identifier.
            await undoManager.restoreFailedUndo(record)
            guard let title = record.operation.notFollowedTitle else { throw missing }
            throw UndoTargetMissingError.seriesNotFollowed(title: title)
        } catch {
            switch UndoFailureDisposition.of(error) {
            case .restore:
                // A failed undo must not consume the entry: put it back so the user
                // can fix the environment and retry (previously the record was lost
                // and a retry undid the WRONG, older operation).
                await undoManager.restoreFailedUndo(record)
            case .discard:
                // Permanent: re-appending would jam every older entry behind an
                // always-failing head (verify round 1 on PR #195, row 1).
                await undoManager.discardFailedUndo(record)
            }
            throw error
        }
        await undoManager.finishHistoryOperation(record)
        return try actionResult(["action": "undo", "success": true, "message": message])
    }

    /// #247: appended to the instruction of a redo entry that writes nothing, which `beginRedo` has
    /// just dropped, so a client does not call redo again expecting the same entry.
    static let droppedRedoNote = "This entry was removed from the redo history and cannot be redone. The next redo applies to whatever is now on top of the redo history, if anything: an older undone operation, which may itself be one that redo only answers like this; check redo_available before calling redo again."

    private func handleRedo() async throws -> String {
        let record: UndoRecord
        switch try await undoManager.beginRedo() {
        case .empty(let undoCount):
            return try actionResult(["action": "redo", "success": false, "message": "Nothing to redo",
                                     "undo_available": undoCount, "redo_available": 0])
        case .dropped(let top, let undoCount, let redoCount):
            // #247: nothing is executed and the undo stack did not move, so the next undo cannot
            // repeat the undo of this record (a deleted item recreated twice). The record left the
            // redo stack (maintainer decision, 2026-10-07), so its instruction is answered once and
            // the next redo applies to whatever is now on top of the redo stack (PR #282 round 2,
            // findings 7/11/15: that may be another record that is only answered).
            let instruction = top.operation.redoInstruction ?? "Nothing was written."
            return try actionResult(["action": "redo", "success": false,
                                     "message": instruction + " " + Self.droppedRedoNote,
                                     "undo_available": undoCount, "redo_available": redoCount])
        case .started(let started):
            record = started
        }
        // #191 — same catch-scope discipline as handleUndo (execution only).
        let message: String
        do {
            message = try await undoExecutionSource.executeRedo(record.operation)
        } catch {
            switch UndoFailureDisposition.of(error) {
            case .restore: await undoManager.restoreFailedRedo(record)
            case .discard: await undoManager.discardFailedRedo(record)
            }
            throw error
        }
        await undoManager.finishHistoryOperation(record)
        return try actionResult(["action": "redo", "success": true, "message": message])
    }

    private func handleUndoHistory(arguments: [String: Value]) async throws -> String {
        let limit = try InputValidation.requireOptionalLimit(arguments) ?? 10
        let snapshot = await undoManager.historySnapshot()
        let history = snapshot.entries
        let undoCount = snapshot.undoCount
        let redoCount = snapshot.redoCount

        let dateFormatter = DateFormatter.machineReadable("HH:mm:ss", zone: TimeZone.current)   // #304: ASCII digits

        let entries = history.prefix(limit).map { entry -> [String: Any] in
            [
                "index": entry.index,
                "id": entry.id,
                "description": entry.description,
                "time": dateFormatter.string(from: entry.timestamp)
            ]
        }

        let response: [String: Any] = [
            "undo_available": undoCount,
            "redo_available": redoCount,
            "history": entries
        ]
        return try formatJSON(response)
    }

    // MARK: - Reminder Handlers

    /// #231: start date and time-based alarms for list_reminders / search_reminders.
    /// `start` has the `due` shape; `start_date` / `start_date_local` mirror `due_date` / `due_date_local`.
    /// #297: under a date-only due, a 00:00 floating start reads as a day in `start`
    /// (`ReminderDueReading.startAsRead`); the strings keep their shape (host-zone midnight).
    /// #241: `item_timezone` is the reminder's own zone, null when floating; `timezone`
    /// stays the zone of the `*_local` strings (the host zone).
    private func reminderScheduleFields(_ reminder: ReminderReadSnapshot, zone: TimeZone = .current) -> [String: Any] {
        var fields: [String: Any] = [
            "item_timezone": reminder.timeZone?.identifier ?? NSNull(),
            // #297: under a date-only due, the 00:00 floating start the store hands back is a day.
            "start": ReminderDueValue(components: ReminderDueReading.startAsRead(reminder.startDateComponents,
                                                                                 due: reminder.dueDateComponents))?.dictionary ?? NSNull(),
            // Sorted and filtered here too, so the order holds however the snapshot was built.
            "alarms": AlarmReadOutput.dictionaries(reminder.alarms, absolute: { [dateFormatter] in dateFormatter.string(from: $0) },
                                                   absoluteLocal: { [localDateFormatter] in localDateFormatter.string(from: $0) })
        ]
        if let startDate = ReminderDueReading.displayInstant(reminder.startDateComponents, zone: zone) {
            fields["start_date"] = dateFormatter.string(from: startDate)
            fields["start_date_local"] = localDateFormatter.string(from: startDate)
        }
        return fields
    }

    private func handleListReminders(arguments: [String: Value]) async throws -> String {
        let filterMode = arguments["filter"]?.stringValue
        let sortMode = arguments["sort"]?.stringValue ?? "due_date"
        let limit = try InputValidation.requireOptionalLimit(arguments)
        // #29: enforce scope invariant consistent with cleanup_completed_reminders.
        // listReminders silently discards calendar_source when calendar_name is
        // nil — read-only so not destructive, but the API asymmetry is confusing
        // (users who learn from cleanup_completed_reminders that source-alone is
        // rejected reasonably expect the same here).
        let list = try ReminderCleanup.listSelection(arguments)

        // The type contract on `completed` is unconditional (BREAKING, see
        // CHANGELOG); validate it before deciding whether `filter` overrides it.
        let legacyCompleted = try InputValidation.requireOptionalBool(arguments, key: "completed")
        // Determine completion filter: 'filter' parameter takes priority over legacy 'completed'
        let completed: Bool?
        if let filterMode = filterMode {
            switch filterMode {
            case "completed": completed = true
            case "incomplete", "overdue": completed = false
            default: completed = nil  // "all"
            }
        } else {
            completed = legacyCompleted
        }

        let page = try await reminderReadSource.listReminderPage(
            completed: completed, calendarName: list.name, calendarSource: list.source, calendarID: list.id,
            query: ReminderPageQuery(overdueOnly: filterMode == "overdue", sort: sortMode, limit: limit))
        let now = page.referenceDate
        let reminders = page.reminders
        let totalFetched = page.totalFetched
        let totalAfterFilter = page.totalAfterFilter

        let result = reminders.map { [self] reminder -> [String: Any] in
            let (cleanNotes, tags) = extractTags(from: reminder.notes)
            var dict: [String: Any] = [
                "id": reminder.calendarItemIdentifier,
                "title": reminder.title ?? "",
                "is_completed": reminder.isCompleted,
                "priority": reminder.priority,
                "calendar": reminder.calendar.title,
                "timezone": TimeZone.current.identifier
            ]
            if let notes = cleanNotes { dict["notes"] = notes }
            if !tags.isEmpty { dict["tags"] = tags }
            if let dueDate = ReminderDueReading.displayInstant(reminder.dueDateComponents, zone: page.zone) {
                dict["due_date"] = dateFormatter.string(from: dueDate)
                dict["due_date_local"] = localDateFormatter.string(from: dueDate)
                dict["is_overdue"] = !reminder.isCompleted
                    && ReminderDueReading.isOverdue(reminder.dueDateComponents, now: now, zone: page.zone) == true
            }
            if let completionDate = reminder.completionDate {
                dict["completion_date"] = dateFormatter.string(from: completionDate)
                dict["completion_date_local"] = localDateFormatter.string(from: completionDate)
            }
            if let creationDate = reminder.creationDate {
                dict["creation_date"] = dateFormatter.string(from: creationDate)
                dict["creation_date_local"] = localDateFormatter.string(from: creationDate)
            }
            if let trigger = reminder.locationTrigger { dict["location_trigger"] = trigger.dictionary }
            dict.merge(reminderScheduleFields(reminder, zone: page.zone)) { _, new in new }
            dict.merge(reminder.recurrenceMetadata) { _, new in new }
            return dict
        }

        var metadata: [String: Any] = [
            "total_fetched": totalFetched,
            "total_after_filter": totalAfterFilter,
            "filter": filterMode ?? "all",
            "sort": sortMode
        ]
        if let limit = limit { metadata["limit"] = limit }

        // #107: unified top-level <entity>_count semantic — pre-limit total.
        let response: [String: Any] = [
            "reminder_count": totalAfterFilter,
            "reminders": result,
            "metadata": metadata
        ]
        return try formatJSON(response)
    }

    private func handleCreateReminder(arguments: [String: Value]) async throws -> String {
        guard let title = arguments["title"]?.stringValue else {
            throw ToolError.invalidParameter("title is required")
        }

        let userNotes = arguments["notes"]?.stringValue
        try InputValidation.validateReminderTextInput(title: title, notes: userNotes)

        let tags = arguments["tags"]?.arrayValue?.compactMap { $0.stringValue } ?? []
        let notes = buildNotesWithTags(notes: userNotes, tags: tags)

        let due = try arguments["due_date"]?.stringValue.map { try parseReminderDue($0) }
        let priority = try InputValidation.reminderPriority(arguments) ?? 0   // #473
        let calendarName = arguments["calendar_name"]?.stringValue
        let calendarSource = arguments["calendar_source"]?.stringValue
        let calendarID = arguments["calendar_id"]?.stringValue   // #605

        let recurrenceRule = try parseRecurrenceRule(from: arguments, forReminder: true)
        let locationTrigger = try parseLocationTrigger(from: arguments)
        // #333: refused before the store is called when the alarm could not fire as asked.
        let alarmOffsets = try InputValidation.parseAlarmOffsets(arguments)
        try ReminderRelativeAlarms.check(alarmOffsets, due: ReminderRelativeAlarms.dueState(requested: due, clearDue: false, existing: nil))

        let result = try await reminderWriteSource.createReminder(ReminderCreateRequest(
            title: title,
            notes: notes,
            due: due,
            priority: priority,
            calendarName: calendarName,
            calendarSource: calendarSource,
            calendarID: calendarID,
            recurrenceRule: recurrenceRule,
            locationTrigger: locationTrigger,
            alarmOffsets: alarmOffsets
        ))

        if result.isDuplicate {
            var skipped: [String: Any] = ["action": "skipped", "reason": "duplicate", "title": result.reminder.title ?? title, "id": result.reminder.calendarItemIdentifier]
            if let note = Self.dateOnlyDuplicateNote(due: due, result: result) { skipped["note"] = note }
            skipped.merge(Self.alarmResponseFields(requested: alarmOffsets, result: result)) { $1 }
            return try actionResult(skipped)
        }
        var fields: [String: Any] = ["action": "created", "title": result.reminder.title ?? title, "id": result.reminder.calendarItemIdentifier]
        if !tags.isEmpty {
            fields["tags"] = tags
        }
        // #301 / #308: a dated create (date-only or timed) says whether the saved reminder reads
        // back as asked.
        if let dateSync = result.dateSync { fields["date_sync"] = dateSync.dictionary }
        fields.merge(NewObjectSave.responseFields(result.storeDiffers)) { $1 }
        fields.merge(Self.alarmResponseFields(requested: alarmOffsets, result: result)) { $1 }
        return try actionResult(fields)
    }

    /// #333: a skipped duplicate writes no alarm, and says so.
    static let duplicateAlarmsNote = "alarms_minutes_offsets was not applied: a reminder with this title and due date already exists and was left as it is. To set its alarms, call update_reminder with its id."

    /// #333: the relative alarms read back after a create (`alarms_minutes_offsets`, minutes
    /// before), with `alarms_differ` and a note when they are not the ones asked for; for a skipped
    /// duplicate, `alarms_applied` false and the note. Empty when the call asked for none.
    static func alarmResponseFields(requested: [Int]?, result: EventKitManager.CreateReminderResult) -> [String: Any] {
        guard let requested else { return [:] }
        if result.isDuplicate { return ["alarms_applied": false, "alarms_note": duplicateAlarmsNote] }
        return storedAlarmFields(requested: requested, stored: result.storedRelativeAlarms, listShowsAlarmTime: result.listShowsAlarmTime)
    }

    /// PR #438 verify: `alarms_read_back` as `complete_reminder` reports it on `next_occurrence`.
    static let alarmsUnreadNote = "The reminder's relative alarms are not confirmed: it could not be re-read after the save, or the alarm count in the store is not the one written. Check them with list_reminders."

    static func storedAlarmFields(requested: [Int], stored: [Double]?, listShowsAlarmTime: Bool) -> [String: Any] {
        guard let stored else { return ["alarms_read_back": false, "alarms_read_back_note": alarmsUnreadNote] }
        var fields: [String: Any] = ["alarms_minutes_offsets": stored]
        var notes: [String] = []
        if ReminderRelativeAlarms.differs(requested: requested, stored: stored) {
            fields["alarms_differ"] = true
            notes.append("The reminder holds different relative alarms than requested; check it in Reminders.")
        }
        if listShowsAlarmTime { notes.append(ReminderRelativeAlarms.alarmDisplayNote) }   // #433
        if !notes.isEmpty { fields["alarms_note"] = notes.joined(separator: " ") }
        return fields
    }

    /// `alarms_note` can hold more than one note; none replaces another.
    static func appendAlarmNote(_ note: String, to fields: inout [String: Any]) {
        fields["alarms_note"] = (fields["alarms_note"] as? String).map { "\($0) \(note)" } ?? note
    }

    private func handleUpdateReminder(arguments: [String: Value]) async throws -> String {
        guard let reminderId = arguments["reminder_id"]?.stringValue else {
            throw ToolError.invalidParameter("reminder_id is required")
        }

        let title = arguments["title"]?.stringValue
        let userNotes = arguments["notes"]?.stringValue
        try InputValidation.validateReminderTextInput(title: title, notes: userNotes)

        let newTags = arguments["tags"]?.arrayValue?.compactMap { $0.stringValue }
        let clearTags = try InputValidation.requireOptionalBool(arguments, key: "clear_tags") ?? false
        // #486: the clear used to win and the tags were dropped with a success answer.
        if newTags != nil && clearTags {
            throw ToolError.invalidParameter(ReminderUpdateWrite.tagsBothMessage)
        }
        let due = try arguments["due_date"]?.stringValue.map { try parseReminderDue($0) }
        let clearDueDate = try InputValidation.requireOptionalBool(arguments, key: "clear_due_date") ?? false
        if clearDueDate && due != nil {
            throw ToolError.invalidParameter("Cannot specify both due_date and clear_due_date")
        }
        let realignToDue = try InputValidation.requireOptionalBool(arguments, key: "realign_to_due") ?? false
        if realignToDue && clearDueDate {
            throw ToolError.invalidParameter("Cannot specify both realign_to_due and clear_due_date")
        }
        let priority = try InputValidation.reminderPriority(arguments)   // #473: nil leaves it as it is
        let calendarName = arguments["calendar_name"]?.stringValue
        let calendarSource = arguments["calendar_source"]?.stringValue
        let calendarID = arguments["calendar_id"]?.stringValue   // #605

        let locationTrigger = try parseLocationTrigger(from: arguments)
        let clearLocationTrigger = try InputValidation.requireOptionalBool(arguments, key: "clear_location_trigger") ?? false
        // #486: the clear used to win and the trigger was dropped with a success answer.
        if locationTrigger != nil && clearLocationTrigger {
            throw ToolError.invalidParameter(ReminderUpdateWrite.locationTriggerBothMessage)
        }
        // #333: what the request alone settles is refused here (a bare-date due or clear_due_date
        // with alarms); the stored due is checked by the store before any write.
        // #354: the rule; both together, or a rule with clear_due_date, are refused here.
        let recurrenceRule = try parseRecurrenceRule(from: arguments, forReminder: true)
        let clearRecurrence = try InputValidation.requireOptionalBool(arguments, key: "clear_recurrence") ?? false
        if recurrenceRule != nil && clearRecurrence {
            throw ToolError.invalidParameter(ReminderRecurrenceWrite.bothMessage)
        }
        if recurrenceRule != nil && clearDueDate {
            throw ToolError.invalidParameter(ReminderRecurrenceWrite.clearDueWithRuleMessage)
        }
        let alarmOffsets = try InputValidation.parseAlarmOffsets(arguments)
        if due != nil || clearDueDate {
            try ReminderRelativeAlarms.check(alarmOffsets, due: ReminderRelativeAlarms.dueState(requested: due, clearDue: clearDueDate, existing: nil))
        }

        // Determine final notes:
        // If user provides notes, use their notes as the base (replacing existing notes content)
        // If user provides tags or clear_tags, merge tags with existing or new notes
        var finalNotes: String? = nil
        let hasNotesChange = userNotes != nil
        let hasTagChange = newTags != nil || clearTags

        if hasNotesChange || hasTagChange {
            // Need to read existing reminder to get current notes for tag merging
            let existingReminder = try await reminderWriteSource.getReminder(identifier: reminderId)
            let baseNotes: String?
            if hasNotesChange {
                // User is replacing notes content; use their new notes as base
                baseNotes = userNotes
            } else {
                // Keep existing notes content (without old tags)
                let (cleanExisting, _) = extractTags(from: existingReminder.notes)
                baseNotes = cleanExisting
            }

            if clearTags {
                finalNotes = baseNotes
            } else if let tags = newTags {
                finalNotes = buildNotesWithTags(notes: baseNotes, tags: tags)
            } else if hasNotesChange {
                // User changed notes but not tags — preserve existing tags
                let (_, existingTags) = extractTags(from: existingReminder.notes)
                finalNotes = buildNotesWithTags(notes: baseNotes, tags: existingTags)
            }
        }

        let update = try await reminderWriteSource.updateReminder(ReminderUpdateRequest(
            identifier: reminderId,
            title: title,
            notes: finalNotes,
            due: due,
            priority: priority,
            calendarName: calendarName,
            calendarSource: calendarSource,
            calendarID: calendarID,
            locationTrigger: locationTrigger,
            clearLocationTrigger: clearLocationTrigger,
            clearDueDate: clearDueDate,
            realignToDue: realignToDue,
            alarmOffsets: alarmOffsets,
            recurrenceRule: recurrenceRule,
            clearRecurrence: clearRecurrence
        ))

        var response: [String: Any] = ["action": "updated", "title": update.reminder.title ?? ""]
        if let alarmOffsets {
            response.merge(Self.storedAlarmFields(requested: alarmOffsets, stored: update.storedRelativeAlarms,
                                                  listShowsAlarmTime: update.listShowsAlarmTime)) { $1 }
        }
        if let leftover = update.leftoverAlarmsNote { Self.appendAlarmNote(leftover, to: &response) }   // PR #415 verify round 1
        // PR #438 verify: a due change on a reminder that keeps its alarms is what #433 explains.
        if alarmOffsets == nil, update.listShowsAlarmTime { Self.appendAlarmNote(ReminderRelativeAlarms.alarmDisplayNote, to: &response) }
        // #354: the rule and the due read back off the saved reminder; a note when the due is off the rule's days.
        if let recurrence = update.recurrence {
            if recurrence.confirmed {
                response.merge(reminderMetadata(hasRecurrence: recurrence.hasRecurrence, rules: recurrence.rules, due: recurrence.due)) { $1 }
                if let note = recurrence.offRuleNote { response["recurrence_note"] = note }
            } else {
                // PR #420 verify round 1: not re-read after the save, so nothing is reported as stored.
                response["recurrence_read_back"] = false
                response["recurrence_read_back_note"] = ReminderRecurrenceWrite.unconfirmedNote   // round 2: its own key
            }
        }
        // #268: the identifier after the save (a move to another account's list may change it).
        response.merge(UpdatedIdentifier.responseFields(input: reminderId, saved: update.reminder.calendarItemIdentifier)) { $1 }
        // #227: what moved with the due date (start date, absolute-date alarms); #235: whether
        // they agree with it, also for a call with only realign_to_due.
        if let sync = update.dateSync { response["date_sync"] = sync.dictionary }
        if case .day? = due, let removed = update.dateSync?.absoluteAlarmsRemoved, removed > 0 {
            response["note"] = Self.dateOnlyAlarmRemovalNote(removed)
        }
        return try actionResult(response)
    }

    /// #267 (PR #298 verify round 2): a date-only update that removed absolute-date alarms says so
    /// in words, and how to get them back (the undo history lives in this process).
    static func dateOnlyAlarmRemovalNote(_ removed: Int) -> String {
        "Made date-only: removed \(removed) absolute-date alarm\(removed == 1 ? "" : "s"), because Reminders.app would go on showing an alarm's time. undo restores \(removed == 1 ? "it" : "them") while this server is running, if the reminder has not been changed since."
    }

    /// #267 (PR #298 verify round 2): a bare-date create skipped as a duplicate of a reminder with a
    /// time (what a bare date was stored as before #267) says the existing one was left as it is.
    static func dateOnlyDuplicateNote(due: ReminderDueInput?, result: EventKitManager.CreateReminderResult) -> String? {
        guard case .day? = due, result.isDuplicate, result.duplicateHasTime else { return nil }
        return "The existing reminder with this title has a time on that day and was left as it is. To make it date-only, call update_reminder with this bare date."
    }

    private func handleCompleteReminder(arguments: [String: Value]) async throws -> String {
        guard let reminderId = arguments["reminder_id"]?.stringValue else {
            throw ToolError.invalidParameter("reminder_id is required")
        }
        // BREAKING (see CHANGELOG): a non-boolean `completed` is rejected before
        // any write. Omitted or JSON null still means complete.
        let completed = try InputValidation.requireOptionalBool(arguments, key: "completed") ?? true
        let result = try await reminderCompletionSource.completeReminder(identifier: reminderId, completed: completed)
        return try actionResult(result.dictionary)
    }

    private func handleDeleteReminder(arguments: [String: Value]) async throws -> String {
        guard let reminderId = arguments["reminder_id"]?.stringValue else {
            throw ToolError.invalidParameter("reminder_id is required")
        }

        try await eventKitManager.deleteReminder(identifier: reminderId)
        return try actionResult(["action": "deleted", "id": reminderId])
    }

    private func handleUpdateCalendar(arguments: [String: Value]) async throws -> String {
        guard let id = arguments["id"]?.stringValue else {
            throw ToolError.invalidParameter("id is required")
        }

        let title = arguments["title"]?.stringValue
        let color = arguments["color"]?.stringValue

        if title == nil && color == nil {
            throw ToolError.invalidParameter("At least one of 'title' or 'color' must be provided")
        }

        if let title { try InputValidation.validateCalendarTitle(title) }

        let calendar = try await calendarWriteSource.writeCalendarUpdate(identifier: id, title: title, color: color)

        return try actionResult(["action": "updated", "calendar": calendar.title, "id": calendar.identifier])
    }

    private func handleSearchReminders(arguments: [String: Value]) async throws -> String {
        var keywords: [String] = []

        if let keywordsArray = arguments["keywords"]?.arrayValue {
            keywords = keywordsArray.compactMap { $0.stringValue }
        } else if let keyword = arguments["keyword"]?.stringValue {
            keywords = [keyword]
        }

        let tagFilter = arguments["tag"]?.stringValue

        if keywords.isEmpty && tagFilter == nil {
            throw ToolError.invalidParameter("Either 'keyword', 'keywords', or 'tag' is required")
        }

        let matchMode = arguments["match_mode"]?.stringValue ?? "any"
        // #29 extension: handleSearchReminders had the same silent-widen bug
        // as handleListReminders / handleListReminderTags — searchReminders
        // primitive only resolves calendars when calendarName is non-nil, so
        // calendar_source alone was silently widening the search to all lists.
        // Apply the same ReminderCleanup guards for API consistency.
        let list = try ReminderCleanup.listSelection(arguments)
        let completed = try InputValidation.requireOptionalBool(arguments, key: "completed")
        // #107 B1: add limit parameter to align search_reminders with search_events.
        // Uses requireOptionalLimit (cap=10000) — same defense-in-depth as search_events.
        let limit = try InputValidation.requireOptionalLimit(arguments)

        let page = try await reminderReadSource.searchReminderPage(
            keywords: keywords, matchMode: matchMode, calendarName: list.name,
            calendarSource: list.source, calendarID: list.id, completed: completed,
            query: ReminderPageQuery(tag: tagFilter, limit: limit))
        let reminders = page.reminders
        let totalCount = page.totalAfterFilter

        let result = reminders.map { [self] reminder -> [String: Any] in
            let (cleanNotes, tags) = extractTags(from: reminder.notes)
            var dict: [String: Any] = [
                "id": reminder.calendarItemIdentifier,
                "title": reminder.title ?? "",
                "is_completed": reminder.isCompleted,
                "priority": reminder.priority,
                "calendar": reminder.calendar.title,
                "timezone": TimeZone.current.identifier
            ]
            if let notes = cleanNotes { dict["notes"] = notes }
            if !tags.isEmpty { dict["tags"] = tags }
            if let dueDate = ReminderDueReading.displayInstant(reminder.dueDateComponents, zone: .current) {
                dict["due_date"] = dateFormatter.string(from: dueDate)
                dict["due_date_local"] = localDateFormatter.string(from: dueDate)
            }
            if let completionDate = reminder.completionDate {
                dict["completion_date"] = dateFormatter.string(from: completionDate)
                dict["completion_date_local"] = localDateFormatter.string(from: completionDate)
            }
            if let trigger = reminder.locationTrigger { dict["location_trigger"] = trigger.dictionary }
            dict.merge(reminderScheduleFields(reminder)) { _, new in new }
            dict.merge(reminder.recurrenceMetadata) { _, new in new }
            return dict
        }

        var response: [String: Any] = [
            "match_mode": matchMode,
            "reminder_count": totalCount,
            "reminders": result
        ]
        if !keywords.isEmpty { response["keywords"] = keywords }
        if let tagFilter = tagFilter { response["tag_filter"] = tagFilter }
        // #107: echo back limit when caller specified one (mirror search_events L2211).
        if let limit = limit { response["limit"] = limit }
        return try formatJSON(response)
    }

    /// #441: the keys a `create_reminders_batch` row may have; the handler reads exactly these and
    /// refuses a row with any other.
    static let reminderBatchRowKeys = ["title", "notes", "due_date", "priority", "calendar_name", "calendar_source", "calendar_id", "tags", "alarms_minutes_offsets"]

    private func handleCreateRemindersBatch(arguments: [String: Value]) async throws -> String {
        guard let remindersArray = arguments["reminders"]?.arrayValue else {
            throw ToolError.invalidParameter("reminders array is required")
        }

        var results: [[String: Any]] = []

        for (index, reminderValue) in remindersArray.enumerated() {
            guard let reminderDict = reminderValue.objectValue else {
                results.append(["index": index, "success": false, "error": "Invalid reminder format"])
                continue
            }

            // #441: a key that is not read is dropped, so `recurrence` made a one-off reminder and a
            // misspelled `due_date` one with no due date. Checked first, so a misspelled `title` is
            // named as a key. The key is not echoed (#37).
            guard Set(reminderDict.keys).isSubset(of: Self.reminderBatchRowKeys) else {
                let keys = Self.reminderBatchRowKeys
                let message = "Row \(index) accepts only \(keys.dropLast().joined(separator: ", ")) and \(keys[keys.count - 1]); another key was given. For recurrence or location_trigger, use create_reminder. Nothing was written for this row."
                results.append(["index": index, "success": false, "error": message])
                continue
            }

            // #448: a numeric due_date or a bare-string tags read as absent.
            if let problem = ToolArgumentCheck.rowProblem(tool: "create_reminders_batch", rowsKey: "reminders", row: reminderDict, index: index, checksKeys: false) {
                results.append(["index": index, "success": false, "error": problem])
                continue
            }

            guard let title = reminderDict["title"]?.stringValue else {
                results.append(["index": index, "success": false, "error": "title is required"])
                continue
            }

            do {
                let batchUserNotes = reminderDict["notes"]?.stringValue
                try InputValidation.validateReminderTextInput(title: title, notes: batchUserNotes)

                let batchDue = try reminderDict["due_date"]?.stringValue.map { try parseReminderDue($0) }
                let batchTags = reminderDict["tags"]?.arrayValue?.compactMap { $0.stringValue } ?? []
                let batchNotes = buildNotesWithTags(notes: batchUserNotes, tags: batchTags)
                // #333: per row, refused for that row only.
                let batchAlarms = try InputValidation.parseAlarmOffsets(reminderDict)
                try ReminderRelativeAlarms.check(batchAlarms, due: ReminderRelativeAlarms.dueState(requested: batchDue, clearDue: false, existing: nil))
                let result = try await reminderWriteSource.createReminder(ReminderCreateRequest(
                    title: title,
                    notes: batchNotes,
                    due: batchDue,
                    priority: try InputValidation.reminderPriority(reminderDict) ?? 0,   // #473: the row fails alone
                    calendarName: reminderDict["calendar_name"]?.stringValue,
                    calendarSource: reminderDict["calendar_source"]?.stringValue,
                    calendarID: reminderDict["calendar_id"]?.stringValue,
                    alarmOffsets: batchAlarms
                ))
                var entry: [String: Any] = [
                    "index": index,
                    "success": true,
                    "reminder_id": result.reminder.calendarItemIdentifier,
                    "title": result.reminder.title ?? title
                ]
                if result.isDuplicate {
                    entry["skipped"] = true
                    if let note = Self.dateOnlyDuplicateNote(due: batchDue, result: result) { entry["note"] = note }
                } else if let dateSync = result.dateSync {
                    entry["date_sync"] = dateSync.dictionary   // #301 / #308: a dated create
                }
                entry.merge(NewObjectSave.responseFields(result.storeDiffers)) { $1 }
                entry.merge(Self.alarmResponseFields(requested: batchAlarms, result: result)) { $1 }
                results.append(entry)
            } catch {
                results.append([
                    "index": index,
                    "success": false,
                    "error": EventKitErrorSanitizer.writeFailureLog(
                        handler: "createRemindersBatch",
                        identifier: "\(index)",
                        error: error
                    )
                ])
            }
        }

        let successCount = results.filter { ($0["success"] as? Bool) == true && ($0["skipped"] as? Bool) != true }.count
        let skippedCount = results.filter { ($0["skipped"] as? Bool) == true }.count
        let failedCount = remindersArray.count - successCount - skippedCount
        var response: [String: Any] = [
            "total": remindersArray.count,
            "succeeded": successCount,
            "failed": failedCount,
            "results": results
        ]
        if skippedCount > 0 {
            response["skipped"] = skippedCount
        }
        return try formatJSON(response)
    }

    private func handleDeleteRemindersBatch(arguments: [String: Value]) async throws -> String {
        guard let reminderIdsArray = arguments["reminder_ids"]?.arrayValue else {
            throw ToolError.invalidParameter("reminder_ids array is required")
        }

        let reminderIds = reminderIdsArray.compactMap { $0.stringValue }
        if reminderIds.isEmpty {
            throw ToolError.invalidParameter("reminder_ids must contain at least one reminder ID")
        }

        let result = try await reminderCleanupSource.deleteRemindersBatch(identifiers: reminderIds, onlyCompleted: false)

        var response: [String: Any] = [
            "total": reminderIds.count,
            "succeeded": result.successCount,
            "failed": result.failedCount
        ]

        if !result.failures.isEmpty {
            response["failures"] = result.failures.map { failure -> [String: String] in
                ["reminder_id": failure.identifier, "error": failure.error]
            }
        }

        return try formatJSON(response)
    }

    // MARK: - Tag Handlers

    private func handleListReminderTags(arguments: [String: Value]) async throws -> String {
        // #29: same scope-invariant enforcement as handleListReminders — see there for rationale.
        let list = try ReminderCleanup.listSelection(arguments)
        let includeCompleted = try InputValidation.requireOptionalBool(arguments, key: "include_completed") ?? false

        let completed: Bool? = includeCompleted ? nil : false

        // #203: through the read seam, like list_reminders / search_reminders —
        // value copies made inside the manager actor; no raw EKReminder escapes.
        let reminders = try await reminderReadSource.listReminderSnapshots(
            completed: completed,
            calendarName: list.name,
            calendarSource: list.source,
            calendarID: list.id
        )

        // Collect all tags with counts
        var tagCounts: [String: Int] = [:]
        for reminder in reminders {
            let (_, tags) = extractTags(from: reminder.notes)
            for tag in tags {
                tagCounts[tag, default: 0] += 1
            }
        }

        // Sort by count (descending), then alphabetically
        let sortedTags = tagCounts.sorted { lhs, rhs in
            if lhs.value != rhs.value { return lhs.value > rhs.value }
            return lhs.key < rhs.key
        }

        let tagList = sortedTags.map { ["tag": $0.key, "count": $0.value] as [String: Any] }

        let response: [String: Any] = [
            "total_tags": tagCounts.count,
            "total_reminders_scanned": reminders.count,
            "include_completed": includeCompleted,
            "tags": tagList
        ]
        return try formatJSON(response)
    }

    private func handleCleanupCompletedReminders(arguments: [String: Value]) async throws -> String {
        let dryRun = try InputValidation.requireOptionalBool(arguments, key: "dry_run") ?? true

        // #28 binding mode: caller supplied exact reminder_ids. Skip the
        // list/dedupe/slice pipeline entirely — we act on the caller's list
        // verbatim (still deduped for math-consistency with R2-F2). Filter
        // parameters are ignored in this mode per tool description.
        let uniqueIdentifiers: [String]
        let total: Int
        let limit: Int
        let mode: String
        if let raw = arguments["reminder_ids"] {
            guard let array = raw.arrayValue else {
                throw ToolError.invalidParameter("reminder_ids must be an array of strings")
            }
            var seen = Set<String>()
            var parsed: [String] = []
            for (idx, v) in array.enumerated() {
                guard let s = v.stringValue else {
                    throw ToolError.invalidParameter("reminder_ids[\(idx)] must be a string")
                }
                guard !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    throw ToolError.invalidParameter("reminder_ids[\(idx)] must not be empty")
                }
                if seen.insert(s).inserted { parsed.append(s) }
            }
            uniqueIdentifiers = parsed
            total = parsed.count
            limit = parsed.count
            mode = "binding"
        } else {
            // Filter mode — original flow.
            //
            // R2-F1: parse filter keys with strict type checking BEFORE any
            // other work. `Value.stringValue` returns nil for non-.string
            // cases, so a naive `.stringValue` coercion on
            // `{"calendar_source": 123}` would silently set calendarSource=nil
            // and slip past the F1 guard — widening a destructive tool to all
            // accounts. Reject malformed types at the boundary.
            // F1: a calendar_source without a (non-empty) calendar_name or a calendar_id is refused too
            // (R2-F3 strengthened this to refuse empty and whitespace names).
            let list = try ReminderCleanup.listSelection(arguments)
            let parsedLimit = try InputValidation.requireIntIfPresent(arguments, key: "limit", default: 1000)

            guard parsedLimit > 0 else {
                throw ToolError.invalidParameter("limit must be greater than zero")
            }

            // #31: dispatched through the injected `reminderCleanupSource`
            // (protocol-typed) rather than `eventKitManager` (concrete)
            // so tests can substitute a fake. `listCompletedReminderIdentifiers`
            // projects [EKReminder] → [String] so the fake doesn't have to
            // fabricate EKReminder instances.
            let completedIdentifiers = try await reminderCleanupSource.listCompletedReminderIdentifiers(
                calendarName: list.name,
                calendarSource: list.source,
                calendarID: list.id
            )

            // F2 dedupe.
            uniqueIdentifiers = Array(Set(completedIdentifiers))
            total = uniqueIdentifiers.count
            limit = parsedLimit
            mode = "filter"
        }

        // F4 limit cap. Order is non-deterministic after Set round-trip —
        // intentional for filter mode (caller re-invokes to drain). In
        // binding mode limit == total so prefix is a no-op.
        let identifiers = Array(uniqueIdentifiers.prefix(limit))
        let remaining = max(0, uniqueIdentifiers.count - identifiers.count)

        if dryRun {
            // F3: only return reminder_id. Titles and calendar names are
            // attacker-controllable and handler is excluded from
            // UntrustedContentWrapper.readTools. Callers needing titles pipe
            // through list_reminders (wrapped).
            let preview: [[String: Any]] = identifiers.map { ["reminder_id": $0] }
            var response: [String: Any] = [
                "dry_run": true,
                "mode": mode,
                "total": total,
                "reminders_to_delete": preview,
                "remaining": remaining,
                "message": total == 0
                    ? (mode == "binding" ? "reminder_ids was empty." : "No completed reminders match the filter.")
                    : (remaining > 0
                        ? "Previewing first \(identifiers.count) of \(total). Re-invoke to see the rest, or set dry_run=false to delete this batch."
                        : (mode == "binding"
                            ? "Set dry_run=false to delete these \(total) reminders."
                            : "Set dry_run=false to execute deletion."))
            ]
            response["deleted_count"] = 0
            response["deleted_ids"] = [] as [String]
            response["failures"] = [] as [[String: String]]
            return try formatJSON(response)
        }

        if identifiers.isEmpty {
            let response: [String: Any] = [
                "dry_run": false,
                "mode": mode,
                "total": 0,
                "deleted_count": 0,
                "deleted_ids": [] as [String],
                "failures": [] as [[String: String]],
                "remaining": 0,
                "message": mode == "binding" ? "reminder_ids was empty." : "No completed reminders matched."
            ]
            return try formatJSON(response)
        }

        // #28 F1: in binding mode, enforce the "only completed" invariant the
        // tool schema promises. Filter mode always starts from
        // listReminders(completed: true) so every candidate is already
        // completed when we dispatch; no need to re-check there.
        // #31: dispatched via `reminderCleanupSource` (protocol-typed) for
        // testability.
        let onlyCompleted = (mode == "binding")
        let result = try await reminderCleanupSource.deleteRemindersBatch(
            identifiers: identifiers,
            onlyCompleted: onlyCompleted
        )
        let failedSet = Set(result.failures.map { $0.identifier })
        let deletedIds = identifiers.filter { !failedSet.contains($0) }
        let failures: [[String: String]] = result.failures.map { ["reminder_id": $0.identifier, "error": $0.error] }

        let response: [String: Any] = [
            "dry_run": false,
            "mode": mode,
            "total": total,
            "deleted_count": result.successCount,
            "deleted_ids": deletedIds,
            "failures": failures,
            "remaining": remaining
        ]
        return try formatJSON(response)
    }

    // MARK: - New Feature Handlers

    /// Feature 2: Search events by keyword(s)
    private func handleSearchEvents(arguments: [String: Value]) async throws -> String {
        // Support both single keyword and multiple keywords
        var keywords: [String] = []

        if let keywordsArray = arguments["keywords"]?.arrayValue {
            keywords = keywordsArray.compactMap { $0.stringValue }
        } else if let keyword = arguments["keyword"]?.stringValue {
            keywords = [keyword]
        }

        if keywords.isEmpty {
            throw ToolError.invalidParameter("Either 'keyword' or 'keywords' is required")
        }

        let matchMode = arguments["match_mode"]?.stringValue ?? "any"
        let userStartDate: Date? = try arguments["start_date"]?.stringValue.map { try parseFlexibleDate($0) }
        let userEndDate: Date? = try arguments["end_date"]?.stringValue.map { try parseFlexibleDate($0) }
        let calendarName = arguments["calendar_name"]?.stringValue
        let calendarSource = arguments["calendar_source"]?.stringValue
        let calendarID = arguments["calendar_id"]?.stringValue   // #604
        let limit = try InputValidation.requireOptionalLimit(arguments)
        let detailLevel = try InputValidation.validateDetailLevel(arguments)
        let displayTimezone = try InputValidation.parseDisplayTimezone(arguments)
        let fields = try InputValidation.parseFieldsFilter(arguments)

        // Compute effective search range (same defaults as EventKitManager)
        let now = Date()
        let defaults = EventRangeQuery.defaultSearchRange(now: now)
        let effectiveStart = userStartDate ?? defaults.start
        let effectiveEnd = userEndDate ?? defaults.end

        // Apply limit. #332: this tool has no sort, so any cut, a caller's limit or the default,
        // keeps the rows closest to today and the answer says so. PR #495 round 1: the cut runs on
        // the manager's actor over light keys, and only the kept rows are copied whole.
        let searched = EventRangeQuery.Span(start: effectiveStart, end: effectiveEnd)
        let picked = try await eventRangeReadSource.searchEventValues(
            keywords: keywords,
            matchMode: matchMode,
            startDate: effectiveStart,
            endDate: effectiveEnd,
            calendarName: calendarName,
            calendarSource: calendarSource,
            calendarID: calendarID
        ) { keys -> (keep: [Int], info: (totalCount: Int, defaultLimit: Int?)) in
            let (rows, defaultLimit) = EventRangeQuery.boundedNearNow(keys, requested: limit, searched: searched,
                                                                      now: now, start: { $0.start })
            return (rows.map(\.index), (keys.count, defaultLimit))
        }
        let rows = picked.values
        let (totalCount, defaultLimit) = picked.info

        let result = rows.map { formatEventDict($0, detailLevel: detailLevel, displayTimezone: displayTimezone, fields: fields) }

        var response: [String: Any] = [
            "keywords": keywords,
            "match_mode": matchMode,
            "event_count": totalCount,
            "searched_range": [
                "start": dateFormatter.string(from: effectiveStart),
                "start_local": formatLocal(effectiveStart, in: displayTimezone),
                "end": dateFormatter.string(from: effectiveEnd),
                "end_local": formatLocal(effectiveEnd, in: displayTimezone),
                "is_default_range": userStartDate == nil || userEndDate == nil
            ] as [String: Any],
            "events": result
        ]
        if let limit = limit { response["limit"] = limit }
        if rows.count < totalCount {
            response["truncated"] = true
            response["truncation_note"] = EventRangeQuery.nearestNote(kept: rows.count, total: totalCount)
        }
        if let defaultLimit { response["default_limit"] = defaultLimit }
        // F3 (#101): echo the raw user input ("UTC" stays "UTC") rather than
        // displayTimezone.identifier (Foundation normalizes UTC to GMT).
        if displayTimezone != nil,
           let raw = arguments["display_timezone"]?.stringValue {
            response["display_timezone"] = raw
        }
        return try formatJSON(response)
    }

    /// Feature 3: List events with quick time range
    private func handleListEventsQuick(arguments: [String: Value]) async throws -> String {
        guard let range = arguments["range"]?.stringValue else {
            throw ToolError.invalidParameter("range is required")
        }

        let weekStartsOn = arguments["week_starts_on"]?.stringValue ?? "system"
        let (startDate, endDate, effectiveWeekStart) = getDateRange(for: range, weekStartsOn: weekStartsOn)
        let calendarName = arguments["calendar_name"]?.stringValue
        let calendarSource = arguments["calendar_source"]?.stringValue
        let calendarID = arguments["calendar_id"]?.stringValue   // #604
        let limit = try InputValidation.requireOptionalLimit(arguments)
        let detailLevel = try InputValidation.validateDetailLevel(arguments)
        let displayTimezone = try InputValidation.parseDisplayTimezone(arguments)
        let fields = try InputValidation.parseFieldsFilter(arguments)

        // #490: through the range seam, as values copied on the manager's actor.
        // Apply limit. PR #495 round 1: on the manager's actor, over light keys.
        let picked = try await eventRangeReadSource.listEventValues(
            startDate: startDate,
            endDate: endDate,
            calendarName: calendarName,
            calendarSource: calendarSource,
            calendarID: calendarID
        ) { keys -> (keep: [Int], info: Int) in
            let kept = limit.map { Array(keys.prefix($0)) } ?? keys
            return (kept.map(\.index), keys.count)
        }
        let events = picked.values
        let totalCount = picked.info

        let result = events.map { formatEventDict($0, detailLevel: detailLevel, displayTimezone: displayTimezone, fields: fields) }

        // Include the computed date range in response.
        //
        // M4: envelope `timezone` field echoes display_timezone when set
        // — `*_local` fields are rendered in *that* zone, not system tz, so
        // the envelope must agree. Pure helper to keep choice unit-testable.
        var response: [String: Any] = [
            "range": range,
            "start_date": dateFormatter.string(from: startDate),
            "start_date_local": formatLocal(startDate, in: displayTimezone),
            "end_date": dateFormatter.string(from: endDate),
            "end_date_local": formatLocal(endDate, in: displayTimezone),
            "timezone": InputValidation.envelopeTimezoneIdentifier(
                requestedDisplayTimezone: displayTimezone != nil ? arguments["display_timezone"]?.stringValue : nil
            ),
            "event_count": totalCount,
            "events": result
        ]
        // Include week_starts_on info for this_week/next_week ranges
        if range == "this_week" || range == "next_week" {
            response["week_starts_on"] = effectiveWeekStart
        }
        if let limit = limit { response["limit"] = limit }
        // F3 (#101): echo the raw user input ("UTC" stays "UTC") rather than
        // displayTimezone.identifier (Foundation normalizes UTC to GMT).
        if displayTimezone != nil,
           let raw = arguments["display_timezone"]?.stringValue {
            response["display_timezone"] = raw
        }
        return try formatJSON(response)
    }

    /// #590: a title and the calendar a batch row was written to, searched once for similar events.
    /// #618: `==` compares the title and the calendar's identifier only. Do not give this type a
    /// synthesized `Hashable`: it would hash `calendarTitle` too and disagree with `==`.
    private struct SimilarSearch: Equatable {
        let title: String
        let calendarIdentifier: String
        /// #591: the calendar's name, for a failed search's entry; the first row's, as the name is not
        /// part of what makes a search distinct (a rename between rows, or a missing name, must not
        /// search the same calendar twice, #590). #618: the name and the identifier are read off the
        /// same calendar object (`EventWriteValue.init`), and an `EKCalendar` always has a title, so a
        /// searched row without a name (the `?? ""` below) is a state only a test double makes.
        let calendarTitle: String

        static func == (lhs: SimilarSearch, rhs: SimilarSearch) -> Bool {
            lhs.title == rhs.title && lhs.calendarIdentifier == rhs.calendarIdentifier
        }
    }

    /// Feature 4: Create multiple events at once
    private func handleCreateEventsBatch(arguments: [String: Value]) async throws -> String {
        guard let eventsArray = arguments["events"]?.arrayValue else {
            throw ToolError.invalidParameter("events array is required")
        }

        var results: [[String: Any]] = []
        // #590: one similar-events search per distinct title and calendar of the rows written, in order.
        var similarSearches: [SimilarSearch] = []
        // The events the rows wrote or matched (their own and the answered identifiers), left out
        // of the search before its limit, so the batch's own events take no place in the hints.
        var writtenIds: Set<String> = []

        for (index, eventValue) in eventsArray.enumerated() {
            guard let eventDict = eventValue.objectValue else {
                results.append(["index": index, "success": false, "error": "Invalid event format"])
                continue
            }
            // #448: a misspelled timezone read naive times in the host zone. Only this row fails.
            if let problem = ToolArgumentCheck.rowProblem(tool: "create_events_batch", rowsKey: "events", row: eventDict, index: index, checksKeys: true) {
                results.append(["index": index, "success": false, "error": problem])
                continue
            }

            guard let title = eventDict["title"]?.stringValue else {
                results.append(["index": index, "success": false, "error": "title is required"])
                continue
            }
            // Parse timezone first so naive datetimes use event timezone
            let batchTimezone: TimeZone?
            do {
                batchTimezone = try parseTimezone(from: eventDict)
            } catch {
                results.append([
                    "index": index,
                    "success": false,
                    "error": EventKitErrorSanitizer.writeFailureLog(
                        handler: "createEventsBatch",
                        identifier: "\(index)",
                        error: error
                    )
                ])
                continue
            }

            guard let startStr = eventDict["start_time"]?.stringValue else {
                results.append(["index": index, "success": false, "error": "start_time is required"])
                continue
            }
            let allowSkippedMidnight = eventDict["all_day"] == .bool(true) && batchTimezone == nil
            let startDate: Date
            do {
                startDate = try parseFlexibleDate(startStr, defaultTimezone: batchTimezone, allowSkippedMidnight: allowSkippedMidnight)
            } catch {
                results.append([
                    "index": index,
                    "success": false,
                    "error": EventKitErrorSanitizer.writeFailureLog(
                        handler: "createEventsBatch",
                        identifier: "\(index)",
                        error: error
                    )
                ])
                continue
            }
            guard let endStr = eventDict["end_time"]?.stringValue else {
                results.append(["index": index, "success": false, "error": "end_time is required"])
                continue
            }
            let endDate: Date
            do {
                endDate = try parseFlexibleDate(endStr, defaultTimezone: batchTimezone, allowSkippedMidnight: allowSkippedMidnight)
            } catch {
                results.append([
                    "index": index,
                    "success": false,
                    "error": EventKitErrorSanitizer.writeFailureLog(
                        handler: "createEventsBatch",
                        identifier: "\(index)",
                        error: error
                    )
                ])
                continue
            }

            do {
                // #207: strict boolean per item, reported like every other per-item error.
                let itemAllDay: Bool
                do {
                    itemAllDay = try InputValidation.requireOptionalBool(eventDict, key: "all_day") ?? false
                } catch {
                    results.append([
                        "index": index,
                        "success": false,
                        "error": EventKitErrorSanitizer.writeFailureLog(
                            handler: "createEventsBatch",
                            identifier: "\(index)",
                            error: error
                        )
                    ])
                    continue
                }
                try rejectAllDayTimezoneConflict(allDay: itemAllDay, timezone: batchTimezone)   // #190
                // Parse recurrence and structured location from batch item
                let batchRecurrence = try parseRecurrenceRule(from: eventDict, defaultTimezone: batchTimezone, allowsExclusions: true)
                let batchStructuredLocation = try parseStructuredLocation(from: eventDict)
                let batchAvailability = try EventAvailabilityInput.parse(eventDict)   // #657: fails this row only
                let batchTravelTime = try EventTravelTime.parse(eventDict)   // #628: fails this row only

                let batchNotes = eventDict["notes"]?.stringValue
                let batchLocation = eventDict["location"]?.stringValue
                try InputValidation.validateEventTextInput(title: title, notes: batchNotes, location: batchLocation, url: nil)

                let result = try await eventWriteSource.createEventValue(EventCreateRequest(
                    title: title,
                    startDate: startDate,
                    endDate: endDate,
                    notes: batchNotes,
                    location: batchLocation,
                    url: nil,
                    calendarName: eventDict["calendar_name"]?.stringValue,
                    calendarSource: eventDict["calendar_source"]?.stringValue,
                    calendarID: eventDict["calendar_id"]?.stringValue,
                    isAllDay: itemAllDay,
                    alarmOffsets: nil,
                    recurrenceRule: batchRecurrence,
                    structuredLocation: batchStructuredLocation,
                    timezone: batchTimezone,
                    availability: batchAvailability,
                    travelTimeMinutes: batchTravelTime
                ))
                var entry: [String: Any] = [
                    "index": index,
                    "success": true,
                    "event_id": result.answeredIdentifier ?? "",
                    "title": result.event.title ?? title
                ]
                if result.isDuplicate {
                    entry["skipped"] = true
                }
                entry.merge(EventAvailabilityInput.responseFields(
                    requested: batchAvailability, saved: result.existingSeriesIdentifier == nil ? result.event.availability : nil,
                    skipped: result.isDuplicate, supported: result.event.availabilitySupported)) { $1 }   // #657
                entry.merge(EventTravelTime.responseFields(
                    requested: batchTravelTime, saved: result.existingSeriesIdentifier == nil ? result.event.travelTimeMinutes : nil,
                    skipped: result.isDuplicate)) { $1 }   // #628
                // #182 — per-item deterministic exclusion reporting (congruent for
                // created AND skipped items, including [] — verify finding #12).
                if let excluded = batchRecurrence?.excludedOccurrenceDates {
                    entry["excluded_occurrence_dates"] = excluded.map { EventKitManager.formatExclusionDay($0, timezone: batchTimezone) }
                    entry["exclusion_count"] = excluded.count
                }
                // #372: per item, for created and skipped items alike.
                if itemAllDay {
                    let host = Calendar.gregorian(in: .current)
                    entry.merge(AllDayOffsetWarning.responseFields(
                        AllDayOffsetWarning.warnings(start: startDate, startText: startStr, end: endDate, endText: endStr, host: host),
                        hostZone: host.timeZone, skipped: result.isDuplicate)) { $1 }
                }
                results.append(entry)
                if let own = result.event.eventIdentifier { writtenIds.insert(own) }
                if let answered = result.answeredIdentifier { writtenIds.insert(answered) }
                // #590: the similar-events search reads only this row's calendar.
                if let calendar = result.event.calendarIdentifier, !calendar.isEmpty {
                    let search = SimilarSearch(title: title, calendarIdentifier: calendar, calendarTitle: result.event.calendarTitle ?? "")
                    if !similarSearches.contains(search) { similarSearches.append(search) }
                }
            } catch {
                results.append([
                    "index": index,
                    "success": false,
                    "error": EventKitErrorSanitizer.writeFailureLog(
                        handler: "createEventsBatch",
                        identifier: "\(index)",
                        error: error
                    )
                ])
            }
        }

        let successCount = results.filter { ($0["success"] as? Bool) == true && ($0["skipped"] as? Bool) != true }.count
        let skippedCount = results.filter { ($0["skipped"] as? Bool) == true }.count
        let failedCount = eventsArray.count - successCount - skippedCount
        var response: [String: Any] = [
            "total": eventsArray.count,
            "succeeded": successCount,
            "failed": failedCount,
            "results": results
        ]
        if skippedCount > 0 {
            response["skipped"] = skippedCount
        }

        // Find similar existing events for the rows written, each in its own calendar only (#590: the
        // search read every calendar). A row that failed has no calendar and is not searched.
        // Failures here are advisory-only — they don't affect batch success —
        // but must be visible so callers know the hint is incomplete rather
        // than treating an error as "no similar events exist".
        var similarHints: [[String: Any]] = []
        // #591 (decisions on #592): one entry per failed (title, calendar) search, so a title that fails
        // in two calendars keeps both errors (it was an object keyed by title, which kept one); the
        // calendar's name as `calendar`, as every other `calendar` key, and its identifier as
        // `calendar_id`, which tells two same-named calendars apart.
        var similarLookupErrors: [[String: Any]] = []
        for search in similarSearches {
            let title = search.title
            do {
                let similar = try await eventWriteSource.similarEventValues(title: title, calendarIdentifier: search.calendarIdentifier, excluding: writtenIds, limit: 3)
                for event in similar {
                    similarHints.append([
                        "matched_title": title,
                        "existing_title": event.title ?? "",
                        "existing_calendar": event.calendarTitle,
                        "existing_date": dateFormatter.string(from: event.startDate),
                        "existing_date_local": localDateFormatter.string(from: event.startDate)
                    ])
                }
            } catch {
                similarLookupErrors.append([
                    "title": title,
                    "calendar": search.calendarTitle,
                    "calendar_id": search.calendarIdentifier,
                    "error": EventKitErrorSanitizer.writeFailureLog(handler: "findSimilarEvents", identifier: title, error: error)
                ])
            }
        }
        if !similarHints.isEmpty {
            response["similar_events"] = similarHints
        }
        if !similarLookupErrors.isEmpty {
            response["similar_events_errors"] = similarLookupErrors
        }

        return try formatJSON(response)
    }

    /// Feature 5: Check for conflicting events
    private func handleCheckConflicts(arguments: [String: Value]) async throws -> String {
        guard let startStr = arguments["start_time"]?.stringValue else {
            throw ToolError.invalidParameter("start_time is required")
        }
        let startDate = try parseFlexibleDate(startStr)
        guard let endStr = arguments["end_time"]?.stringValue else {
            throw ToolError.invalidParameter("end_time is required")
        }
        let endDate = try parseFlexibleDate(endStr)

        let calendarName = arguments["calendar_name"]?.stringValue
        let calendarSource = arguments["calendar_source"]?.stringValue
        let calendarID = arguments["calendar_id"]?.stringValue   // #604
        let excludeEventId = arguments["exclude_event_id"]?.stringValue

        // #490: values copied on the manager's actor.
        let conflicts: [EventReadValue]
        do {
            conflicts = try await eventRangeReadSource.checkConflictValues(
                startDate: startDate,
                endDate: endDate,
                calendarName: calendarName,
                calendarSource: calendarSource,
                calendarID: calendarID,
                excludeEventId: excludeEventId
            )
        } catch {
            throw EventRangeQuery.worded(error, for: .conflicts)
        }

        let result = conflicts.map { formatEventDict($0) }

        let response: [String: Any] = [
            "has_conflicts": !conflicts.isEmpty,
            "conflict_count": conflicts.count,
            "check_range": [
                "start": dateFormatter.string(from: startDate),
                "start_local": localDateFormatter.string(from: startDate),
                "end": dateFormatter.string(from: endDate),
                "end_local": localDateFormatter.string(from: endDate)
            ],
            "conflicts": result
        ]
        return try formatJSON(response)
    }

    /// Feature 6: Copy event to another calendar
    private func handleCopyEvent(arguments: [String: Value]) async throws -> String {
        guard let eventId = arguments["event_id"]?.stringValue else {
            throw ToolError.invalidParameter("event_id is required")
        }
        let target = try TargetCalendar(arguments)
        let deleteOriginal = try InputValidation.requireOptionalBool(arguments, key: "delete_original") ?? false

        let newEvent = try await eventCopySource.copyEventValue(
            identifier: eventId,
            toCalendarName: target.name,
            toCalendarSource: target.source,
            toCalendarID: target.id,
            deleteOriginal: deleteOriginal
        )

        // A move to the event's own calendar writes nothing; report that (verify round 2 #5).
        let action = !deleteOriginal ? "copied" : (newEvent.move?.method == .unchanged ? "unchanged" : "moved")
        var response: [String: Any] = ["action": action, "title": newEvent.title ?? "", "new_id": newEvent.eventIdentifier ?? "unknown"]
        response.merge(target.responseFields) { $1 }
        // #226, #435: a move can change the identifier; say whether it did, how the
        // event was moved, and what a fallback copy did not keep (verify #2).
        if let move = newEvent.move {
            response["id_changed"] = move.eventIdentifier != eventId
            response["method"] = move.method.rawValue
            if !move.notCarriedOver.isEmpty { response["not_carried_over"] = move.notCarriedOver }
        } else if !newEvent.notCarriedOver.isEmpty {
            // #272: a plain copy reports what it did not keep too, with the same keys.
            response["not_carried_over"] = newEvent.notCarriedOver
        }
        return try actionResult(response)
    }

    /// Feature 7: Move multiple events to another calendar
    private func handleMoveEventsBatch(arguments: [String: Value]) async throws -> String {
        guard let eventIds = arguments["event_ids"]?.arrayValue else {
            throw ToolError.invalidParameter("event_ids array is required")
        }
        let target = try TargetCalendar(arguments)
        // Every entry must be a string: dropping one would shift occurrence_dates onto the wrong
        // event (verify round 2 #3).
        let ids = try eventIds.map { value -> String in
            guard let id = value.stringValue else {
                throw ToolError.invalidParameter("event_ids entries must be strings")
            }
            return id
        }
        if ids.isEmpty {
            throw ToolError.invalidParameter("event_ids must contain at least one event ID")
        }
        // #226: span ('this' default / 'all') and index-aligned occurrence dates, validated
        // before any write.
        let span = try EventMovePolicy.Span.parse(arguments["span"]?.stringValue)
        var lookupFailures: [Int: EventKitError] = [:]
        var occurrenceDates = [Date?](repeating: nil, count: ids.count)
        if let present = arguments["occurrence_dates"], present != .null {
            // A present but non-array value is rejected, not ignored (verify #10).
            guard let raw = present.arrayValue else {
                throw ToolError.invalidParameter("occurrence_dates must be an array aligned with event_ids")
            }
            guard raw.count == ids.count else {
                throw ToolError.invalidParameter("occurrence_dates must have the same length as event_ids")
            }
            for (index, value) in raw.enumerated() {
                if case .null = value { continue }
                guard let text = value.stringValue else {
                    throw ToolError.invalidParameter("occurrence_dates entries must be date strings or null")
                }
                guard !text.isEmpty else { continue }
                // Date-only values are read in the event's own time zone, as delete_event does,
                // so findOccurrence searches the right day (verify #4); the zone is looked up only
                // for a value without offset (#270 verify).
                let id = ids[index]
                // #288: a failed lookup is about this event, so it fails this row and the others go
                // on. An access error is about every row, and stops the call.
                do {
                    occurrenceDates[index] = try await OccurrenceDateInput.resolve(
                        text, iso: dateFormatter, span: span.rawValue,
                        zoneLookup: { try await self.eventCopySource.eventTimeZone(identifier: id) })
                } catch let error as EventKitError {
                    guard case .eventLookupFailed = error else { throw error }
                    lookupFailures[index] = error
                }
            }
        }

        var results: [[String: Any]] = []

        for (index, eventId) in ids.enumerated() {
            do {
                if let failure = lookupFailures[index] { throw failure }
                let moved = try await eventCopySource.moveEventValue(
                    identifier: eventId,
                    occurrenceDate: occurrenceDates[index],
                    span: span,
                    toCalendarName: target.name,
                    toCalendarSource: target.source,
                    toCalendarID: target.id
                )
                let idChanged = moved.result.eventIdentifier != eventId
                var row: [String: Any] = [
                    "event_id": eventId,
                    "success": true,
                    "method": moved.result.method.rawValue,
                    "id_changed": idChanged,
                    "title": moved.title ?? ""
                ]
                if idChanged { row["new_event_id"] = moved.result.eventIdentifier }
                if !moved.result.notCarriedOver.isEmpty { row["not_carried_over"] = moved.result.notCarriedOver }
                results.append(row)
            } catch {
                results.append([
                    "event_id": eventId,
                    "success": false,
                    "error": EventKitErrorSanitizer.writeFailureLog(
                        handler: "moveEventsBatch",
                        identifier: eventId,
                        error: error
                    )
                ])
            }
        }

        let successCount = results.filter { ($0["success"] as? Bool) == true }.count
        var response: [String: Any] = [
            "total": ids.count,
            "succeeded": successCount,
            "failed": ids.count - successCount,
            "results": results
        ]
        response.merge(target.responseFields) { $1 }
        return try formatJSON(response)
    }

    /// Delete a list of events, handling span="all" by calling deleteEventSeries per event.
    /// items pairs each event ID with its occurrence date (for recurring event resolution).
    private func deleteEventsWithSpan(
        items: [(identifier: String, occurrenceDate: Date?)],
        slots: [Date?]? = nil,
        spanStr: String,
        mode: String,
        extraFields: [String: Any] = [:]
    ) async throws -> String {
        let deleteAll = spanStr == "all"

        if deleteAll {
            // Deduplicate IDs for series deletion (each series only needs one delete).
            // #185 — routed through the manager's batch method so the whole call is
            // ONE undo unit (per-id deleteEventSeries would push N separate entries).
            let uniqueIds = DetachedOccurrenceSpan.occurrenceRowsFirst(items.map(\.identifier))
            let result = try await eventBatchDeletionSource.deleteEventSeriesBatch(
                identifiers: uniqueIds)
            var response: [String: Any] = [
                "dry_run": false,
                "mode": mode,
                "total": uniqueIds.count,
                "succeeded": result.successCount,
                "failed": result.failedCount,
                "span": "all"
            ]
            for (k, v) in extraFields { response[k] = v }
            if !result.failures.isEmpty {
                response["failures"] = result.failures.map { ["event_id": $0.identifier, "error": $0.error] }
            }
            // #436 (PR #465 verify r1): rows that went through the first occurrence, as delete_event
            // reports them; the call's undo leaves them out.
            if !result.throughFirstOccurrence.isEmpty {
                response["through_first_occurrence"] = result.throughFirstOccurrence.map {
                    ["event_id": $0.identifier, "occurrence_id": $0.occurrenceID]
                }
                response["undo_note"] = result.successCount > result.throughFirstOccurrence.count
                    ? Self.batchSeriesDeletedThroughOccurrenceNote : Self.batchOnlySeriesDeletedThroughOccurrenceNote
            }
            // #560 (verify r6 row 2): a recorded row whose undo is refused refuses this call's undo; one note says so,
            // after #436's note on the rows deleted through their first occurrence (which cannot be undone either), so
            // its "restores only the other rows" is followed by why those are not restored.
            if let refusal = result.undoRefusedByCollision {
                let note = Self.batchCollisionRefusedNote(refusal)
                response["undo_note"] = (response["undo_note"] as? String).map { $0 + " " + note } ?? note
            }
            // #539 step 6: per row, beside the call's own undo_note.
            if !result.rulesAloneOnUndo.isEmpty { response["rules_alone_on_undo"] = Self.rulesAloneRows(result.rulesAloneOnUndo) }
            return try formatJSON(response)
        }

        let span: EKSpan = spanStr == "future" ? .futureEvents : .thisEvent
        let result = try await eventBatchDeletionSource.deleteEventsBatch(items: items, span: span, slots: slots)
        var response: [String: Any] = [
            "dry_run": false,
            "mode": mode,
            "total": items.count,
            "succeeded": result.successCount,
            "failed": result.failedCount,
            "span": spanStr
        ]
        // #325: span future items already removed with their series by an earlier item.
        if result.coveredCount > 0 { response["already_removed"] = result.coveredCount }
        // #452 review r1 item 3: rows whose undo refuses this call's undo.
        if !result.followingOccurrencesDeleted.isEmpty {
            response["following_occurrences_deleted"] = result.followingOccurrencesDeleted
            response["undo_note"] = Self.batchFollowingOccurrencesDeletedNote
        }
        // #560 (verify r6 row 2): a recorded row whose undo is refused refuses this call's undo; one note says so, unless
        // the #452 note above already says the call's undo is refused.
        if result.followingOccurrencesDeleted.isEmpty, let refusal = result.undoRefusedByCollision {
            response["undo_note"] = Self.batchCollisionRefusedNote(refusal)
        }
        // #539 step 6: empty when a row above makes the call's undo refuse (`RulesAloneForecast`).
        if !result.rulesAloneOnUndo.isEmpty { response["rules_alone_on_undo"] = Self.rulesAloneRows(result.rulesAloneOnUndo) }
        for (k, v) in extraFields { response[k] = v }
        if !result.failures.isEmpty {
            response["failures"] = result.failures.map { ["event_id": $0.identifier, "error": $0.error] }
        }
        return try formatJSON(response)
    }

    /// Feature 8: Delete multiple events at once (by IDs or by date range)
    private func handleDeleteEventsBatch(arguments: [String: Value]) async throws -> String {
        let dryRun = try InputValidation.requireOptionalBool(arguments, key: "dry_run") ?? true
        let spanStr = arguments["span"]?.stringValue ?? "this"

        // Determine mode: by event_ids or by calendar + date range
        if let eventIdsArray = arguments["event_ids"]?.arrayValue {
            // Mode 1: Delete by event IDs
            let eventIds = eventIdsArray.compactMap { $0.stringValue }
            if eventIds.isEmpty {
                throw ToolError.invalidParameter("event_ids must contain at least one event ID")
            }

            if dryRun {
                // Preview mode: show what would be deleted.
                // #27: drop event.title and event.calendar.title from the
                // preview — both are attacker-controllable (malicious .ics
                // invites, shared-calendar collaborators) and the handler is
                // excluded from UntrustedContentWrapper.readTools. Echoing
                // those raw here would bypass the wrapper boundary just like
                // the original #21 F3 pattern. Callers who need titles pipe
                // through list_events (which IS wrapped).
                //
                // #416: with span all the rows run as in the real call, occurrences' own ids first,
                // and a bare id is judged with the occurrences before it gone, so the preview
                // does not refuse a row the real call deletes.
                let rows = spanStr == "all" ? DetachedOccurrenceSpan.occurrenceRowsFirst(eventIds) : eventIds
                let (preview, callNote) = await previewDeletionRowsAndNote(eventIds, spanStr: spanStr)
                var response: [String: Any] = [
                    "dry_run": true,
                    "mode": "by_event_ids",
                    "total": rows.count,
                    "events_to_delete": preview,
                    "message": "Set dry_run=false to execute deletion. Use list_events for human-readable titles/calendar names."
                ]
                // #452 review r2: rows an earlier row's cut reaches, counted apart from already_removed.
                let covered = preview.filter { $0["covered_by_earlier_row"] as? Bool == true }.count
                if covered > 0 { response["covered_by_earlier_rows"] = covered }
                if let callNote { response["undo_note"] = callNote }
                return try formatJSON(response)
            }

            // Mode 1: no occurrence dates available from caller — pass nil
            let batchItems = eventIds.map { (identifier: $0, occurrenceDate: nil as Date?) }
            return try await deleteEventsWithSpan(
                items: batchItems, spanStr: spanStr, mode: "by_event_ids"
            )

        } else if arguments["calendar_name"]?.stringValue != nil || arguments["calendar_id"]?.stringValue != nil {
            // Mode 2: Delete by calendar (by name, or by id, #605) + date range
            let calendarName = arguments["calendar_name"]?.stringValue
            let calendarSource = arguments["calendar_source"]?.stringValue
            let calendarID = arguments["calendar_id"]?.stringValue
            // #605: the answer repeats the name and the id the call gave.
            var calendarFields: [String: Any] = [:]
            if let calendarName { calendarFields["calendar"] = calendarName }
            if let calendarID { calendarFields["calendar_id"] = calendarID }
            let beforeDate: Date? = try arguments["before_date"]?.stringValue.map { try parseFlexibleDate($0) }
            let afterDate: Date? = try arguments["after_date"]?.stringValue.map { try parseFlexibleDate($0) }

            // #325: with one bound the other side reaches EventRangeQuery.openRangeYears out (an
            // unbounded side was cut to four years by EventKit); the response states the range.
            if beforeDate == nil && afterDate == nil {
                throw ToolError.invalidParameter("At least one of before_date or after_date is required for calendar-based deletion")
            }
            guard let searched = EventRangeQuery.deletionRange(after: afterDate, before: beforeDate) else {
                throw ToolError.invalidParameter("The search range could not be computed from the given before_date / after_date")
            }
            let searchedFields: [String: Any] = [
                "searched_from": EventRangeQuery.localText(searched.start),
                "searched_to": EventRangeQuery.localText(searched.end)
            ]

            let events: [BatchDeletionListedEvent]
            do {
                events = try await eventBatchDeletionSource.listEventsForDeletion(
                    startDate: searched.start,
                    endDate: searched.end,
                    calendarName: calendarName,
                    calendarSource: calendarSource,
                    calendarID: calendarID
                )
            } catch {
                throw EventRangeQuery.worded(error, for: .deletion)
            }
            // Items with per-occurrence dates (supports multiple occurrences of same series); with
            // span "future", in slot order (verify rounds 3-5).
            let deletionItems = EventRangeQuery.deletionItems(
                events.map { (identifier: $0.identifier, start: $0.start, slot: $0.slot) }, span: spanStr
            )
            // #427 cluster verify: with span all an edited occurrence whose series is listed too is left
            // to the series' row (`rowsTheSeriesRowDoesNotTake`).
            var rowItems = deletionItems
            if spanStr == "all" {
                let named = Set(deletionItems.map(\.identifier))
                var deleting = Set<String>()
                for series in EventRangeQuery.seriesListedWithTheirOccurrences(deletionItems) {
                    switch try? await eventBatchDeletionSource.previewEventDeletion(
                        identifier: series, span: .thisEvent, spanAll: true, namedInTheCall: named, goneInTheCall: [], forecast: nil) {
                    case .deletes?, .deletesThroughFirstOccurrence?: deleting.insert(series)
                    case .refused?, nil: break
                    }
                }
                rowItems = EventRangeQuery.rowsTheSeriesRowDoesNotTake(deletionItems, seriesRowsThatDelete: deleting)
            }
            let batchItems = rowItems.map { (identifier: $0.identifier, occurrenceDate: Optional($0.occurrenceDate)) }
            let deletions = EventRangeQuery.deletionOperations(batchItems.map(\.identifier), span: spanStr)
            try EventRangeQuery.checkDeletionSize(operations: deletions, searched: searched)

            if dryRun {
                // #27: drop event.title and event.calendar.title from the
                // preview (see Mode 1 comment for rationale). The top-level
                // `calendar` field here is the CALLER-SUPPLIED calendarName
                // (echoed back for confirmation), not a per-event echo, so it
                // stays — it's already whatever the caller specified.
                let previewLimit = EventRangeQuery.previewLimit(searched: searched)
                let previewed = previewLimit.map { Array(events.prefix($0)) } ?? events
                // #427: with span all each row is previewed as the real call runs it (`previewDeletionRows`):
                // a refused or failing row says so and is not counted, and a series' row that goes
                // through its first occurrence says it cannot be undone. A listed occurrence left to
                // its series' row shows that row's answer.
                var rowAnswer: [String: [String: Any]] = [:]
                var callNote: String?
                if spanStr == "all" {
                    var unique: [String] = []
                    for id in batchItems.map(\.identifier) where !unique.contains(id) { unique.append(id) }
                    let answered = await previewDeletionRowsAndNote(unique, spanStr: spanStr)
                    callNote = answered.callNote
                    for row in answered.rows {
                        if let id = row["event_id"] as? String { rowAnswer[id] = row }
                    }
                }
                let refusedRows = rowAnswer.values.filter { $0["error"] != nil }.count
                func answer(for id: String) -> [String: Any]? {
                    rowAnswer[id] ?? DetachedOccurrenceSpan.seriesIdentifier(of: id).flatMap { rowAnswer[$0] }
                }
                let preview = previewed.map { event -> [String: Any] in
                    let dates = eventDisplayDates(start: event.start, end: event.end,
                                                  isAllDay: event.isAllDay, eventZone: event.timeZone)
                    var row: [String: Any] = [
                        "event_id": event.identifier ?? "",
                        "start_date_local": localDateFormatter.string(from: dates.start),
                        "end_date_local": localDateFormatter.string(from: dates.end)
                    ]
                    if let answer = answer(for: event.identifier ?? "") {
                        for key in ["error", "occurrence_id", "undo_note"] { if let value = answer[key] { row[key] = value } }
                    }
                    return row
                }
                var response: [String: Any] = [
                    "dry_run": true,
                    "mode": "by_date_range",
                    "total": events.count,
                    "deletions": deletions - refusedRows,
                    "events_to_delete": preview,
                    "message": "Set dry_run=false to execute deletion. Use list_events for human-readable titles."
                ]
                if let afterDate = afterDate { response["after_date"] = localDateFormatter.string(from: afterDate) }
                if let beforeDate = beforeDate { response["before_date"] = localDateFormatter.string(from: beforeDate) }
                response.merge(searchedFields) { $1 }
                response.merge(calendarFields) { $1 }
                if previewed.count < events.count { response["preview_truncated"] = true }
                if let callNote { response["undo_note"] = callNote }
                return try formatJSON(response)
            }

            return try await deleteEventsWithSpan(
                items: batchItems, slots: rowItems.map(\.slot), spanStr: spanStr, mode: "by_date_range",
                extraFields: searchedFields.merging(calendarFields) { $1 }
            )

        } else {
            throw ToolError.invalidParameter("Either event_ids or calendar_name or calendar_id (with before_date/after_date) is required")
        }
    }

    /// #416: the dry run's rows, run as in the real call: with span all occurrences' own ids first, and
    /// a bare id judged with the occurrences before it gone, so the preview does not refuse a row the
    /// real call deletes. Shared by both modes (#427 cluster verify): a row the real call deletes
    /// through the first occurrence carries `occurrence_id` and `undo_note`, a refused or failing row
    /// carries `error`.
    ///
    /// #452: with span this or future the rows go through `BatchRowSequence`, as in the real call: a
    /// repeated id fails with the real row's reason, and an occurrence's own row with span future
    /// says it also deletes the later occurrences of its series and that its undo refuses the batch's.
    /// Every row is looked up first, as the real call does by event_ids (review r1 item 1). A row
    /// that resolves and that an earlier row's cut reaches shows `covered_by_earlier_row` (review r2):
    /// the dry run cannot see the cut, and the real call either counts it in `already_removed` (the
    /// store removed it with the series) or deletes it as its own row (`succeeded`); it is gone either
    /// way. A row that does not resolve fails, covered or not.
    /// #560 (verify r6 row 2): the rows, and the call's note when a row's undo would be refused (`CollisionYield`),
    /// which refuses the whole call's undo: then no row gives a forecast.
    private func previewDeletionRowsAndNote(_ eventIds: [String], spanStr: String) async -> (rows: [[String: Any]], callNote: String?) {
        let spanAll = spanStr == "all"
        let span: EKSpan = spanStr == "future" ? .futureEvents : .thisEvent
        let rows = spanAll ? DetachedOccurrenceSpan.occurrenceRowsFirst(eventIds) : eventIds
        let named = Set(eventIds)
        var gone = Set<String>()
        var forecast = BatchDeletionForecastContext()
        var sequence = BatchRowSequence(span: span)
        var preview: [[String: Any]] = []
        var forecastRows = Set<Int>()
        var collisionRefusal: CollisionYield.Refusal?
        for id in rows {
            // A row named by id is answered before its lookup only when it repeats (r2 LOW 5).
            if !spanAll, case .failed(let reason) = sequence.before(identifier: id, listed: nil, slot: nil) {
                preview.append(["event_id": id, "error": reason])
                continue
            }
            do {
                let row = try await eventBatchDeletionSource.previewEventDeletion(
                    identifier: id, span: spanStr == "future" ? .futureEvents : .thisEvent, spanAll: spanAll,
                    namedInTheCall: named, goneInTheCall: gone, forecast: spanAll ? forecast : nil)
                switch row {
                case .refused(let refusal):
                    preview.append(["event_id": id, "error": refusal])
                case .deletes(let start, let end, let isAllDay, let timeZone, let estimate):
                    let dates = eventDisplayDates(start: start, end: end, isAllDay: isAllDay, eventZone: timeZone)
                    var deletion: [String: Any] = [
                        "event_id": id,
                        "start_date_local": localDateFormatter.string(from: dates.start),
                        "end_date_local": localDateFormatter.string(from: dates.end)
                    ]
                    if spanAll {
                        gone.insert(id)
                        if let estimate {
                            forecast.record(estimate.identity, listings: estimate.listings)
                            if let note = estimate.note {
                                deletion["undo_note"] = Self.batchPreviewRulesAloneNote(note)
                                forecastRows.insert(preview.count)
                                if collisionRefusal == nil, case .refuse(let refusal)? = note.collision { collisionRefusal = refusal }
                            }
                        }
                    } else {
                        // It resolves before the call; when an earlier row's cut reaches it, the real
                        // call's lookup finds nothing and asks the sequence what it is.
                        sequence.resolvedBeforeTheCall(id, hasRecurrenceRules: false)
                        if sequence.coveredInTheDryRun(identifier: id) {
                            // Review r2 MEDIUM: gone after the call either way, counted apart.
                            deletion["covered_by_earlier_row"] = true
                        } else {
                            // Only a row without rules previews as a deletion here, so it is deleted whole.
                            sequence.deletedWhole(identifier: id, requested: nil, requestedSlot: nil,
                                                  removedStart: start, removedSlot: nil)
                            if BatchRowSequence.deletesLaterOccurrences(identifier: id, span: span) {
                                deletion["also_deletes_later_occurrences"] = true
                                deletion["undo_note"] = Self.batchPreviewFollowingOccurrencesNote
                            }
                        }
                    }
                    preview.append(deletion)
                case .deletesThroughFirstOccurrence(let start, let end, let occurrenceID, let isAllDay, let timeZone, let identity):
                    if spanAll {
                        gone.insert(id)
                        if let identity { forecast.record(identity, listings: 0) }
                    }
                    let dates = eventDisplayDates(start: start, end: end, isAllDay: isAllDay, eventZone: timeZone)
                    preview.append([
                        "event_id": id,
                        "start_date_local": localDateFormatter.string(from: dates.start),
                        "end_date_local": localDateFormatter.string(from: dates.end),
                        "occurrence_id": occurrenceID,
                        "undo_note": Self.batchPreviewThroughOccurrenceNote
                    ])
                }
            } catch {
                preview.append([
                    "event_id": id,
                    // #335 item 6: the batch's own words for a refused series id.
                    "error": EventKitErrorSanitizer.writeFailureLog(
                        handler: "deleteEventsBatch",
                        identifier: id,
                        error: EventKitManager.batchRowError(error)
                    )
                ])
            }
        }
        guard let collisionRefusal else { return (preview, nil) }
        for index in forecastRows { preview[index]["undo_note"] = nil }
        return (preview, Self.batchPreviewCollisionRefusedNote(collisionRefusal))
    }

    /// Feature 9: Find duplicate events across calendars
    private func handleFindDuplicateEvents(arguments: [String: Value]) async throws -> String {
        guard let startStr = arguments["start_date"]?.stringValue else {
            throw ToolError.invalidParameter("start_date is required")
        }
        let startDate = try parseFlexibleDate(startStr)
        guard let endStr = arguments["end_date"]?.stringValue else {
            throw ToolError.invalidParameter("end_date is required")
        }
        let endDate = try parseFlexibleDate(endStr)

        // #437 verify: the other tools' `calendar_name` and `calendar_source`, and `calendars`, which
        // an older calendar-management skill wrote and a cached plugin may still send. This tool
        // reads none of them, so a call with no calendar_names read every calendar.
        for key in ["calendar_name", "calendar_source", "calendars"] {
            if let value = arguments[key], value != .null {
                throw ToolError.invalidParameter("find_duplicate_events does not take \(key). Use calendar_names, an array of calendar titles; a title two accounts share reads both.")
            }
        }

        // #437: a value that is not an array of strings used to read all calendars, or fewer than named.
        var calendarNames: [String]?
        if let value = arguments["calendar_names"], value != .null {
            guard let names = value.arrayValue?.map(\.stringValue), !names.contains(nil) else {
                throw ToolError.invalidParameter("calendar_names must be an array of strings")
            }
            calendarNames = names.isEmpty ? nil : names.compactMap { $0 }
        }

        let toleranceMinutes = try InputValidation.requireIntIfPresent(arguments, key: "tolerance_minutes", default: 5)

        let search: DuplicateSearchValue
        do {
            search = try await duplicateSearchSource.findDuplicateEvents(
                calendarNames: calendarNames,
                startDate: startDate,
                endDate: endDate,
                toleranceMinutes: toleranceMinutes
            )
        } catch {
            throw EventRangeQuery.worded(error, for: .duplicates)
        }
        let duplicates = search.pairs

        let result = duplicates.map { pair -> [String: Any] in
            [
                "event1": [
                    "id": pair.event1Id,
                    "title": pair.event1Title,
                    "calendar": pair.event1Calendar,
                    "calendar_source": pair.event1CalendarSource,
                    "start_date": dateFormatter.string(from: pair.event1StartDate),
                    "start_date_local": localDateFormatter.string(from: pair.event1StartDate)
                ],
                "event2": [
                    "id": pair.event2Id,
                    "title": pair.event2Title,
                    "calendar": pair.event2Calendar,
                    "calendar_source": pair.event2CalendarSource,
                    "start_date": dateFormatter.string(from: pair.event2StartDate),
                    "start_date_local": localDateFormatter.string(from: pair.event2StartDate)
                ],
                "time_difference_seconds": pair.timeDifferenceSeconds
            ]
        }

        let response: [String: Any] = [
            "search_range": [
                "start": dateFormatter.string(from: startDate),
                "start_local": localDateFormatter.string(from: startDate),
                "end": dateFormatter.string(from: endDate),
                "end_local": localDateFormatter.string(from: endDate)
            ],
            "calendars_checked": search.calendarsChecked,
            "tolerance_minutes": toleranceMinutes,
            "duplicate_count": duplicates.count,
            "duplicates": result
        ]
        return try formatJSON(response)
    }

    // MARK: - Event Formatting

    private func eventDisplayDates(start: Date, end: Date, isAllDay: Bool, eventZone: TimeZone?,
                                   zone: TimeZone = .current) -> (start: Date, end: Date) {
        guard isAllDay else { return (start, end) }
        return AllDayRange.storedDays(start: start, end: end, eventZone: eventZone, calendar: .gregorian(in: zone))
    }

    /// Shared event dict builder for all event-returning handlers.
    /// Includes attendees and organizer when present.
    ///
    /// Generic over `EventFormattingSource` (#103) — the handlers pass `EventReadValue`s copied on
    /// the manager's actor (#490), tests also `FakeFormattableEvent` and in-memory events. Emission
    /// rules unchanged (key set + conditional branches preserved); wire format is identical.
    func formatEventDict(
        _ event: some EventFormattingSource,
        detailLevel: String = "standard",
        displayTimezone: TimeZone? = nil,
        fields: Set<String>? = nil,
        allDayZone: TimeZone = .current
    ) -> [String: Any] {
        let tz = displayTimezone ?? event.formatSourceTimeZone
        // #546: an all-day event's dates as the days they stand for in the zone EventKit read them in.
        let dates = eventDisplayDates(start: event.formatStartDate, end: event.formatEndDate,
                                      isAllDay: event.formatIsAllDay, eventZone: event.formatSourceTimeZone, zone: allDayZone)
        var dict: [String: Any] = [
            "id": event.formatID ?? "",
            "title": event.formatTitle ?? "",
            "start_date": dateFormatter.string(from: dates.start),
            "start_date_local": formatLocal(dates.start, in: tz),
            "end_date": dateFormatter.string(from: dates.end),
            "end_date_local": formatLocal(dates.end, in: tz),
            "timezone": (event.formatSourceTimeZone ?? TimeZone.current).identifier,
            // #386: the event's own zone, null when it stores none (floating, all-day included);
            // `timezone` above falls back to the host zone, so alone it cannot tell the two apart.
            "item_timezone": event.formatSourceTimeZone?.identifier ?? NSNull(),
            "is_all_day": event.formatIsAllDay,
            "calendar": event.formatCalendarTitle
        ]
        if let location = event.formatLocation { dict["location"] = location }
        if fields != nil || detailLevel != "summary" {
            if let notes = event.formatNotes { dict["notes"] = notes }
            if let url = event.formatURL { dict["url"] = url.absoluteString }
            if let rulesFragment = event.recurrenceRulesFragment {
                dict["is_recurring"] = true
                dict["recurrence_rules"] = rulesFragment
                dict["event_recurrence_rules"] = rulesFragment
            }
            if let structuredFragment = event.structuredLocationFragment {
                dict["structured_location"] = structuredFragment
            }
            if let attendees = event.attendeesFragment, !attendees.isEmpty {
                dict["attendees"] = attendees
            }
            if let organizer = event.organizerFragment {
                dict["organizer"] = organizer
            }
            // #657: left out when the calendar keeps no availability for its events.
            if let availability = event.formatAvailability {
                dict["availability"] = availability
            }
            // #628: left out when there is none, or it cannot be read here.
            if let minutes = event.formatTravelTimeMinutes, minutes > 0 {
                dict["travel_time_minutes"] = minutes
            }
            // #240: the reminder shape (#231); absolute_date_local in the zone of the other *_local strings.
            dict["alarms"] = AlarmReadOutput.dictionaries(event.alarmsFragment, absolute: { [dateFormatter] in dateFormatter.string(from: $0) },
                                                          absoluteLocal: { [self] in formatLocal($0, in: tz) })
        }
        if let fields = fields {
            let allowed = fields.union(["id"])
            return dict.filter { allowed.contains($0.key) }
        }
        return dict
    }

    // MARK: - Helpers

    /// Parse a flexible date string (`FlexibleDate.parse`: ISO8601 with an offset, a date-time
    /// without one, a bare date, or a time today). When `defaultTimezone` is provided and the
    /// string has no explicit offset, the time is read in that timezone instead of the system
    /// timezone. #299: read as a Gregorian date, whatever the host's region calendar.
    private func parseFlexibleDate(_ string: String, defaultTimezone: TimeZone? = nil,
                                   allowSkippedMidnight: Bool = false) throws -> Date {
        try FlexibleDate.parse(string, defaultTimezone: defaultTimezone, iso: dateFormatter, allowSkippedMidnight: allowSkippedMidnight)
    }

    /// #267: a reminder `due_date`. A bare `YYYY-MM-DD` is a date-only reminder; anything else is
    /// parsed by `parseFlexibleDate` as an instant, as before.
    private func parseReminderDue(_ string: String) throws -> ReminderDueInput {
        try ReminderDueInput.parse(string, timed: { try parseFlexibleDate($0) })
    }

    /// Get date range for quick time shortcuts
    /// - Parameters:
    ///   - shortcut: The time range shortcut (today, this_week, etc.)
    ///   - weekStartsOn: First day of week setting ("system", "monday", "sunday", "saturday")
    /// - Returns: Tuple of (start date, end date, effective week start day name)
    private func getDateRange(for shortcut: String, weekStartsOn: String = "system") -> (start: Date, end: Date, effectiveWeekStart: String) {
        var calendar = Calendar.current
        let now = Date()
        let startOfToday = calendar.startOfDay(for: now)

        // Determine effective first weekday
        let effectiveWeekStart: String
        switch weekStartsOn {
        case "monday":
            calendar.firstWeekday = 2
            effectiveWeekStart = "monday"
        case "sunday":
            calendar.firstWeekday = 1
            effectiveWeekStart = "sunday"
        case "saturday":
            calendar.firstWeekday = 7
            effectiveWeekStart = "saturday"
        default: // "system"
            // Keep system default (Calendar.current.firstWeekday)
            switch calendar.firstWeekday {
            case 1: effectiveWeekStart = "sunday"
            case 2: effectiveWeekStart = "monday"
            case 7: effectiveWeekStart = "saturday"
            default: effectiveWeekStart = "day_\(calendar.firstWeekday)"
            }
        }

        switch shortcut {
        case "today":
            return (startOfToday, calendar.date(byAdding: .day, value: 1, to: startOfToday)!, effectiveWeekStart)
        case "tomorrow":
            let tomorrow = calendar.date(byAdding: .day, value: 1, to: startOfToday)!
            return (tomorrow, calendar.date(byAdding: .day, value: 1, to: tomorrow)!, effectiveWeekStart)
        case "this_week":
            let weekStart = calendar.date(from: calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: now))!
            return (weekStart, calendar.date(byAdding: .day, value: 7, to: weekStart)!, effectiveWeekStart)
        case "next_week":
            let thisWeekStart = calendar.date(from: calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: now))!
            let nextWeekStart = calendar.date(byAdding: .weekOfYear, value: 1, to: thisWeekStart)!
            return (nextWeekStart, calendar.date(byAdding: .day, value: 7, to: nextWeekStart)!, effectiveWeekStart)
        case "this_month":
            let monthStart = calendar.date(from: calendar.dateComponents([.year, .month], from: now))!
            return (monthStart, calendar.date(byAdding: .month, value: 1, to: monthStart)!, effectiveWeekStart)
        case "next_7_days":
            return (startOfToday, calendar.date(byAdding: .day, value: 7, to: startOfToday)!, effectiveWeekStart)
        case "next_30_days":
            return (startOfToday, calendar.date(byAdding: .day, value: 30, to: startOfToday)!, effectiveWeekStart)
        default:
            // Default to today
            return (startOfToday, calendar.date(byAdding: .day, value: 1, to: startOfToday)!, effectiveWeekStart)
        }
    }

    // MARK: - Recurrence & Location Helpers

    /// #182 verify fix (finding #3) — a top-level `excluded_occurrence_dates` (outside
    /// the `recurrence` object) was silently dropped: `parseRecurrenceRule` never sees
    /// top-level keys, MCP SDK does no argument validation, and the schemas don't set
    /// `additionalProperties: false`. Reject explicitly at every event/reminder handler
    /// that parses recurrence (#101 F2 — never silently drop).
    /// #190 — all_day + timezone must be rejected, not silently degraded: EventKit
    /// keeps all-day events as floating calendar days (timeZone = nil); setting a
    /// timezone after isAllDay strips the all-day flag, shifts occurrence days
    /// across the dateline, and silently defeats #182 exclusions (#186 on-device).
    private func rejectAllDayTimezoneConflict(allDay: Bool, timezone: TimeZone?) throws {
        if allDay, timezone != nil {
            throw ToolError.invalidParameter("all_day events are floating calendar days — timezone does not apply. Omit timezone (date-only start/end already name the calendar day), or set all_day to false for a timed event.")
        }
    }

    /// PR #439 verify: the same for a key of `recurrence` beside it, which nothing read (a bound left
    /// the series open-ended, `interval` a rule of every week, a `frequency` with no `recurrence` a
    /// one-off item or, on update_event, no change), and for the read tools' names for a rule. These
    /// names are this server's own, so naming them echoes nothing the caller wrote.
    private func rejectMisplacedRecurrenceKeys(in arguments: [String: Value], forReminder: Bool) throws {
        if arguments["excluded_occurrence_dates"] != nil {
            throw ToolError.invalidParameter("excluded_occurrence_dates must be inside the recurrence object (supported on create_event and create_events_batch only) — it is not a top-level parameter")
        }
        for key in RecurrenceRuleInput.inputKeys(allowsExclusions: false) where arguments[key] != nil {
            // A caller who meant the item's own date must not be sent into a rule, or to a key this
            // tool ignores: a reminder has no end_time.
            let ownDate = key != "end_date" ? "" : forReminder ? " A reminder's own date is due_date." : " An event's own end is end_time."
            throw ToolError.invalidParameter("\(key) must be inside the recurrence object, it is not a top-level parameter.\(ownDate) Nothing was written for this item.")
        }
        for key in RecurrenceRuleInput.readKeys where arguments[key] != nil {
            throw ToolError.invalidParameter("\(key) is the name the read tools use; to write a rule, pass recurrence, one object. Nothing was written for this item.")
        }
    }

    private func parseRecurrenceRule(from arguments: [String: Value], defaultTimezone: TimeZone? = nil, allowsExclusions: Bool = false,
                                     forReminder: Bool = false) throws -> RecurrenceRuleInput? {
        try rejectMisplacedRecurrenceKeys(in: arguments, forReminder: forReminder)
        // #184 — present-but-wrong-type must throw, not silently drop (#101 F2):
        // a string like "recurrence": "daily" used to vanish, creating a
        // NON-recurring event while the response looked successful.
        guard let recurrenceValue = arguments["recurrence"] else { return nil }
        guard let recurrenceDict = recurrenceValue.objectValue else {
            throw ToolError.invalidParameter("recurrence must be an object (e.g. {\"frequency\": \"daily\"}), got a non-object value")
        }
        // #434: a key that is not read is dropped, and a misspelled bound leaves a rule with no end,
        // so the series never ends. Checked first, so a misspelled frequency is named as a key. The
        // key is not echoed (#37), as delete_calendar does (#328).
        guard Set(recurrenceDict.keys).isSubset(of: RecurrenceRuleInput.inputKeys(allowsExclusions: true)) else {
            let accepted = RecurrenceRuleInput.inputKeys(allowsExclusions: allowsExclusions)
            throw ToolError.invalidParameter("recurrence accepts only \(accepted.dropLast().joined(separator: ", ")) and \(accepted[accepted.count - 1]); another key was given. Nothing was written for this item.")
        }

        guard let freqStr = recurrenceDict["frequency"]?.stringValue else {
            throw ToolError.invalidParameter("recurrence.frequency is required")
        }

        let frequency: RecurrenceRuleInput.Frequency
        switch freqStr {
        case "daily": frequency = .daily
        case "weekly": frequency = .weekly
        case "monthly": frequency = .monthly
        case "yearly": frequency = .yearly
        default: throw ToolError.invalidParameter("Invalid frequency: \(freqStr). Use daily/weekly/monthly/yearly.")
        }

        let interval = try InputValidation.requireIntIfPresent(recurrenceDict, key: "interval", default: 1)
        // PR #420 verify round 1: EventKit raises an Objective-C exception, which Swift cannot
        // catch and which ends the server, for an interval of 0 or less and for 2^31 to 2^32
        // (measured), so the value is bounded before any rule is built.
        guard (1...RecurrenceRuleInput.maxInterval).contains(interval) else {
            throw ToolError.invalidParameter("recurrence.interval must be an integer from 1 to \(RecurrenceRuleInput.maxInterval), got \(interval)")
        }
        // #182 verify fixes (findings #4, #9) — present-but-wrong-type must throw, not
        // silently drop (#101 F2): a JSON-number end_date used to vanish, taking the
        // only implemented pre-save window bound with it; a stringly-typed
        // occurrence_count vanished while its sibling `interval` threw.
        var endDate: Date?
        if let endDateValue = recurrenceDict["end_date"] {
            guard let s = endDateValue.stringValue else {
                throw ToolError.invalidParameter("recurrence.end_date must be a date string (e.g. \"2026-09-30\"), got a non-string value")
            }
            let parsed = try parseFlexibleDate(s, defaultTimezone: defaultTimezone)
            // #584: a date-only end includes that day (its last instant in the same zone); the
            // parse above keeps its refusals (#546's skipped midnight among them).
            endDate = FlexibleDate.endOfDay(ofDateOnly: s, in: defaultTimezone ?? .current) ?? parsed
        }
        var occurrenceCount: Int?
        if let countValue = recurrenceDict["occurrence_count"] {
            guard let n = countValue.intValue else {
                throw ToolError.invalidParameter("recurrence.occurrence_count must be an integer, got a non-integer value")
            }
            // PR #420 verify round 1: 0 raises the same uncatchable exception; a negative count is
            // stored as given and means nothing.
            guard (1...RecurrenceRuleInput.maxOccurrenceCount).contains(n) else {
                throw ToolError.invalidParameter("recurrence.occurrence_count must be an integer from 1 to \(RecurrenceRuleInput.maxOccurrenceCount), got \(n)")
            }
            occurrenceCount = n
        }
        // PR #439 verify: `makeRecurrenceRule` takes end_date and drops the count, with no message.
        if endDate != nil && occurrenceCount != nil {
            throw ToolError.invalidParameter("recurrence end_date and occurrence_count cannot be combined: give one of them. Nothing was written for this item.")
        }

        // PR #420 verify round 1: a day list that is not an array is refused, not dropped.
        for key in ["days_of_week", "days_of_month"] {
            if let value = recurrenceDict[key], value != .null, value.arrayValue == nil {
                throw ToolError.invalidParameter("recurrence.\(key) must be an array of integers")
            }
        }
        var daysOfWeek: [Int]?
        if let days = recurrenceDict["days_of_week"]?.arrayValue {
            daysOfWeek = try days.enumerated().map { idx, v in
                guard let n = v.intValue else {
                    throw ToolError.invalidParameter("recurrence.days_of_week[\(idx)] must be an integer 1-7")
                }
                guard (1...7).contains(n) else {
                    throw ToolError.invalidParameter("recurrence.days_of_week[\(idx)] must be in range 1-7 (1=Sunday, 7=Saturday), got \(n)")
                }
                return n
            }
        }

        var daysOfMonth: [Int]?
        if let days = recurrenceDict["days_of_month"]?.arrayValue {
            daysOfMonth = try days.enumerated().map { idx, v in
                guard let n = v.intValue else {
                    throw ToolError.invalidParameter("recurrence.days_of_month[\(idx)] must be an integer")
                }
                guard (1...31).contains(n) else {
                    throw ToolError.invalidParameter("recurrence.days_of_month[\(idx)] must be in range 1-31, got \(n)")
                }
                return n
            }
        }
        // PR #439 verify, measured on iCloud (events and reminders): a daily or weekly rule stores
        // the list, reads it back, and repeats as if it were not there, so the days asked for are
        // dropped with no message. Monthly and yearly use it. An empty list asks for nothing.
        if frequency == .daily || frequency == .weekly, daysOfMonth?.isEmpty == false {
            throw ToolError.invalidParameter("recurrence days_of_month is used by monthly and yearly rules only; a \(freqStr) rule would repeat as if it were not there. Nothing was written for this item.")
        }
        if !forReminder, RecurrenceRuleInput.countsYearsForAnEvent(frequency: frequency, interval: interval, daysOfWeek: daysOfWeek,
                                                                   daysOfMonth: daysOfMonth, occurrenceCount: occurrenceCount) {
            throw ToolError.invalidParameter("recurrence occurrence_count is not taken on a yearly event rule with interval 1 and days_of_week, because the store does not count occurrences there: a count of 6 gave 22. For those days in the start's month, use frequency monthly with interval 12, or end_date; from a later occurrence with span future a count is refused (#443). For once a year, use yearly without days_of_week. Nothing was written for this item.")
        }

        // #182 — excluded_occurrence_dates: parse + validate with zero mutation.
        // Caller gating: only create_event / create_events_batch pass
        // allowsExclusions=true; update_event / create_reminder share this parser
        // and must reject the field EXPLICITLY (never silently drop — #101 F2 rule).
        var excludedDates: [Date]?
        if let excludedValue = recurrenceDict["excluded_occurrence_dates"] {
            guard allowsExclusions else {
                throw ToolError.invalidParameter("recurrence.excluded_occurrence_dates is only supported on create_event and create_events_batch. To exclude occurrences of an existing series, use delete_event with span:\"this\".")
            }
            guard let arr = excludedValue.arrayValue else {
                throw ToolError.invalidParameter("recurrence.excluded_occurrence_dates must be an array of date strings")
            }
            guard arr.count <= 100 else {
                throw ToolError.invalidParameter("recurrence.excluded_occurrence_dates supports at most 100 dates, got \(arr.count)")
            }
            var normalizeCal = Calendar.current
            if let tz = defaultTimezone { normalizeCal.timeZone = tz }
            var seenDays = Set<Date>()
            let parsed: [Date] = try arr.enumerated().map { idx, v in
                guard let s = v.stringValue else {
                    throw ToolError.invalidParameter("recurrence.excluded_occurrence_dates[\(idx)] must be a date string")
                }
                let date = try parseFlexibleDate(s, defaultTimezone: defaultTimezone, allowSkippedMidnight: true)
                let day = normalizeCal.startOfDay(for: date)
                guard seenDays.insert(day).inserted else {
                    throw ToolError.invalidParameter("recurrence.excluded_occurrence_dates[\(idx)] duplicates an earlier date (\(s) normalizes to the same calendar day)")
                }
                return date
            }
            // #182 verify fix (finding #12) — keep the explicit empty array (a legal
            // no-op) instead of folding it into "not provided", so the response can
            // echo `excluded_occurrence_dates: []` + `exclusion_count: 0`.
            excludedDates = parsed
        }

        return RecurrenceRuleInput(
            frequency: frequency,
            interval: interval,
            endDate: endDate,
            occurrenceCount: occurrenceCount,
            daysOfWeek: daysOfWeek,
            daysOfMonth: daysOfMonth,
            excludedOccurrenceDates: excludedDates
        )
    }

    private func parseStructuredLocation(from arguments: [String: Value]) throws -> StructuredLocationInput? {
        guard let dict = arguments["structured_location"]?.objectValue else { return nil }
        return try LocationArguments.structuredLocation(dict)   // #473
    }

    private func parseTimezone(from arguments: [String: Value]) throws -> TimeZone? {
        guard let tzString = arguments["timezone"]?.stringValue else { return nil }
        guard let tz = TimeZone(identifier: tzString) else {
            throw ToolError.invalidParameter("Invalid timezone identifier: '\(tzString)'. Use IANA format (e.g., 'Europe/Berlin', 'America/New_York', 'Asia/Taipei').")
        }
        return tz
    }

    private func parseLocationTrigger(from arguments: [String: Value]) throws -> LocationTriggerInput? {
        guard let dict = arguments["location_trigger"]?.objectValue else { return nil }
        return try LocationArguments.locationTrigger(dict)   // #473
    }

    // (#103 D4) `formatRecurrenceRule` moved to free function in
    // `EventFormattingSource.swift` so EKEvent extension's
    // `recurrenceRulesFragment` accessor can call it without needing access
    // to a Server instance method.

    // MARK: - Tag Utilities

    /// Extract #tags from notes string, returning (clean notes without tag line, array of tags)
    private func extractTags(from notes: String?) -> (cleanNotes: String?, tags: [String]) {
        ReminderTags.extract(from: notes)
    }

    /// Build notes string by combining user notes with tags
    private func buildNotesWithTags(notes: String?, tags: [String]) -> String? {
        let cleanTags = tags.map { $0.hasPrefix("#") ? String($0.dropFirst()) : $0 }
            .filter { !$0.isEmpty }

        if cleanTags.isEmpty {
            return notes
        }

        let tagLine = cleanTags.map { "#\($0)" }.joined(separator: " ")

        if let notes = notes, !notes.isEmpty {
            return "\(notes)\n\(tagLine)"
        } else {
            return tagLine
        }
    }

    /// Merge tags into existing notes: remove old tag line, append new tags
    private func mergeTagsIntoNotes(existingNotes: String?, newTags: [String]?, clearTags: Bool) -> String? {
        let (cleanNotes, _) = extractTags(from: existingNotes)

        if clearTags {
            return cleanNotes
        }

        guard let tags = newTags, !tags.isEmpty else {
            return existingNotes  // No tag change requested, keep as-is
        }

        return buildNotesWithTags(notes: cleanNotes, tags: tags)
    }

}

// MARK: - Tool Error

enum ToolError: LocalizedError {
    case invalidParameter(_ message: String)
    case unknownTool(_ name: String)

    var errorDescription: String? {
        switch self {
        case .invalidParameter(let message):
            return "Invalid parameter: \(message)"
        case .unknownTool(let name):
            return "Unknown tool: \(name)"
        }
    }
}

extension ToolError: TrustedErrorMessage {}

/// `--cli` runs tool calls through the same `executeToolCall` the MCP handler uses (#223).
extension CheICalMCPServer: CLIToolExecutor {}
