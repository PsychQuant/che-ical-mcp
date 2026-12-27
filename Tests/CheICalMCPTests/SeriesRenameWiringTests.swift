import XCTest
@testable import CheICalMCP

/// #537: the five writes that move undo records to an event's new identifier (`replaceEventIdentifier`
/// with `.sameEvent`) also note the rename for the check of #321 (`EventKitManager.noteSeriesRename`),
/// under the condition they move the records. No unit test can give an in-memory event a new identifier,
/// so the sites are pinned in source; the link itself is tested as a value (`SeriesRenameTests`).
final class SeriesRenameWiringTests: XCTestCase {
    private func code(_ relative: String) throws -> String {
        SourceScan.collapsingWhitespace(SourceScan.strippingComments(try SourcePins.source(relative)))
    }

    private func assertOnce(_ needle: String, in code: String, _ site: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(SourcePins.ranges(of: needle, in: code).count, 1, site, file: file, line: line)
    }

    /// spec-example: undo-history-discard / The renaming writes note the name before they move the records
    func testTheFourManagerSitesNoteTheRenameUnderTheirOwnCondition() throws {
        let manager = try code("EventKit/EventKitManager.swift")
        assertOnce("if let followed = EventUpdateRecord.identifierToFollow( requestedID: identifier, identifierAfterSave: event.eventIdentifier, changedCalendar: changesCalendar, wholeEvent: !hadRules || applyToAll, viaStandIn: resolved.viaStandIn, ownOccurrenceID: ownOccurrenceID) { noteSeriesRename(from: identifier, to: followed, event: event) await CalendarUndoManager.shared.replaceEventIdentifier(identifier, with: followed) }",
                   in: manager, "updateEvent: inside the forward rewrite, before it")
        assertOnce("if result.method == .inPlace { noteSeriesRename(from: identifier, to: result.eventIdentifier, event: subject) } if result.method == .inPlace, CalendarUndoManager.identifierChanged(from: identifier, to: result.eventIdentifier) { await CalendarUndoManager.shared.replaceEventIdentifier(identifier, with: result.eventIdentifier) }",
                   in: manager, "moveEvent: an in-place move, right before its rewrite")
        assertOnce("if let restoredID = event.eventIdentifier, CalendarUndoManager.identifierChanged(from: recordedID, to: restoredID) { noteSeriesRename(from: recordedID, to: restoredID, event: event) await CalendarUndoManager.shared.replaceEventIdentifier(recordedID, with: restoredID) return EventUpdateRecord.updateUndoneText(",
                   in: manager, "the .updateEvent undo arm: inside its rewrite, before it")
        assertOnce("markNeedsRefresh() noteSeriesRename(from: movedID, to: event.eventIdentifier, event: event) if let restoredID = event.eventIdentifier, CalendarUndoManager.identifierChanged(from: movedID, to: restoredID) { await CalendarUndoManager.shared.replaceEventIdentifier(movedID, with: restoredID)",
                   in: manager, "the .moveEvent undo arm: after its save, right before its rewrite")
    }

    func testTheKeepLaterEditsSiteNotesTheRename() throws {
        let keep = try code("EventKit/EventKitManager+KeepLaterEdits.swift")
        assertOnce("if case .updateEvent(let recordedID, _, _) = operation, let restoredID = event.eventIdentifier, CalendarUndoManager.identifierChanged(from: recordedID, to: restoredID) { noteSeriesRename(from: recordedID, to: restoredID, event: event) await CalendarUndoManager.shared.replaceEventIdentifier(recordedID, with: restoredID) newID = restoredID }",
                   in: keep, "the keep_later_edits event arm")
    }

    /// Five calls and no sixth: one per `.sameEvent` rewrite. The rewrite of a delete's undo (`.recreated`)
    /// notes nothing here: `recreateDeletedEvent` noted the recreation from the record's `seriesIdentity`.
    func testTheRenameIsNotedFromExactlyFivePlaces() throws {
        var calls: [String: Int] = [:]
        for file in try SourceScan.swiftFiles() {
            let code = SourcePins.code(try String(contentsOf: file, encoding: .utf8))
            let count = SourcePins.ranges(of: "noteSeriesRename(from:", in: code).count
            if count > 0 { calls[file.lastPathComponent] = count }
        }
        XCTAssertEqual(calls, ["EventKitManager.swift": 4, "EventKitManager+KeepLaterEdits.swift": 1])
    }

    /// The helper notes on the table the production store reads, with the event's external identifier,
    /// calendar and series facts after the save.
    func testTheHelperNotesOnTheTableTheCheckReads() throws {
        let file = try code("EventKit/EventKitManager+SeriesExceptions.swift")
        let raw = try SourcePins.source("EventKit/EventKitManager+SeriesExceptions.swift")
        let body = try XCTUnwrap(SourcePins.body(of: "func noteSeriesRename(from old: String, to new: String?, event: EKEvent)", in: raw))
        XCTAssertEqual(SourceScan.collapsingWhitespace(body).trimmingCharacters(in: .whitespaces),
                       "func noteSeriesRename(from old: String, to new: String?, event: EKEvent) { seriesRecreations.noteRename(from: old, to: new, externalIdentifier: event.calendarItemExternalIdentifier, calendarIdentifier: event.calendar?.calendarIdentifier, hasRecurrenceRules: event.hasRecurrenceRules, isDetached: event.isDetached) }")
        assertOnce("aliases: { self.seriesRecreations.aliases(of: $0) }, place: { id in guard let event = try? self.storedEvent(id: id), let calendar = event.calendar else { return nil } return EventPlace(calendarIdentifier: calendar.calendarIdentifier, externalIdentifier: event.calendarItemExternalIdentifier, isOfASeries: Self.isOfASeries(event)) }, eventIdentifiers: { self.seriesRecreations.eventIdentifiers(of: $0) }, recreations: { self.seriesRecreations.recreations(of: $0) }", in: file,
                   "the store reads the same table, and where a renamed series is now (a failed lookup reads as not there)")
    }

    /// spec-example: undo-history-discard / The check compares main's names first and scopes a renamed UID to its calendar
    /// PR #655 round 1: `main`'s names come first and unchanged, the renamed ones after them; the production
    /// store scopes a renamed UID to the calendar the holders are listed in.
    func testTheCheckAddsTheRenamedNamesAfterMainsAndScopesThem() throws {
        let undo = try code("EventKit/SeriesExceptionsUndo.swift")
        assertOnce("let holders = store.slotHolders(at: origin.slot, length: length, in: calendar) return OccurrenceSlotGuard.isHeld(origin, recreatedAs: store.recreations(of: origin.series) + store.renamedAliases(of: origin.series, in: calendar), by: holders)",
                   in: undo, "seriesHoldsSlot: the holders are listed before the renamed names are looked up")
        let adapter = try code("EventKit/SeriesExceptionsStoreSource.swift")
        assertOnce("func renamedAliases(of recorded: UndoPostState.OccurrenceIDs, in calendar: EKCalendar) -> [UndoPostState.OccurrenceIDs] { readAliases(recorded).map { $0.idsForCheck(listedIn: calendar.calendarIdentifier, place: place) } }",
                   in: adapter, "the production store")
    }
}
