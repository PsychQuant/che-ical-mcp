import XCTest
@testable import CheICalMCP

/// #537: a move, a calendar change or their undos can give a series new identifiers. The check of #321
/// (`OccurrenceSlotGuard`) names a series only through the record's origin and `SeriesRecreations`, so the
/// rename is noted there as a link from the old name to the new one (`SeriesRecreations.noteRename`).
final class SeriesRenameTests: XCTestCase {
    private let day: TimeInterval = 86_400
    private let s0 = Date(timeIntervalSince1970: 1_800_000_000)
    private var s1: Date { s0.addingTimeInterval(7 * day) }
    private var s2: Date { s0.addingTimeInterval(14 * day) }
    private var s3: Date { s0.addingTimeInterval(21 * day) }

    private let recorded = UndoPostState.OccurrenceIDs(eventIdentifier: "S", externalIdentifier: "X-S")
    private func ids(_ event: String?, _ external: String?) -> UndoPostState.OccurrenceIDs {
        .init(eventIdentifier: event, externalIdentifier: external)
    }

    // MARK: - the link

    /// spec-example: undo-history-discard / A rename is noted as a name of the same series
    func testARenameAfterARecreationIsReachedFromTheRecordedSeries() {
        var table = SeriesRecreations()
        table.note(recorded, recreatedAs: ids("E1", "X-E1"))
        table.noteRename(from: "E1", to: "G7", externalIdentifier: "X-G7")
        table.noteRename(from: "G7", to: "G9", externalIdentifier: "X-G9")
        XCTAssertEqual(table.recreations(of: recorded), [ids("E1", "X-E1"), ids("G7", "X-G7"), ids("G9", "X-G9")])
    }

    /// A series renamed without having been recreated: the record's own series is the start of the walk.
    func testARenameOfTheRecordedSeriesItselfIsReached() {
        var table = SeriesRecreations()
        table.noteRename(from: "S", to: "G7", externalIdentifier: "X-G7")
        XCTAssertEqual(table.recreations(of: recorded), [ids("G7", "X-G7")])
    }

    /// The undo of a move can give the old identifier back: the walk ends, and both names are known.
    func testARenameBackToTheOldNameEnds() {
        var table = SeriesRecreations()
        table.note(recorded, recreatedAs: ids("E1", "X-E1"))
        table.noteRename(from: "E1", to: "G7", externalIdentifier: "X-G7")
        table.noteRename(from: "G7", to: "E1", externalIdentifier: "X-E1")
        XCTAssertEqual(table.recreations(of: recorded), [ids("E1", "X-E1"), ids("G7", "X-G7")])
    }

    /// Names are noted without the `/RID=` suffix of an occurrence edited on its own, as the series'
    /// names are (`OccurrenceOrigin.seriesIDs`): a move through such an occurrence's own identifier.
    func testTheSlotSuffixIsDropped() {
        var table = SeriesRecreations()
        table.noteRename(from: "S/RID=819511200", to: "G7/RID=819511200", externalIdentifier: "X-G7/RID=819511200")
        XCTAssertEqual(table.recreations(of: recorded), [ids("G7", "X-G7")])
    }

    /// spec-example: undo-history-discard / No name is noted for an unchanged identifier
    func testNoLinkWithoutANewIdentifier() {
        let cases: [(old: String, new: String?, external: String?)] = [
            ("S", nil, "X-G7"),                    // nothing read back
            ("S", "", "X-G7"),                     // an empty identifier is no change (`identifierChanged`)
            ("S", "S", "X-S"),                     // the same identifier
            ("S", "S/RID=819511200", "X-S"),       // the series read through an occurrence of itself
            ("S/RID=819511200", "S", "X-S"),
            ("", "G7", "X-G7"),                    // no old name to tie the new one to
        ]
        for (old, new, external) in cases {
            var table = SeriesRecreations()
            table.noteRename(from: old, to: new, externalIdentifier: external)
            XCTAssertEqual(table.recreations(of: recorded), [], "\(old) → \(String(describing: new))")
            XCTAssertEqual(table.recreations(of: ids("", "X-S")), [], "\(old) → \(String(describing: new)), by its external identifier")
        }
    }

