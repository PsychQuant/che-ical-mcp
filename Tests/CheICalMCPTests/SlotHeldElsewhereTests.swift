import XCTest
@testable import CheICalMCP

/// #653: the undo of a deleted occurrence whose series is in another calendar now, over the in-memory store.
final class SlotHeldElsewhereTests: XCTestCase {
    private let s0 = ISO8601DateFormatter().date(from: "2026-03-02T10:00:00Z")!
    private func slot(_ week: Double) -> Date { s0.addingTimeInterval(week * 7 * 86_400) }
    private let recorded = UndoPostState.OccurrenceIDs(eventIdentifier: "S", externalIdentifier: "X-S")

    private func occurrence(_ week: Double, edited: Bool = false) -> EventSnapshot {
        UndoSnapshotFixtures.event(title: "Standup", startDate: slot(week))
            .withOccurrenceOrigin(OccurrenceOrigin(series: recorded, slot: slot(week), edited: edited))
    }

    /// The series S deleted whole and recreated from its rules by its undo, as E1, in the recorded calendar.
    private func recreated() throws -> (FakeSeriesExceptionsStore, home: String) {
        let store = FakeSeriesExceptionsStore()
        store.seriesSlots = (0..<4).map { slot(Double($0)) }
        let series = UndoSnapshotFixtures.event(title: "Standup", weeklyOccurrences: 4, startDate: s0).withSeriesIdentity(recorded)
        _ = try SeriesExceptionsUndo.undoDeleteEvent(series, calendar: series.calendarIdentifier, in: store)
        return (store, series.calendarIdentifier)
    }

    private func undo(_ snapshot: EventSnapshot, in store: FakeSeriesExceptionsStore, home: String) throws -> (text: String, outcome: UndoEventOutcome, written: Int) {
        let before = store.events.count
        let (text, outcome) = try SeriesExceptionsUndo.undoDeleteOccurrence(snapshot, notCarriedOver: [], calendar: home, in: store)
        for written in store.events.dropFirst(before) {
            XCTAssertEqual(written.calendar, home, "written in the recorded calendar")
            XCTAssertEqual(written.start, snapshot.startDate, "at the time it had")
            XCTAssertFalse(written.hasRules, "as a one-off event")
        }
        return (text, outcome, store.events.count - before)
    }

    /// The whole sentence the answer has to end with, written out here apart from the constant that says it; what comes
    /// before it says nothing of another calendar and gives no advice to delete, since the one there can be another occurrence.
    private func saysItIsElsewhere(_ text: String) -> Bool {
        let sentence = ". The recurring event it belonged to is in another calendar now and holds this occurrence's original time there, so the occurrence may be in both calendars: check both"
        guard text.hasSuffix(sentence) else { return false }
        let before = String(text.dropLast(sentence.count))
        return saysNothingOfIt(before) && !before.lowercased().contains("delete ")
    }

    /// No part of that sentence: no other calendar, no original time there, no two calendars to check.
    private func saysNothingOfIt(_ text: String) -> Bool {
        !["another calendar", "original time", "both calendars", "check both"].contains { text.contains($0) }
    }

