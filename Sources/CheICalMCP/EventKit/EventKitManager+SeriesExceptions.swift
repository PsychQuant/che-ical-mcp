import EventKit
import Foundation

/// #285 — the EventKit side of recording and restoring a series' exceptions. The code lives in
/// `SeriesExceptionsUndo`, over the `SeriesExceptionsStoreSource` seam (#322); these entry points
/// run it on this manager's store (`EventKitSeriesExceptionsStore`). The two undo arms run it on the
/// store a test passed to `forTesting(probe:seriesExceptionsStore:)` instead, when there is one; the
/// capture never does.
extension EventKitManager {
    /// The production store: this manager's `eventStore` and its own helpers (the #269 calendar read
    /// `restoreCalendar(for:kind:)`, `storedEvent`, the refresh flags). Built inside the manager's
    /// isolation and used there only, for the call it was built for.
    var seriesExceptionsStore: EventKitSeriesExceptionsStore {
        EventKitSeriesExceptionsStore(eventStore: eventStore,
                                      restoreCalendar: { try await self.restoreCalendar(for: $0, kind: $1) },
                                      storedEvent: { try self.storedEvent(id: $0) },
                                      markNeedsRefresh: { self.markNeedsRefresh() },
                                      refreshIfNeeded: { self.refreshIfNeeded() },
                                      noteRecreation: { self.seriesRecreations.note($0, recreatedAs: $1) },
                                      aliases: { self.seriesRecreations.aliases(of: $0) },
                                      // #537: a lookup that fails or finds nothing reads as "not in that calendar".
                                      place: { id in
                                          guard let event = try? self.storedEvent(id: id), let calendar = event.calendar else { return nil }
                                          return EventPlace(calendarIdentifier: calendar.calendarIdentifier,
                                                            externalIdentifier: event.calendarItemExternalIdentifier,
                                                            isOfASeries: Self.isOfASeries(event))
                                      },
                                      eventIdentifiers: { self.seriesRecreations.eventIdentifiers(of: $0) },
                                      recreations: { self.seriesRecreations.recreations(of: $0) })
    }

    /// #653: a series, or an occurrence of one: rules, detached, or a `/RID=` part. As `noteRename` asks it.
    static func isOfASeries(_ event: EKEvent) -> Bool {
        event.hasRecurrenceRules || event.isDetached || event.eventIdentifier.flatMap(DetachedOccurrenceSpan.seriesIdentifier(of:)) != nil
    }

    /// #537: the write just saved gave `event` a new identifier, the same event under another name
    /// (`SeriesRecreations.noteRename`, which notes it for a series only). Called by the five writes that
    /// move the undo records to it (`CalendarUndoManager.replaceEventIdentifier` with `.sameEvent`), under
    /// their condition and before the rewrite, so the check of #321 finds a recreated or recorded series
    /// under its new name. The undo of an update and the `keep_later_edits` arm run on one-off events only,
    /// so they note nothing today. Noted on this manager's table, which the production store reads; a test
    /// store passed to `forTesting(probe:seriesExceptionsStore:)` keeps its own.
    func noteSeriesRename(from old: String, to new: String?, event: EKEvent) {
        seriesRecreations.noteRename(from: old, to: new, externalIdentifier: event.calendarItemExternalIdentifier,
                                     calendarIdentifier: event.calendar?.calendarIdentifier,
                                     hasRecurrenceRules: event.hasRecurrenceRules, isDetached: event.isDetached)
    }

    /// `SeriesExceptionsUndo.capture` of `series`, read before a whole-series delete removes
    /// anything. The record sites hand it an `EKEvent`, so it always runs on this manager's store.
    func captureSeriesExceptions(of series: EKEvent) -> SeriesExceptions? {
        SeriesExceptionsUndo.capture(of: series, in: seriesExceptionsStore)
    }

    /// Sample the anchor from the rows this capture already reads. Passing nil uses the normal
    /// capture path, including when the series is known to have resolved through a stand-in.
    /// #560 fix round 1: `readThroughStandIn` is the delete's own resolution (`viaStandIn`), kept on the record.
    func captureSeriesExceptionsForDelete(of series: EKEvent, anchor: SeriesDeleteAnchor?, readThroughStandIn: Bool) -> SeriesExceptions? {
        let store = seriesExceptionsStore
        if let anchor { store.observeForForecast = anchor.observe }
        return SeriesExceptionsUndo.capture(of: series, in: store, readThroughStandIn: readThroughStandIn)
    }

