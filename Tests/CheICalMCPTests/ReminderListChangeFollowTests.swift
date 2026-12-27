import XCTest
@testable import CheICalMCP

/// #536: undo records follow a reminder whose list change gave it a new identifier, and the undo of
/// that change gives the identifier it restored it under. The writes run on the store, so their calls
/// are pinned in source; the history and the answers run here.
final class ReminderListChangeFollowTests: XCTestCase {
    private func reminder(_ title: String) -> ReminderSnapshot { UndoSnapshotFixtures.reminder(title: title) }

    private func named(_ record: UndoRecord?) throws -> String {
        switch try XCTUnwrap(record).operation {
        case .createReminder(let id, _, _), .updateReminder(let id, _, _): return id
        case let other: return "\(other)"
        }
    }

    /// spectra-scenario: undo-history-discard / A reminder moved to a list in another account / two undos after a move between accounts
    func testTwoUndosAfterAMoveBetweenAccounts() async throws {
        let history = CalendarUndoManager()
        await history.record(.createReminder(id: "A", title: "Rent", created: reminder("Rent")))
        await history.record(.createReminder(id: "other", title: "Other", created: reminder("Other")))
        await history.recordReminderUpdate(named: "A", id: "B", oldSnapshot: reminder("Rent"), saved: reminder("Rent"))
        // Its undo: the record is on the redo stack when the save gives C.
        let popped = await history.popUndo()
        XCTAssertEqual(try named(popped), "B")
        let restored = await history.followReminder(from: "B", to: "C")
        XCTAssertEqual(restored, "C")
        let other = await history.popUndo(), create = await history.popUndo()
        XCTAssertEqual(try named(other), "other")
        XCTAssertEqual(try named(create), "C", "the second undo finds the reminder")
    }

    /// The record that was undone follows on the redo stack.
    func testTheUndoneRecordFollowsOnTheRedoStack() async throws {
        let history = CalendarUndoManager()
        await history.record(.updateReminder(id: "B", oldSnapshot: reminder("Rent"), saved: reminder("Rent")))
        _ = await history.popUndo()
        await history.followReminder(from: "B", to: "C")
        let redo = await history.popRedo()
        XCTAssertEqual(try named(redo), "C")
    }

    /// spectra-scenario: undo-history-discard / A reminder update that keeps the identifier / the same and an empty identifier
    func testTheSameAndAnEmptyIdentifierMoveNothing() async throws {
        for (old, new) in [("A", "A"), ("A", ""), ("", "B")] {
            let history = CalendarUndoManager()
            await history.record(.createReminder(id: "A", title: "Rent", created: reminder("Rent")))
            let followed = await history.followReminder(from: old, to: new)
            XCTAssertNil(followed)
            let top = await history.popUndo()
            XCTAssertEqual(try named(top), "A")
        }
    }

    /// spectra-scenario: undo-history-discard / The undo of a list change gives the new identifier / the answers of the two undos
    func testTheAnswersOfTheTwoUndos() {
        XCTAssertEqual(EventUpdateRecord.updateUndoneText(kind: .reminder, title: "Rent", newID: nil), "Undone: restored reminder 'Rent' to previous state")
        XCTAssertEqual(EventUpdateRecord.updateUndoneText(kind: .reminder, title: "Rent", newID: "NEW-1"),
                       "Undone: restored reminder 'Rent' to previous state (new ID: NEW-1)")
        XCTAssertEqual(EventUpdateRecord.updateUndoneText(title: "Standup", newID: nil), "Undone: restored event 'Standup' to previous state")
        let plan = UndoKeepLaterEdits.Plan(restored: ["list"], kept: ["title"], overlapping: [])
        XCTAssertEqual(UndoKeepLaterEdits.undoneMessage(kind: .reminder, title: "Rent", plan: plan, newID: "NEW-1"),
                       "Undone: restored reminder 'Rent' in list; kept the later edits to title (new ID: NEW-1)")
    }

    /// An unread save's error names a new identifier only when there is one.
    func testAnUnreadSaveNamesNoEmptyIdentifier() {
        let snapshot = reminder("Rent")
        let completion = ReminderCompletionSnapshot(id: "A", title: "Rent", calendarID: "c", sourceID: "s", isCompleted: false,
                                                    hasRecurrence: false, due: nil, rules: [], completionDate: nil)
        func named(_ id: String) -> String? {
            CommittedReminder(identifier: id, snapshot: snapshot, completion: completion, before: snapshot, completionBefore: completion).newIdentifier(passed: "A")
        }
        XCTAssertEqual(named("B"), "B")
        XCTAssertNil(named("A"))
        XCTAssertNil(named(""))
    }

    /// The update (read back or not) moves the older records and adds its own in one call; the undo arm moves
    /// them after the save, from the record's identifier to the one the save gave.
    func testTheWritesCallIt() throws {
        let code = SourcePins.code(try SourcePins.source("EventKit/EventKitManager.swift"))
        func body(_ declaration: String) throws -> String { try XCTUnwrap(SourcePins.body(of: declaration, in: code), declaration) }
        func at(_ needle: String, in text: String) throws -> String.Index {
            XCTAssertEqual(SourcePins.ranges(of: needle, in: text).count, 1, needle)
            return try XCTUnwrap(text.range(of: needle), needle).lowerBound
        }
        _ = try at("recordReminderUpdate(named: identifier, id: savedID,", in: try body("func updateReminder("))
        _ = try at("recordReminderUpdate(named: passed, id: committed.identifier,", in: try body("func recordUnreadUpdate("))
        XCTAssertEqual(SourcePins.ranges(of: ".record(.updateReminder(", in: code).count, 0, "no update is recorded without it")
        let save = try at("let save = try saveForHistory(", in: code), follow = try at(".followReminder(from: recordedID, to: save.identifier)", in: code)
        XCTAssertLessThan(save, follow, "the undo arm: after the save")
        XCTAssertLessThan(follow, try at("newID: newID) + save.note", in: code))
        XCTAssertEqual(SourcePins.ranges(of: ".followReminder(", in: code).count, 1)
    }
}