    // spectra-scenario: undo-history-discard / A series moved to another calendar holds the slot there / where the series is when the occurrence delete is undone
    func testTheAnswerSaysWhereTheSeriesHoldsTheSlot() throws {
        // Still in the recorded calendar.
        var (store, home) = try recreated()
        var answer = try undo(occurrence(1), in: store, home: home)
        XCTAssertEqual(answer.outcome, .occurrenceAlreadyHeld)
        XCTAssertTrue(answer.text.contains("is already restored by its series") && answer.text.contains("nothing was written"), answer.text)
        XCTAssertTrue(saysNothingOfIt(answer.text), answer.text)
        XCTAssertEqual(answer.written, 0)
        // In another calendar, with the slot.
        (store, home) = try recreated()
        store.moveSeries("E1", to: "other")
        answer = try undo(occurrence(1), in: store, home: home)
        XCTAssertEqual(answer.outcome, .occurrenceOneOffSlotElsewhere(notCarriedOver: []))
        XCTAssertEqual(answer.written, 1)
        XCTAssertTrue(saysItIsElsewhere(answer.text), answer.text)
        // In another calendar under a new identifier this server gave it.
        (store, home) = try recreated()
        store.renameSeries("E1", to: "G7", external: "X-G7")
        store.moveSeries("G7", to: "other")
        store.noteRename(from: "E1", to: "G7", externalIdentifier: "X-G7", calendar: "other")
        answer = try undo(occurrence(1), in: store, home: home)
        XCTAssertEqual(answer.outcome, .occurrenceOneOffSlotElsewhere(notCarriedOver: []))
        XCTAssertEqual(answer.written, 1)
        XCTAssertTrue(saysItIsElsewhere(answer.text), answer.text)
        // In another calendar, the occurrence still deleted there.
        (store, home) = try recreated()
        store.moveSeries("E1", to: "other")
        store.drop(try XCTUnwrap(store.events.first { $0.start == slot(1) }))
        answer = try undo(occurrence(1), in: store, home: home)
        XCTAssertEqual(answer.outcome, .occurrenceOneOff(notCarriedOver: []))
        XCTAssertEqual(answer.written, 1)
        XCTAssertTrue(saysNothingOfIt(answer.text), answer.text)
        // Another series there, tied only by the external identifier.
        store = FakeSeriesExceptionsStore()
        store.addSeries(id: "T", calendar: "other", title: "Standup", slots: [slot(0), slot(1)])
        for event in store.events { event.external = "X-S" }
        answer = try undo(occurrence(1), in: store, home: home)
        XCTAssertEqual(answer.outcome, .occurrenceOneOff(notCarriedOver: []))
        XCTAssertEqual(answer.written, 1)
        XCTAssertTrue(saysNothingOfIt(answer.text), answer.text)
    }

    /// The names are walked by event identifier: a recreation that kept the UID is one, a series that only shares it is not.
    func testTheSeriesIsFollowedByItsEventIdentifierOnly() throws {
        func ids(_ event: String?, _ external: String?) -> UndoPostState.OccurrenceIDs { .init(eventIdentifier: event, externalIdentifier: external) }
        var table = SeriesRecreations()
        table.note(ids("S", "U"), recreatedAs: ids("E1", "U"))
        table.note(ids("T", "U"), recreatedAs: ids("T2", "V"))
        table.noteRename(from: "E1", to: "G7", externalIdentifier: "W", calendarIdentifier: "B", hasRecurrenceRules: true, isDetached: false)
        table.note(ids("G7", "W"), recreatedAs: ids("E9", "X"))
        XCTAssertEqual(table.eventIdentifiers(of: ids("S", "U")), ["S", "E1", "G7", "E9"])
        XCTAssertEqual(table.eventIdentifiers(of: ids("S/RID=1", "U")), ["S", "E1", "G7", "E9"])
        XCTAssertEqual(table.eventIdentifiers(of: ids(nil, "U")), [])
        // T2 shares S's UID through T and holds the slot in another calendar: no word of it.
        let store = FakeSeriesExceptionsStore()
        store.noteRecreation(of: ids("T", "X-S"), as: ids("T2", "V"))
        store.addSeries(id: "T2", calendar: "other", title: "Standup", slots: [slot(1)])
        XCTAssertEqual(try undo(occurrence(1), in: store, home: "home").outcome, .occurrenceOneOff(notCarriedOver: []))
        // E1 kept S's UID.
        let kept = FakeSeriesExceptionsStore()
        kept.noteRecreation(of: recorded, as: ids("E1", "X-S"))
        kept.addSeries(id: "E1", calendar: "other", title: "Standup", slots: [slot(1)])
        XCTAssertEqual(try undo(occurrence(1), in: kept, home: "home").outcome, .occurrenceOneOffSlotElsewhere(notCarriedOver: []))
    }

