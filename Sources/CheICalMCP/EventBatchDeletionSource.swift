import EventKit

/// #331: one event as `delete_events_batch` by date range reads it: the identifier (nil for an
/// event without one; it is previewed as "" and never sent), start, end and slot
/// (`EKEvent.occurrenceDate`, which differs from the start for a moved occurrence). A value type,
/// because `EKEvent`'s identifier and slot are read-only and a test double could not set them.
struct BatchDeletionListedEvent: Sendable, Equatable {
    let identifier: String?
    let start: Date
    let end: Date
    let slot: Date?
    /// #427: an occurrence edited on its own, by its own identifier. Read by tests and filled by the
    /// listing only: the handler judges a row through `previewEventDeletion` (cluster verify r2).
    var isDetached = false
    var isAllDay = false
    var timeZone: TimeZone? = nil
}

/// The requested, resolved and external identifiers are forecast inputs only. Match the series
/// portion of an identifier, including a provider's own suffix if it is not a RID.
struct BatchForecastIdentity: Sendable, Equatable {
    let keys: Set<String>
    let unknownSeries: Bool

    init(requested: String, resolved: String?, external: String?, detached: Bool = false,
         throughFirstOccurrence: Bool = false) {
        let identifiers = [requested, resolved, external].compactMap { $0 }.filter { !$0.isEmpty }
        keys = Set(identifiers.map { DetachedOccurrenceSpan.seriesIdentifier(of: $0) ?? $0 })

        let hasRID = identifiers.contains { DetachedOccurrenceSpan.seriesIdentifier(of: $0) != nil }
        let externalSeries = external.flatMap { id -> String? in
            guard !id.isEmpty else { return nil }
            return DetachedOccurrenceSpan.seriesIdentifier(of: id) ?? ((!detached && !hasRID) ? id : nil)
        }
        // A RID on the request alone does not link the resolved row to that series.
        unknownSeries = throughFirstOccurrence || (requested != resolved && externalSeries == nil)
            || (detached && !hasRID)
    }
}

struct BatchDeletionForecastRow: Sendable, Equatable {
    let identity: BatchForecastIdentity
    let listings: Int
    let note: RulesAloneOnUndo?
}

struct BatchDeletionForecastContext: Sendable {
    static let listingLimit = 16

    private var touched: Set<String> = []
    private var unknownSeries = false
    private var listingsUsed = 0

    mutating func record(_ identity: BatchForecastIdentity, listings: Int) {
        touched.formUnion(identity.keys)
        unknownSeries = unknownSeries || identity.unknownSeries
        listingsUsed += listings
    }

    /// After any successful row of the series, the live resolution may take a different route.
    /// Charge only the exact store listings admitted for the forecast.
    func read(_ identity: BatchForecastIdentity,
              capture: (Int) -> (listings: Int, note: RulesAloneOnUndo?)) -> BatchDeletionForecastRow {
        let remaining = Self.listingLimit - listingsUsed
        guard remaining > 0, !unknownSeries, touched.isDisjoint(with: identity.keys) else {
            return BatchDeletionForecastRow(identity: identity, listings: 0, note: nil)
        }
        let result = capture(remaining)
        return BatchDeletionForecastRow(identity: identity, listings: result.listings, note: result.note)
    }
}

/// #416: what the `event_ids` dry run says about one row.
enum BatchDeletionPreviewRow: Sendable, Equatable {
    case deletes(start: Date, end: Date, isAllDay: Bool = false, timeZone: TimeZone? = nil,
                 forecast: BatchDeletionForecastRow? = nil)
    /// #436 (PR #465 verify r2): a series row that the real call deletes from its first occurrence
    /// edited on its own, which cannot be undone; the preview says so before anything is deleted.
    case deletesThroughFirstOccurrence(start: Date, end: Date, occurrenceID: String, isAllDay: Bool = false,
                                       timeZone: TimeZone? = nil, identity: BatchForecastIdentity? = nil)
    case refused(String)
}

/// #331: the narrow seam `delete_events_batch` goes through (CLAUDE.md "Test Seam Convention"):
/// the date-range listing and the two batch deletes, so a handler test reads the response
/// (`searched_from` / `searched_to`, the deletion ceiling, `deletions`, `preview_truncated`,
/// `already_removed`) instead of the handler's source. The two deletes also carry the `event_ids`
/// mode's real deletion, which shares `deleteEventsWithSpan`, and `previewEventDeletion` its dry
/// run (#416). Production passes nothing and gets `EventKitManager.shared`; access checks and undo
/// recording stay inside the manager.
protocol EventBatchDeletionSource: Sendable {
    func listEventsForDeletion(startDate: Date, endDate: Date, calendarName: String?,
                               calendarSource: String?) async throws -> [BatchDeletionListedEvent]
    func deleteEventsBatch(items: [(identifier: String, occurrenceDate: Date?)], span: EKSpan,
                           slots: [Date?]?) async throws -> BatchDeleteResult
    /// An identifier of one occurrence edited on its own is refused, as a failed row, while another
    /// occurrence of its series is left that `identifiers` does not hold (#416). By date range too
    /// (#427): the row would delete that occurrence alone, answering for the series.
    func deleteEventSeriesBatch(identifiers: [String]) async throws -> BatchDeleteResult
    /// One `event_ids` dry-run row. `span` as the real row takes it, `spanAll` for span `all`.
    /// `namedInTheCall`: every id of the call. `goneInTheCall`: requested ids of earlier `all`
    /// rows that previewed a deletion. The optional forecast keeps its own identity state.
    /// Throws what the real row would fail with when the id does not resolve.
    func previewEventDeletion(identifier: String, span: EKSpan, spanAll: Bool, namedInTheCall: Set<String>,
                              goneInTheCall: Set<String>, forecast: BatchDeletionForecastContext?) async throws -> BatchDeletionPreviewRow
    /// #647: the rows of a span `future` call by date range that the real call refuses before it deletes anything, by
    /// identifier, with their texts (`previewEventDeletion` gives the same answer for a row by `event_ids`).
    func previewFollowingDeleteRefusals(identifiers: [String]) async throws -> [String: FollowingDeleteRefusals.Answer]
}