    /// The rename of another event adds no name to this series.
    func testTheRenameOfAnotherEventAddsNothing() {
        var table = SeriesRecreations()
        table.note(recorded, recreatedAs: ids("E1", "X-E1"))
        table.noteRename(from: "T", to: "G7", externalIdentifier: "X-G7")
        XCTAssertEqual(table.recreations(of: recorded), [ids("E1", "X-E1")])
    }

    /// Not covered (as on `main`): the old name is noted by its event identifier only (its external
    /// identifier is not read before the save). A record that ties its occurrence to the series by the UID
    /// alone (an occurrence edited on its own under an unrelated identifier, `Z`) does not reach a rename
    /// noted before the whole-series delete and recreation, nor the recreated series.
    func testARecordTiedByTheOldUIDAloneDoesNotReachARenameNotedBeforeTheRecreation() {
        var table = SeriesRecreations()
        table.noteRename(from: "S", to: "G7", externalIdentifier: "X-G7")
        table.note(ids("G7", "X-G7"), recreatedAs: ids("E1", "X-E1"))
        XCTAssertEqual(table.recreations(of: ids("Z", "X-S")), [])
        XCTAssertEqual(table.recreations(of: recorded), [ids("G7", "X-G7"), ids("E1", "X-E1")], "by the event identifier it is reached")
    }

    // MARK: - the check of #321

    /// spec-example: undo-history-discard / An occurrence known by its external identifier only holds the slot
    /// Some stores give an occurrence edited on its own an unrelated identifier and keep the UID
    /// (`UndoPostState.isOccurrence`): after the rename it is tied to the series by the new UID alone.
    func testAnOccurrenceOfTheRenamedSeriesKnownByItsExternalIdentifierHoldsTheSlot() {
        let origin = OccurrenceOrigin(series: recorded, slot: s1)
        let holder = OccurrenceSlotGuard.SeriesHolder(ids: ids("Z-unrelated", "X-G7/RID=819511200"), slot: s1)
        var table = SeriesRecreations()
        table.note(recorded, recreatedAs: ids("E1", "X-E1"))
        XCTAssertFalse(OccurrenceSlotGuard.isHeld(origin, recreatedAs: table.recreations(of: recorded), by: [holder]),
                       "before the rename is noted, as on main")
        table.noteRename(from: "E1", to: "G7", externalIdentifier: "X-G7")
        XCTAssertTrue(OccurrenceSlotGuard.isHeld(origin, recreatedAs: table.recreations(of: recorded), by: [holder]))
        XCTAssertFalse(OccurrenceSlotGuard.isHeld(OccurrenceOrigin(series: recorded, slot: s2),
                                                  recreatedAs: table.recreations(of: recorded), by: [holder]), "another slot")
    }

    /// Never more than `main` holds for the series' own names: the rename adds names only, so a slot
    /// `main` reads as held stays held, and a holder of another series still does not hold it.
    func testTheRenameOnlyAddsNames() {
        let origin = OccurrenceOrigin(series: recorded, slot: s1)
        let holders: [[OccurrenceSlotGuard.SeriesHolder]] = [
            [.init(ids: ids("E1", "X-E1"), slot: s1)],
            [.init(ids: ids("G7", "X-G7"), slot: s1)],
            [.init(ids: ids("T", "X-T"), slot: s1)],
            [.init(ids: ids("G7", "X-G7"), slot: s2)],
            [],
        ]
        var before = SeriesRecreations()
        before.note(recorded, recreatedAs: ids("E1", "X-E1"))
        var after = before
        after.noteRename(from: "E1", to: "G7", externalIdentifier: "X-G7")
        let expected = [true, true, false, false, false]
        for (index, listed) in holders.enumerated() {
            let onMain = OccurrenceSlotGuard.isHeldOnMain(origin, recreatedAs: before.recreations(of: origin.series), by: listed)
            let now = OccurrenceSlotGuard.isHeld(origin, recreatedAs: after.recreations(of: origin.series), by: listed)
            XCTAssertTrue(!onMain || now, "case \(index): held on main, so held now")
            XCTAssertEqual(now, expected[index], "case \(index)")
        }
    }

    // MARK: - the undo, through the store

    /// The record of the whole-series delete of S, rules only.
    private var seriesS: EventSnapshot {
        UndoSnapshotFixtures.event(title: "Standup", weeklyOccurrences: 4, startDate: s0).withSeriesIdentity(recorded)
    }