    /// The occurrence deleted by its own identifier beside its series comes back through the event's undo.
    func testAnOccurrenceDeletedByItsOwnIdentifierSaysItToo() throws {
        let (store, home) = try recreated()
        store.moveSeries("E1", to: "other")
        let undone: (text: String, outcome: UndoEventOutcome?) = try SeriesExceptionsUndo.undoDeleteEvent(occurrence(1, edited: true), calendar: home, in: store)
        let (text, outcome) = (undone.text, undone.outcome)
        XCTAssertEqual(outcome, .occurrenceOneOffSlotElsewhere(notCarriedOver: []))
        XCTAssertTrue(saysItIsElsewhere(text), text)
        // A split move's source is written, so the copy is looked at as before.
        XCTAssertEqual(MoveByCopyUndo.Restore(text: text, outcome: outcome), .written(text))
        XCTAssertEqual(DeleteUndoFollow.decision(removedID: "S/RID=1", newID: "E2", isOccurrenceRecord: true, outcome: outcome), .none)
    }

    /// An occurrence there that only the series' UID ties to it (an identifier of its own) holds the slot too, since the
    /// series was found in that calendar with that UID; under another UID it does not.
    func testAnOccurrenceTiedByTheUIDItsSeriesHasThereHoldsTheSlot() throws {
        let rid = "/RID=\(Int(slot(1).timeIntervalSinceReferenceDate))"
        for (external, held) in [("X-E1" + rid, true), ("X-other" + rid, false)] {
            let (store, home) = try recreated()
            store.moveSeries("E1", to: "other")
            let there = try XCTUnwrap(store.events.first { $0.start == slot(1) })
            (there.id, there.external, there.detached, there.hasRules) = ("Z", external, true, false)
            let outcome = try undo(occurrence(1), in: store, home: home).outcome
            XCTAssertEqual(outcome, held ? .occurrenceOneOffSlotElsewhere(notCarriedOver: []) : .occurrenceOneOff(notCarriedOver: []), external)
        }
    }

    /// No other calendar is listed while the series is in the recorded one, or nowhere, or where the event under one of
    /// its identifiers no longer repeats.
    func testOtherCalendarsAreListedOnlyWhenTheSeriesIsInOne() throws {
        let store = FakeSeriesExceptionsStore()
        store.addSeries(id: "S", calendar: "home", title: "Standup", slots: [slot(0)])
        _ = try undo(occurrence(1), in: store, home: "home")
        XCTAssertEqual(store.log, ["holders", "save Standup"])
        let empty = FakeSeriesExceptionsStore()
        _ = try undo(occurrence(1), in: empty, home: "home")
        XCTAssertEqual(empty.log, ["holders", "save Standup"])
        let single = FakeSeriesExceptionsStore()
        single.add(.init(id: "S", external: "X-S", calendar: "other", title: "Standup", start: slot(1)))
        XCTAssertEqual(try undo(occurrence(1), in: single, home: "home").outcome, .occurrenceOneOff(notCarriedOver: []))
        XCTAssertEqual(single.log, ["holders", "save Standup"])
        // Only an occurrence edited on its own is left there, without its series.
        let left = FakeSeriesExceptionsStore()
        let edited = FakeSeriesExceptionsStore.Event(id: "S", external: "X-S", calendar: "other", title: "Standup", start: slot(1))
        edited.detached = true
        left.add(edited)
        XCTAssertEqual(try undo(occurrence(1), in: left, home: "home").outcome, .occurrenceOneOff(notCarriedOver: []))
        XCTAssertEqual(left.log, ["holders", "save Standup"])
    }

    func testABatchSaysHowMany() throws {
        let one = try XCTUnwrap(UndoOperation.batchLossNote(events: [.occurrenceOneOffSlotElsewhere(notCarriedOver: []), .occurrenceOneOff(notCarriedOver: [])]))
        XCTAssertTrue(one.contains("1 deleted occurrence came back as a one-off event while the recurring event it belonged to is in another calendar now"), one)
        let two = try XCTUnwrap(UndoOperation.batchLossNote(events: [.occurrenceOneOffSlotElsewhere(notCarriedOver: ["absolute_alarms"]), .occurrenceOneOffSlotElsewhere(notCarriedOver: [])]))
        XCTAssertTrue(two.contains("2 deleted occurrences came back as one-off events while the recurring events they belonged to are in another calendar now"), two)
        XCTAssertTrue(two.contains("check both for each"), two)
        XCTAssertTrue(two.contains("Not carried over: absolute_alarms"), two)
    }
}