extension EventKitManager: EventBatchDeletionSource {
    func previewFollowingDeleteRefusals(identifiers: [String]) async throws -> [String: FollowingDeleteRefusals.Answer] {
        try await ensureCalendarAccess()
        return followingDeleteRefusals(of: identifiers)
    }

    /// `listEvents`, read as the handler read it before #331: `eventIdentifier`, `startDate`,
    /// `endDate`, `occurrenceDate`.
    func listEventsForDeletion(startDate: Date, endDate: Date, calendarName: String?,
                               calendarSource: String?) async throws -> [BatchDeletionListedEvent] {
        try await listEvents(startDate: startDate, endDate: endDate, calendarName: calendarName,
                             calendarSource: calendarSource)
            .map { BatchDeletionListedEvent(identifier: $0.eventIdentifier, start: $0.startDate,
                                            end: $0.endDate, slot: $0.occurrenceDate,
                                            isDetached: $0.isDetached, isAllDay: $0.isAllDay, timeZone: $0.timeZone) }
    }

    /// Refreshed, like the writes the dry run describes (#326): a series whose first occurrence was
    /// deleted shows its first remaining occurrence, not the deleted one.
    func previewEventDeletion(identifier: String, span: EKSpan, spanAll: Bool, namedInTheCall: Set<String>,
                              goneInTheCall: Set<String>, forecast: BatchDeletionForecastContext?) async throws -> BatchDeletionPreviewRow {
        try await ensureCalendarAccess()
        guard let resolved = try freshEventWithOrigin(
            id: identifier, refuseWhenEditedBefore: FirstRemainingOccurrence.refusesEditedBefore(span: span, wholeSeries: spanAll),
            goneInTheCall: goneInTheCall) else {
            // #436: what the real row does when the series reaches only its first occurrence.
            if spanAll, let first = try firstEditedOccurrenceID(of: identifier, excluding: goneInTheCall),
               let occurrence = try freshEvent(id: first.id) {
                if let refusal = Self.throughFirstOccurrenceRefusal(
                    occurrence, movedFirst: try movedFirstDeleteRefusal(occurrence, id: first.id),
                    readsTwoWays: readsTwoWays(occurrence, id: first.id), firstDeleted: first.firstDeleted) {
                    return .refused(refusal)
                }
                let start: Date = occurrence.startDate, end: Date = occurrence.endDate
                let identity = forecast.map { _ in
                    BatchForecastIdentity(requested: identifier, resolved: occurrence.eventIdentifier,
                                          external: occurrence.calendarItemExternalIdentifier, throughFirstOccurrence: true)
                }
                return .deletesThroughFirstOccurrence(start: start, end: end, occurrenceID: first.id,
                                                      isAllDay: occurrence.isAllDay, timeZone: occurrence.timeZone,
                                                      identity: identity)
            }
            throw notFoundError(id: identifier)
        }
        let event = resolved.event
        // #416: what the real call refuses is not listed as a deletion.
        if spanAll, let refusal = try seriesDeleteRefusal(event, id: identifier, namedInTheCall: namedInTheCall, batch: true) {
            return .refused(refusal)
        }
        // #647: what delete_event refuses with span future, asked first, as the real call answers a row.
        if !spanAll, span == .futureEvents, identifier.contains("/RID="), let refusal = try followingDeleteRefusal(event, id: identifier) {
            return .refused(refusal)
        }
        if !spanAll, event.hasRecurrenceRules { return .refused(Self.batchOccurrenceDateRequired) }
        let start: Date = event.startDate, end: Date = event.endDate
        let estimate = forecast.map { context in
            let identity = BatchForecastIdentity(requested: identifier, resolved: event.eventIdentifier,
                                                 external: event.calendarItemExternalIdentifier, detached: event.isDetached)
            return context.read(identity) { remainingListings in
                guard let anchor = SeriesDeleteAnchor(of: event, viaStandIn: resolved.viaStandIn) else { return (0, nil) }
                let store = self.seriesExceptionsStore
                store.observeForForecast = anchor.observe
                return anchor.preview(of: event, in: store, snapshot: EventSnapshot(from: event),
                                      remainingListings: remainingListings)
            }
        }
        return .deletes(start: start, end: end, isAllDay: event.isAllDay, timeZone: event.timeZone,
                        forecast: estimate)
    }
}