    /// The sequence of #537 on the in-memory store: one occurrence of S deleted, S deleted whole and its
    /// undo recreated it from its rules (E1), then a move gave it new identifiers (G7) and the store moved it
    /// back under them. Each run's own fake: `main` writes a second event at the slot; this server writes nothing.
    private func renamedStore(notingTheRename: Bool) throws -> (FakeSeriesExceptionsStore, String) {
        let store = FakeSeriesExceptionsStore()
        store.seriesSlots = [s0, s1, s2, s3]
        let series = seriesS
        _ = try SeriesExceptionsUndo.undoDeleteEvent(series, calendar: series.calendarIdentifier, in: store)
        store.renameSeries("E1", to: "G7", external: "X-G7")
        if notingTheRename { store.noteRename(from: "E1", to: "G7", externalIdentifier: "X-G7") }
        return (store, series.calendarIdentifier)
    }

    /// spec-example: undo-history-discard / A recreated series renamed by a move holds the slot
    func testTheUndoOfAnOccurrenceDeleteWritesNothingWhereTheRenamedSeriesHoldsTheSlot() throws {
        let occurrence = UndoSnapshotFixtures.event(title: "Standup", startDate: s1)
            .withOccurrenceOrigin(OccurrenceOrigin(series: recorded, slot: s1))

        let (store, calendar) = try renamedStore(notingTheRename: true)
        let (text, outcome) = try SeriesExceptionsUndo.undoDeleteOccurrence(occurrence, notCarriedOver: [], calendar: calendar, in: store)
        XCTAssertEqual(outcome, .occurrenceAlreadyHeld)
        XCTAssertEqual(text, UndoOperation.occurrenceAlreadyRestoredMessage(title: "Standup", edited: false))
        XCTAssertEqual(store.log.filter { $0.hasPrefix("save") }, ["save series Standup"], "only the series was saved")
        XCTAssertEqual(store.events.filter { $0.start == s1 }.count, 1, "one event at the slot")

        // `main`, which notes nothing for the move: the slot reads as free and a second event is written.
        let (onMain, onMainCalendar) = try renamedStore(notingTheRename: false)
        let (_, mainOutcome) = try SeriesUndoOnMain.undoDeleteOccurrence(occurrence, notCarriedOver: [], calendar: onMainCalendar, in: onMain)
        XCTAssertEqual(mainOutcome, .occurrenceOneOff(notCarriedOver: []))
        XCTAssertEqual(onMain.events.filter { $0.start == s1 }.count, 2, "main: two events at the slot")
    }

    /// The rule-less whole-series delete of an occurrence edited on its own (PR #318 round 3) is guarded the same way.
    func testTheDeleteRecordOfAnEditedOccurrenceIsGuardedAfterTheRename() throws {
        let detached = UndoSnapshotFixtures.event(title: "Standup moved", startDate: s1.addingTimeInterval(1800))
            .withOccurrenceOrigin(OccurrenceOrigin(series: recorded, slot: s1, edited: true))
        let (store, calendar) = try renamedStore(notingTheRename: true)
        let (_, outcome) = try SeriesExceptionsUndo.undoDeleteEvent(detached, calendar: calendar, in: store)
        XCTAssertEqual(outcome, .editedOccurrenceAlreadyHeld)
        XCTAssertEqual(store.log.filter { $0.hasPrefix("save") }, ["save series Standup"])
    }

    /// Where the renamed series does not hold the slot (another slot), the one-off is written as on `main`.
    func testTheOneOffIsWrittenWhereTheRenamedSeriesDoesNotHoldTheSlot() throws {
        let between = s1.addingTimeInterval(3 * day)
        let occurrence = UndoSnapshotFixtures.event(title: "Standup", startDate: between)
            .withOccurrenceOrigin(OccurrenceOrigin(series: recorded, slot: between))
        let (store, calendar) = try renamedStore(notingTheRename: true)
        let (_, outcome) = try SeriesExceptionsUndo.undoDeleteOccurrence(occurrence, notCarriedOver: [], calendar: calendar, in: store)
        XCTAssertEqual(outcome, .occurrenceOneOff(notCarriedOver: []))
        XCTAssertEqual(store.log.filter { $0.hasPrefix("save") }, ["save series Standup", "save Standup"])
    }
}