    /// The `.deleteEvent` undo arm (`SeriesExceptionsUndo.recreateDeletedEvent`).
    /// `kind` words a missing calendar: `.undoMoveByCopy` for the source of a move by copy (#466).
    /// #538: `removedID` is the identifier the record holds, nil for the source of a move by copy
    /// (which records none and is not followed). After the arm returned, older records follow the
    /// recreated event, or are flagged for a series whose edited occurrences came back as separate
    /// events (`DeleteUndoFollow.decision`); an arm that threw has returned no identifier, and
    /// nothing is rewritten. Required, so a caller has to say which. #538 fix 1: `notFollowed` is
    /// `oneOffs` when older records were flagged (the sentence is then on `text`), for a batch, whose
    /// answer reads no member text (R1); and a record of a #263 whole-series update does not follow a
    /// recreated series (`EventIdentifierChange.recreated`, R4).
    func undoDeletedEvent(_ snapshot: EventSnapshot, removedID: String?, kind: EventRestoreKind = .recreateDeleted) async throws
        -> (text: String, outcome: UndoEventOutcome?, notFollowed: Int?) {
        let undone: (text: String, outcome: UndoEventOutcome?, newID: String?)
        if let store = seriesExceptionsStoreOverride {
            undone = try await undoDeletedEvent(snapshot, kind: kind, on: store)
        } else {
            undone = try await undoDeletedEvent(snapshot, kind: kind, on: seriesExceptionsStore)
        }
        guard let removedID else { return (undone.text, undone.outcome, nil) }
        switch DeleteUndoFollow.decision(removedID: removedID, newID: undone.newID,
                                         isOccurrenceRecord: snapshot.isOccurrenceRecord, outcome: undone.outcome) {
        case .follow(let newID):
            await undoHistory.replaceEventIdentifier(removedID, with: newID, change: .recreated)
            return (undone.text, undone.outcome, nil)
        case .flag(let oneOffs):
            let flagged = await undoHistory.markSeriesNotFollowed(removedID)
            guard flagged > 0 else { return (undone.text, undone.outcome, nil) }
            return (DeleteUndoFollow.appendingNotFollowed(undone.text, oneOffs: oneOffs), undone.outcome, oneOffs)
        case .none:
            return (undone.text, undone.outcome, nil)
        }
    }

    /// The `.deleteOccurrence` undo arm (`SeriesExceptionsUndo.undoDeleteOccurrence`).
    func undoDeletedOccurrence(_ snapshot: EventSnapshot, notCarriedOver: [String],
                               kind: EventRestoreKind = .recreateDeletedOccurrence) async throws -> (text: String, outcome: UndoEventOutcome) {
        if let store = seriesExceptionsStoreOverride {
            return try await undoDeletedOccurrence(snapshot, notCarriedOver: notCarriedOver, kind: kind, on: store)
        }
        return try await undoDeletedOccurrence(snapshot, notCarriedOver: notCarriedOver, kind: kind, on: seriesExceptionsStore)
    }

    /// #269: the recorded calendar, read as every event undo reads it (a missing one is refused with
    /// the way on, `EventKitError.undoCalendarMissing`, the record kept); then the arm, synchronously
    /// on this actor, as before #322 moved it.
    private func undoDeletedEvent<Store: SeriesExceptionsStoreSource>(_ snapshot: EventSnapshot, kind: EventRestoreKind,
                                                                      on store: Store) async throws
        -> (text: String, outcome: UndoEventOutcome?, newID: String?) {
        let calendar = try await store.restoreCalendar(for: snapshot, kind: kind)
        return try SeriesExceptionsUndo.recreateDeletedEvent(snapshot, calendar: calendar, in: store)
    }

    /// The occurrence's calendar is read once, before the slot check and the write (#269 verify).
    private func undoDeletedOccurrence<Store: SeriesExceptionsStoreSource>(_ snapshot: EventSnapshot, notCarriedOver: [String],
                                                                          kind: EventRestoreKind,
                                                                          on store: Store) async throws -> (text: String, outcome: UndoEventOutcome) {
        let calendar = try await store.restoreCalendar(for: snapshot, kind: kind)
        return try SeriesExceptionsUndo.undoDeleteOccurrence(snapshot, notCarriedOver: notCarriedOver, kind: kind, calendar: calendar, in: store)
    }
}
