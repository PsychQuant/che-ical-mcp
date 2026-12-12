import XCTest
@testable import CheICalMCP

/// #537: a move, a calendar change or their undos can give a series new identifiers. The check of #321
/// (`OccurrenceSlotGuard`) named a series only through the record's origin and the recreations noted in
/// `SeriesRecreations`. Renames are noted apart (`SeriesRecreations.noteRename`), and the check compares
/// holders with `main`'s names followed by the names renames give (`aliases(of:)`), so it never loses a
/// name `main` has.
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
    private func alias(_ event: String?, _ external: String?, _ calendar: String?) -> SeriesAlias {
        SeriesAlias(ids: ids(event, external), calendarIdentifier: calendar)
    }
    private func rename(_ table: inout SeriesRecreations, _ old: String, _ new: String?, _ external: String?,
                        calendar: String? = "A", rules: Bool = true, detached: Bool = false) {
        table.noteRename(from: old, to: new, externalIdentifier: external, calendarIdentifier: calendar,
                         hasRecurrenceRules: rules, isDetached: detached)
    }

    /// The check as `seriesHoldsSlot` composes it: `main`'s names, then the renamed names for the
    /// calendar the holders were listed in. By default every renamed series is still in the listed
    /// calendar with the UID of its latest rename.
    private func isHeld(_ origin: OccurrenceOrigin, _ table: SeriesRecreations, listedIn calendar: String,
                        by holders: [OccurrenceSlotGuard.SeriesHolder]) -> Bool {
        let aliases = table.aliases(of: origin.series)
        let place: (String) -> EventPlace? = { id in
            EventPlace(calendarIdentifier: calendar, externalIdentifier: aliases.last { $0.ids.eventIdentifier == id }?.ids.externalIdentifier)
        }
        return OccurrenceSlotGuard.isHeld(origin, recreatedAs: table.recreations(of: origin.series)
                                          + aliases.map { $0.idsForCheck(listedIn: calendar, place: place) }, by: holders)
    }
    private func isHeldOnMain(_ origin: OccurrenceOrigin, _ table: SeriesRecreations, by holders: [OccurrenceSlotGuard.SeriesHolder]) -> Bool {
        OccurrenceSlotGuard.isHeldOnMain(origin, recreatedAs: table.recreations(of: origin.series), by: holders)
    }

    // MARK: - the names

    /// spec-example: undo-history-discard / A rename is noted as a name of the same series
    func testARenameAfterARecreationIsReachedFromTheRecordedSeries() {
        var table = SeriesRecreations()
        table.note(recorded, recreatedAs: ids("E1", "X-E1"))
        rename(&table, "E1", "G7", "X-G7")
        rename(&table, "G7", "G9", "X-G9", calendar: "B")
        XCTAssertEqual(table.aliases(of: recorded), [alias("G7", "X-G7", "A"), alias("G9", "X-G9", "B")])
        XCTAssertEqual(table.recreations(of: recorded), [ids("E1", "X-E1")], "main's walk is unchanged")
    }

    func testARenameOfTheRecordedSeriesItselfIsReached() {
        var table = SeriesRecreations()
        rename(&table, "S", "G7", "X-G7")
        XCTAssertEqual(table.aliases(of: recorded), [alias("G7", "X-G7", "A")])
    }

    /// The undo of a move can give the old identifier back: the walk ends.
    func testARenameBackToTheOldNameEnds() {
        var table = SeriesRecreations()
        table.note(recorded, recreatedAs: ids("E1", "X-E1"))
        rename(&table, "E1", "G7", "X-G7")
        rename(&table, "G7", "E1", "X-E1")
        XCTAssertEqual(table.aliases(of: recorded), [alias("G7", "X-G7", "A"), alias("E1", "X-E1", "A")],
                       "round 2: the rename back is kept, the walk does not go round again")
    }

    /// spec-example: undo-history-discard / A rename that keeps the UID still leads to the next one
    /// PR #655 round 1: the walk skipped a name sharing an external identifier with one already found,
    /// so after a rename that kept the UID the next rename was never reached.
    func testARenameThatKeepsTheUIDStillLeadsToTheNextRename() {
        var table = SeriesRecreations()
        table.note(recorded, recreatedAs: ids("E1", "X1"))
        rename(&table, "E1", "G7", "X1")
        rename(&table, "G7", "G9", "X9")
        XCTAssertEqual(table.aliases(of: recorded), [alias("G7", "X1", "A"), alias("G9", "X9", "A")])
        let origin = OccurrenceOrigin(series: recorded, slot: s1)
        let holder = OccurrenceSlotGuard.SeriesHolder(ids: ids("G9", "X9"), slot: s1)
        XCTAssertFalse(isHeldOnMain(origin, table, by: [holder]), "main does not know G9")
        XCTAssertTrue(isHeld(origin, table, listedIn: "A", by: [holder]))
    }

    /// Mutation R9 (round 2): two renames in a row that both keep the UID still lead to the third.
    func testTwoRenamesThatKeepTheUIDStillLeadToTheThird() {
        var table = SeriesRecreations()
        table.note(recorded, recreatedAs: ids("E1", "X1"))
        rename(&table, "E1", "G7", "X1")
        rename(&table, "G7", "G9", "X1")
        rename(&table, "G9", "G11", "X11")
        XCTAssertEqual(table.aliases(of: recorded).map(\.ids.eventIdentifier), ["G7", "G9", "G11"])
    }

    /// Mutation R12 (round 2): a renamed UID counts only where the rename's calendar is known, non-empty
    /// and the one listed.
    func testARenamedUIDCountsOnlyInAKnownMatchingCalendar() {
        func at(_ calendar: String, _ external: String?) -> (String) -> EventPlace? {
            { _ in EventPlace(calendarIdentifier: calendar, externalIdentifier: external) }
        }
        XCTAssertEqual(alias("G7", "U", "B").idsForCheck(listedIn: "B", place: at("B", "U")), ids("G7", "U"))
        XCTAssertEqual(alias("G7", "U", "B").idsForCheck(listedIn: "B", place: at("B", "U/RID=819511200")), ids("G7", "U"),
                       "read back through an occurrence of the series")
        XCTAssertEqual(alias("G7", "U", "B").idsForCheck(listedIn: "A", place: at("A", "U")), ids("G7", nil))
        XCTAssertEqual(alias("G7", "U", nil).idsForCheck(listedIn: "A", place: at("A", "U")), ids("G7", nil), "no calendar noted")
        XCTAssertEqual(alias("G7", "U", "").idsForCheck(listedIn: "", place: at("", "U")), ids("G7", nil), "an empty calendar identifier")
        // Round 2, MEDIUM 3: only while the renamed series is still in that calendar.
        XCTAssertEqual(alias("G7", "U", "B").idsForCheck(listedIn: "B", place: at("A", "U")), ids("G7", nil), "moved out of B")
        XCTAssertEqual(alias("G7", "U", "B").idsForCheck(listedIn: "B", place: { _ in nil }), ids("G7", nil),
                       "not found, or the lookup failed: not counted")
        // Round 3, MEDIUM 1: and only while it reads back with that UID.
        XCTAssertEqual(alias("G7", "U", "B").idsForCheck(listedIn: "B", place: at("B", "V")), ids("G7", nil), "another UID now")
        XCTAssertEqual(alias("G7", "U", "B").idsForCheck(listedIn: "B", place: at("B", nil)), ids("G7", nil), "no UID read back")
        XCTAssertEqual(alias("G7", nil, "B").idsForCheck(listedIn: "B", place: at("B", nil)), ids("G7", nil), "no UID noted")
        var asked: [String] = []
        _ = alias("G7", "U", "B").idsForCheck(listedIn: "B", place: { asked.append($0); return EventPlace(calendarIdentifier: "B", externalIdentifier: "U") })
        XCTAssertEqual(asked, ["G7"], "where the renamed series' own event identifier is")
    }

    /// spec-example: undo-history-discard / A rename never hides a name main reaches
    /// PR #655 round 1: a rename `S → G7/U2` noted before the recreations `S → E1 → E2/U2` made the walk
    /// drop `E2` (same UID as `G7`), and a holder known as `E2` alone read as free where `main` held it.
    func testAnEarlierRenameDoesNotHideANameMainReaches() {
        var table = SeriesRecreations()
        rename(&table, "S", "G7", "U2")
        table.note(recorded, recreatedAs: ids("E1", "U1"))
        table.note(ids("E1", "U1"), recreatedAs: ids("E2", "U2"))
        let origin = OccurrenceOrigin(series: recorded, slot: s1)
        let holder = OccurrenceSlotGuard.SeriesHolder(ids: ids("E2", nil), slot: s1)
        XCTAssertTrue(isHeldOnMain(origin, table, by: [holder]))
        XCTAssertTrue(isHeld(origin, table, listedIn: "A", by: [holder]))
        XCTAssertEqual(table.recreations(of: recorded), [ids("E1", "U1"), ids("E2", "U2")])
    }

    /// Round 2 (LOW 6): an empty event identifier is never walked from or returned. Neither the recorded
    /// series' empty identifier nor a recreation link with one leads anywhere (`main` ties these by UID).
    func testAnEmptyEventIdentifierLeadsNowhere() {
        var table = SeriesRecreations()
        table.note(ids("", "X"), recreatedAs: ids("E9", "X9"))
        table.note(recorded, recreatedAs: ids("", "Y"))
        XCTAssertEqual(table.aliases(of: ids("", "X-S")), [])
        XCTAssertEqual(table.aliases(of: recorded), [])
    }

    /// Round-3 mutants Q2, Q4, Q6, Q8: what the alias walk returns, shape by shape.
    func testTheAliasWalkReturnsEachRenamedNameOnceAndOnlyByEventIdentifier() {
        // Q2: a recreation link is followed by its recorded event identifier only, not by a UID the
        // renamed name shares with it.
        var shared = SeriesRecreations()
        rename(&shared, "S", "G7", "V")
        shared.note(ids("T", "V"), recreatedAs: ids("T2", "X-T2"))
        XCTAssertEqual(shared.aliases(of: recorded), [alias("G7", "V", "A")])
        // Q4: the same renamed name met along two paths is returned once.
        var twice = SeriesRecreations()
        twice.note(recorded, recreatedAs: ids("E1", "X-E1"))
        rename(&twice, "S", "G7", "X-G7")
        rename(&twice, "E1", "G7", "X-G7")
        XCTAssertEqual(twice.aliases(of: recorded), [alias("G7", "X-G7", "A")])
        // Q6: a recreation with an empty event identifier, reached through a rename, is not returned.
        var empty = SeriesRecreations()
        rename(&empty, "S", "G7", "X-G7")
        empty.note(ids("G7", "X-G7"), recreatedAs: ids("", "Y"))
        XCTAssertEqual(empty.aliases(of: recorded), [alias("G7", "X-G7", "A")])
        // Q8, round 3 (MEDIUM 2): the walk does not start at a name `main` reaches by UID only.
        var byUID = SeriesRecreations()
        byUID.note(ids("Q", "X-S"), recreatedAs: ids("E1", "X-E1"))
        rename(&byUID, "E1", "G7", "X-G7")
        XCTAssertEqual(byUID.recreations(of: recorded), [ids("E1", "X-E1")], "main reaches E1 by the UID X-S")
        XCTAssertEqual(byUID.aliases(of: recorded), [])
        // It does start at one reached by event identifier.
        var byID = SeriesRecreations()
        byID.note(ids("S", "X-Q"), recreatedAs: ids("E1", "X-E1"))
        rename(&byID, "E1", "G7", "X-G7")
        XCTAssertEqual(byID.aliases(of: recorded), [alias("G7", "X-G7", "A")])
    }

    /// Round 2 (LOW 7): at most `maxRenames` distinct renames are kept, dropping the one noted first.
    func testTheRenameTableKeepsTheNewest() {
        var table = SeriesRecreations()
        for index in 0...SeriesRecreations.maxRenames { rename(&table, "S\(index)", "S\(index + 1)", "X\(index + 1)") }
        XCTAssertEqual(table.renames.count, SeriesRecreations.maxRenames)
        XCTAssertEqual(table.renames.first?.from, "S1")
        XCTAssertEqual(table.renames.last?.from, "S\(SeriesRecreations.maxRenames)")
    }

    /// spec-example: undo-history-discard / A rename noted again keeps its first place
    /// #658: noting a rename already in the table changes nothing, so it keeps the place it was first
    /// noted in and is dropped first, although it just happened again.
    func testARenameNotedAgainKeepsItsFirstPlace() {
        XCTAssertEqual(SeriesRecreations.maxRenames, 512, "the cap the spec, the CHANGELOG and the release gate state")
        var table = SeriesRecreations()
        rename(&table, "A", "A1", "X-A1")
        rename(&table, "B", "B1", "X-B1")
        rename(&table, "A", "A1", "X-A1")
        XCTAssertEqual(table.renames.map(\.from), ["A", "B"])
        for index in 0..<(SeriesRecreations.maxRenames - 2) { rename(&table, "S\(index)", "T\(index)", "X-T\(index)") }
        XCTAssertEqual(table.renames.count, SeriesRecreations.maxRenames)
        XCTAssertEqual(table.renames.first?.from, "A", "at the cap nothing is dropped yet")
        rename(&table, "C", "C1", "X-C1")
        XCTAssertEqual(table.renames.count, SeriesRecreations.maxRenames)
        XCTAssertFalse(table.renames.contains { $0.from == "A" }, "the rename noted again is dropped first")
        XCTAssertEqual(table.renames.first?.from, "B")
        XCTAssertEqual(table.renames.last?.from, "C")
    }

    /// Names are noted without the `/RID=` suffix of an occurrence edited on its own.
    func testTheSlotSuffixIsDropped() {
        var table = SeriesRecreations()
        rename(&table, "S/RID=819511200", "G7/RID=819511200", "X-G7/RID=819511200", rules: false, detached: true)
        XCTAssertEqual(table.renames, [SeriesRename(from: "S", to: alias("G7", "X-G7", "A"))])
    }

    /// spec-example: undo-history-discard / No name is noted for an unchanged identifier
    /// PR #655 round 1 (LOW): asserted on the noted renames, not on the walk, which skips a self-link anyway.
    func testNoRenameIsNotedWithoutANewIdentifier() {
        let cases: [(old: String, new: String?)] = [
            ("S", nil),                    // nothing read back
            ("S", ""),                     // an empty identifier is no change (`identifierChanged`)
            ("S", "S"),                    // the same identifier
            ("S", "S/RID=819511200"),      // the series read through an occurrence of itself
            ("S/RID=819511200", "S"),
            ("", "G7"),                    // no old name to tie the new one to
        ]
        for (old, new) in cases {
            var table = SeriesRecreations()
            rename(&table, old, new, "X-G7")
            XCTAssertEqual(table.renames, [], "\(old) → \(String(describing: new))")
        }
    }

    /// PR #655 round 1 (LOW): a one-off event holds no slot, so its rename is not noted; one with rules,
    /// detached, or whose new identifier carries `/RID=` is. The same rename twice is noted once.
    func testOnlyASeriesRenameIsNotedAndOnce() {
        var table = SeriesRecreations()
        rename(&table, "E", "F", "X-F", rules: false)
        XCTAssertEqual(table.renames, [], "a one-off event")
        rename(&table, "S", "G7", "X-G7")
        rename(&table, "S", "G7", "X-G7")
        rename(&table, "T", "H1", "X-H1", rules: false, detached: true)
        rename(&table, "V", "K1/RID=819511200", "X-K1", rules: false)
        XCTAssertEqual(table.renames.map(\.from), ["S", "T", "V"])
    }

    func testTheRenameOfAnotherEventAddsNothing() {
        var table = SeriesRecreations()
        table.note(recorded, recreatedAs: ids("E1", "X-E1"))
        rename(&table, "T", "G7", "X-G7")
        XCTAssertEqual(table.aliases(of: recorded), [])
    }

    /// A series renamed and then deleted whole and recreated: the recreation noted under the new name is
    /// reached through it, by its event identifier.
    func testARecreationOfARenamedSeriesIsReached() {
        var table = SeriesRecreations()
        rename(&table, "S", "G7", "X-G7")
        table.note(ids("G7", "X-G7"), recreatedAs: ids("E1", "X-E1"))
        XCTAssertEqual(table.aliases(of: recorded), [alias("G7", "X-G7", "A"), alias("E1", nil, nil)])
    }

    /// Not covered (as on `main`): the walk starts at the record's own event identifier and follows event
    /// identifiers only. A record that ties its occurrence to the series by the UID alone (an occurrence
    /// edited on its own under an unrelated identifier, `Z`) reaches neither a rename nor the recreation
    /// that followed it. This test runs the rename noted before the whole-series delete and its undo.
    func testARecordTiedByTheOldUIDAloneDoesNotReachARenameNotedBeforeTheRecreation() {
        var table = SeriesRecreations()
        rename(&table, "S", "G7", "X-G7")
        table.note(ids("G7", "X-G7"), recreatedAs: ids("E1", "X-E1"))
        XCTAssertEqual(table.aliases(of: ids("Z", "X-S")), [])
        XCTAssertEqual(table.recreations(of: ids("Z", "X-S")), [])
    }

    // MARK: - the check of #321

    /// spec-example: undo-history-discard / An occurrence known by its external identifier only holds the slot in the renamed calendar
    /// A store that gives an occurrence edited on its own an unrelated identifier keeps the UID
    /// (`UndoPostState.isOccurrence`): after the rename it is tied to the series by the new UID, in the
    /// calendar the rename was noted in.
    func testAnOccurrenceKnownByItsExternalIdentifierHoldsTheSlotInTheRenamedCalendar() {
        let origin = OccurrenceOrigin(series: recorded, slot: s1)
        let holder = OccurrenceSlotGuard.SeriesHolder(ids: ids("Z-unrelated", "X-G7/RID=819511200"), slot: s1)
        var table = SeriesRecreations()
        table.note(recorded, recreatedAs: ids("E1", "X-E1"))
        XCTAssertFalse(isHeld(origin, table, listedIn: "A", by: [holder]), "before the rename is noted, as on main")
        rename(&table, "E1", "G7", "X-G7", calendar: "A")
        XCTAssertTrue(isHeld(origin, table, listedIn: "A", by: [holder]))
        XCTAssertFalse(isHeld(OccurrenceOrigin(series: recorded, slot: s2), table, listedIn: "A", by: [holder]), "another slot")
    }

    /// spec-example: undo-history-discard / A series in another calendar sharing the UID does not hold the slot
    /// PR #655 round 1 (Codex): the new UID was compared in every calendar, so an unrelated series with that
    /// UID in the calendar the occurrence is restored into held its slot. `main` writes the occurrence there.
    func testASeriesSharingTheUIDInAnotherCalendarDoesNotHoldTheSlot() {
        let origin = OccurrenceOrigin(series: recorded, slot: s1)
        var table = SeriesRecreations()
        rename(&table, "S", "G7", "U", calendar: "B")
        let unrelated = OccurrenceSlotGuard.SeriesHolder(ids: ids("T", "U"), slot: s1)
        XCTAssertFalse(isHeldOnMain(origin, table, by: [unrelated]))
        XCTAssertFalse(isHeld(origin, table, listedIn: "A", by: [unrelated]), "listed in A, the rename was noted in B")
        XCTAssertTrue(isHeld(origin, table, listedIn: "B", by: [OccurrenceSlotGuard.SeriesHolder(ids: ids("Z", "U/RID=1"), slot: s1)]),
                      "in B the UID ties the occurrence to the series")
        XCTAssertTrue(isHeld(origin, table, listedIn: "A", by: [OccurrenceSlotGuard.SeriesHolder(ids: ids("G7", "U"), slot: s1)]),
                      "the event identifier holds in any calendar")
    }

    /// Never fewer than `main` holds: `main`'s names come first, unchanged, and renames only add names.
    func testTheRenameOnlyAddsNames() {
        let origin = OccurrenceOrigin(series: recorded, slot: s1)
        let holders: [[OccurrenceSlotGuard.SeriesHolder]] = [
            [.init(ids: ids("E1", "X-E1"), slot: s1)],
            [.init(ids: ids("E2", nil), slot: s1)],
            [.init(ids: ids(nil, "X-E1"), slot: s1)],
            [.init(ids: ids("G7", "X-G7"), slot: s1)],
            [.init(ids: ids("G8", nil), slot: s1)],
            [.init(ids: ids("T", "X-T"), slot: s1)],
            [.init(ids: ids("G7", "X-G7"), slot: s2)],
            [],
        ]
        var table = SeriesRecreations()
        table.note(recorded, recreatedAs: ids("E1", "X-E1"))
        table.note(ids("E1", "X-E1"), recreatedAs: ids("E2", "X-G7"))
        rename(&table, "S", "G7", "X-G7")
        rename(&table, "E1", "G8", "X-E1")
        let expected = [true, true, true, true, true, false, false, false]
        XCTAssertFalse(isHeldOnMain(origin, table, by: holders[4]), "G8 is a name only the rename gives")
        for (index, listed) in holders.enumerated() {
            let onMain = isHeldOnMain(origin, table, by: listed)
            for calendar in ["A", "B"] {
                let now = isHeld(origin, table, listedIn: calendar, by: listed)
                // Holds for any table by construction (`main`'s names come first, unchanged); kept as the
                // statement, not as evidence. The equality below is what tells the cases apart.
                XCTAssertTrue(!onMain || now, "case \(index) in \(calendar): held on main, so held now")
                XCTAssertEqual(now, expected[index], "case \(index) in \(calendar)")
            }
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
        if notingTheRename { store.noteRename(from: "E1", to: "G7", externalIdentifier: "X-G7", calendar: series.calendarIdentifier) }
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
        // #660, the maintainer's decision of 2026-12-10 (https://github.com/PsychQuant/che-ical-mcp/issues/660#issuecomment-7573910288):
        // an occurrence moved on its own whose slot the series really brought back cannot be told from a stale
        // slot, so its undo is refused (nothing written, the entry kept), where `main` answered held. An
        // occurrence edited in place (its start on its slot) keeps the held answer.
        XCTAssertThrowsError(try SeriesExceptionsUndo.undoDeleteEvent(detached, calendar: calendar, in: store)) { error in
            XCTAssertFalse(error is UnrecoverableUndoError, "the entry is kept")
            XCTAssertTrue(error.localizedDescription.contains("cannot decide"), error.localizedDescription)
        }
        XCTAssertEqual(store.log.filter { $0.hasPrefix("save") }, ["save series Standup"])
        let inPlace = UndoSnapshotFixtures.event(title: "Standup retitled", startDate: s1)
            .withOccurrenceOrigin(OccurrenceOrigin(series: recorded, slot: s1, edited: true))
        let (_, outcome) = try SeriesExceptionsUndo.undoDeleteEvent(inPlace, calendar: calendar, in: store)
        XCTAssertEqual(outcome, .editedOccurrenceAlreadyHeld, "after the rename, an occurrence edited in place is held")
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

    /// PR #655 round 1 (Codex), through the store: the series was renamed in another calendar (B) and the
    /// occurrence is restored into its recorded calendar, where an unrelated series uses the same UID at the
    /// slot. As on `main`, the occurrence is written.
    func testAnUnrelatedSeriesWithTheRenamedUIDInTheRecordedCalendarDoesNotStopTheRestore() throws {
        let occurrence = UndoSnapshotFixtures.event(title: "Standup", startDate: s1)
            .withOccurrenceOrigin(OccurrenceOrigin(series: recorded, slot: s1))
        func store() -> FakeSeriesExceptionsStore {
            let store = FakeSeriesExceptionsStore()
            store.addSeries(id: "T", calendar: occurrence.calendarIdentifier, title: "Other", slots: [s0, s1])
            store.renameSeries("T", to: "T", external: "U")
            return store
        }
        let renamed = store()
        renamed.noteRename(from: "S", to: "G7", externalIdentifier: "U", calendar: "B")
        let (_, outcome) = try SeriesExceptionsUndo.undoDeleteOccurrence(occurrence, notCarriedOver: [], calendar: occurrence.calendarIdentifier, in: renamed)
        XCTAssertEqual(outcome, .occurrenceOneOff(notCarriedOver: []))
        let onMain = store()
        let (_, mainOutcome) = try SeriesUndoOnMain.undoDeleteOccurrence(occurrence, notCarriedOver: [], calendar: occurrence.calendarIdentifier, in: onMain)
        XCTAssertEqual(mainOutcome, outcome)
    }
    // MARK: - PR #655 round 2 (Codex)

    /// spec-example: undo-history-discard / A renamed name does not reach an unrelated series through a shared UID
    /// Round 2, MEDIUM 1: `aliases(of:)` followed the recreations of a renamed series through `main`'s walk,
    /// whose second hop matches by UID: `G7 → E1/V`, then an unrelated `T/V → T2` through `V`. A `T2`
    /// occurrence in the calendar then held the slot. `main` writes the occurrence.
    func testARenamedNameDoesNotReachAnUnrelatedSeriesThroughASharedUID() throws {
        let occurrence = UndoSnapshotFixtures.event(title: "Standup", startDate: s1)
            .withOccurrenceOrigin(OccurrenceOrigin(series: recorded, slot: s1))
        let calendar = occurrence.calendarIdentifier
        func store() -> FakeSeriesExceptionsStore {
            let store = FakeSeriesExceptionsStore()
            store.addSeries(id: "T2", calendar: calendar, title: "Other", slots: [s0, s1])
            store.noteRecreation(of: ids("G7", nil), as: ids("E1", "V"))
            store.noteRecreation(of: ids("T", "V"), as: ids("T2", "X-T2"))
            return store
        }
        let renamed = store()
        renamed.noteRename(from: "S", to: "G7", externalIdentifier: "X-G7", calendar: "B")
        let (_, outcome) = try SeriesExceptionsUndo.undoDeleteOccurrence(occurrence, notCarriedOver: [], calendar: calendar, in: renamed)
        let onMain = store()
        let (_, mainOutcome) = try SeriesUndoOnMain.undoDeleteOccurrence(occurrence, notCarriedOver: [], calendar: calendar, in: onMain)
        XCTAssertEqual(mainOutcome, .occurrenceOneOff(notCarriedOver: []))
        XCTAssertEqual(outcome, mainOutcome)
    }

    /// spec-example: undo-history-discard / A rename back to a known event identifier keeps its new UID
    /// Round 2, MEDIUM 2: `E1/X1` (a name `main` reaches) was moved to B as `G7` and back to A as `E1/X9`.
    /// The walk had already visited `E1`, so it dropped the alias carrying `X9`, and an occurrence of the
    /// series known in A by `X9` alone did not hold the slot.
    func testARenameBackToAKnownEventIdentifierKeepsItsNewUID() throws {
        let occurrence = UndoSnapshotFixtures.event(title: "Standup", startDate: s1)
            .withOccurrenceOrigin(OccurrenceOrigin(series: recorded, slot: s1))
        let calendar = occurrence.calendarIdentifier
        let store = FakeSeriesExceptionsStore()
        store.addSeries(id: "E1", calendar: calendar, title: "Standup", slots: [s0, s2])
        store.renameSeries("E1", to: "E1", external: "X9")
        store.add(FakeSeriesExceptionsStore.Event(id: "Z", external: "X9/RID=\(Int(s1.timeIntervalSinceReferenceDate))", calendar: calendar, title: "Standup",
                                                  start: s1, occurrenceDate: s1, detached: true))
        store.noteRecreation(of: recorded, as: ids("E1", "X1"))
        store.noteRename(from: "E1", to: "G7", externalIdentifier: "X7", calendar: "B")
        store.noteRename(from: "G7", to: "E1", externalIdentifier: "X9", calendar: calendar)
        XCTAssertFalse(SeriesUndoOnMain.seriesHoldsSlot(OccurrenceOrigin(series: recorded, slot: s1), length: 3600, calendar: calendar, in: store),
                       "main does not know X9")
        let (_, outcome) = try SeriesExceptionsUndo.undoDeleteOccurrence(occurrence, notCarriedOver: [], calendar: calendar, in: store)
        XCTAssertEqual(outcome, .occurrenceAlreadyHeld)
    }

    /// spec-example: undo-history-discard / A renamed UID stops counting once the series left the calendar
    /// Round 2, MEDIUM 3: `S` was renamed `G9/U` in A, then moved out of A; an unrelated series with the
    /// UID `U` in A held the slot through the old alias. `main`, which never learned `U` for `S`, writes.
    func testARenamedUIDStopsCountingOnceTheSeriesLeftTheCalendar() throws {
        let occurrence = UndoSnapshotFixtures.event(title: "Standup", startDate: s1)
            .withOccurrenceOrigin(OccurrenceOrigin(series: recorded, slot: s1))
        let calendar = occurrence.calendarIdentifier
        func store() -> FakeSeriesExceptionsStore {
            let store = FakeSeriesExceptionsStore()
            store.addSeries(id: "G9", calendar: calendar, title: "Standup", slots: [s0, s2])
            store.moveSeries("G9", to: "B")
            store.addSeries(id: "T", calendar: calendar, title: "Other", slots: [s0, s1])
            store.renameSeries("T", to: "T", external: "U")
            return store
        }
        let renamed = store()
        renamed.noteRename(from: "S", to: "G9", externalIdentifier: "U", calendar: calendar)
        let (_, outcome) = try SeriesExceptionsUndo.undoDeleteOccurrence(occurrence, notCarriedOver: [], calendar: calendar, in: renamed)
        let onMain = store()
        let (_, mainOutcome) = try SeriesUndoOnMain.undoDeleteOccurrence(occurrence, notCarriedOver: [], calendar: calendar, in: onMain)
        XCTAssertEqual(mainOutcome, .occurrenceOneOff(notCarriedOver: []))
        XCTAssertEqual(outcome, mainOutcome)
    }
    // MARK: - PR #655 round 3 (Codex)

    /// spec-example: undo-history-discard / A renamed UID stops counting once the series reads back with another UID
    /// Round 3, MEDIUM 1: `S` was renamed `E1/U` in A, left, and came back as `E1/V`. `E1` is in A, so the
    /// old UID `U` counted, and an unrelated series with `U` in A held the slot. `main`, which never
    /// learned `U` for `S`, writes the occurrence.
    func testARenamedUIDStopsCountingOnceTheSeriesReadsBackWithAnotherUID() throws {
        let occurrence = UndoSnapshotFixtures.event(title: "Standup", startDate: s1)
            .withOccurrenceOrigin(OccurrenceOrigin(series: recorded, slot: s1))
        let calendar = occurrence.calendarIdentifier
        func store() -> FakeSeriesExceptionsStore {
            let store = FakeSeriesExceptionsStore()
            store.addSeries(id: "E1", calendar: calendar, title: "Standup", slots: [s0, s2])
            store.renameSeries("E1", to: "E1", external: "V")
            store.addSeries(id: "T", calendar: calendar, title: "Other", slots: [s0, s1])
            store.renameSeries("T", to: "T", external: "U")
            return store
        }
        let renamed = store()
        renamed.noteRename(from: "S", to: "E1", externalIdentifier: "U", calendar: calendar)
        let (_, outcome) = try SeriesExceptionsUndo.undoDeleteOccurrence(occurrence, notCarriedOver: [], calendar: calendar, in: renamed)
        let onMain = store()
        let (_, mainOutcome) = try SeriesUndoOnMain.undoDeleteOccurrence(occurrence, notCarriedOver: [], calendar: calendar, in: onMain)
        XCTAssertEqual(mainOutcome, .occurrenceOneOff(notCarriedOver: []))
        XCTAssertEqual(outcome, mainOutcome)
    }

    /// spec-example: undo-history-discard / A series main reaches only by UID does not start the rename walk
    /// Round 3, MEDIUM 2: the record is of `S/U`. An unrelated `T/U` was recreated as `T2/V` (so `main`
    /// reaches `T2` by the shared UID `U`), then `T2` was moved into the occurrence's calendar as `T3/W`.
    /// The walk started at `T2` and followed `T2 → T3`; a `T3` occurrence held the slot. `main` does not
    /// know `T3` and writes the occurrence.
    func testASeriesMainReachesOnlyByUIDDoesNotStartTheRenameWalk() throws {
        let origin = OccurrenceOrigin(series: ids("S", "U"), slot: s1)
        let occurrence = UndoSnapshotFixtures.event(title: "Standup", startDate: s1).withOccurrenceOrigin(origin)
        let calendar = occurrence.calendarIdentifier
        func store() -> FakeSeriesExceptionsStore {
            let store = FakeSeriesExceptionsStore()
            store.addSeries(id: "T3", calendar: calendar, title: "Other", slots: [s0, s1])
            store.renameSeries("T3", to: "T3", external: "W")
            store.noteRecreation(of: ids("T", "U"), as: ids("T2", "V"))
            return store
        }
        let renamed = store()
        renamed.noteRename(from: "T2", to: "T3", externalIdentifier: "W", calendar: calendar)
        let (_, outcome) = try SeriesExceptionsUndo.undoDeleteOccurrence(occurrence, notCarriedOver: [], calendar: calendar, in: renamed)
        let onMain = store()
        let (_, mainOutcome) = try SeriesUndoOnMain.undoDeleteOccurrence(occurrence, notCarriedOver: [], calendar: calendar, in: onMain)
        XCTAssertEqual(mainOutcome, .occurrenceOneOff(notCarriedOver: []))
        XCTAssertEqual(outcome, mainOutcome)
    }

    /// Round-4 mutant P7: a series recreated twice after a rename is returned at both steps.
    func testRecreationsAfterARenameAreReturnedAllAlongTheChain() {
        var table = SeriesRecreations()
        rename(&table, "S", "G7", "X-G7")
        table.note(ids("G7", "X-G7"), recreatedAs: ids("E1", "X-E1"))
        table.note(ids("E1", "X-E1"), recreatedAs: ids("E2", "X-E2"))
        XCTAssertEqual(table.aliases(of: recorded), [alias("G7", "X-G7", "A"), alias("E1", nil, nil), alias("E2", nil, nil)])
    }

    /// Round 3, LOW 1: with no rename, the walk returns nothing: a recreation `S/U → E1/U` that `main`
    /// leaves out (it shares the origin's UID) is not returned by event identifier either.
    func testWithoutARenameTheWalkReturnsNothing() {
        var table = SeriesRecreations()
        table.note(ids("S", "U"), recreatedAs: ids("E1", "U"))
        XCTAssertEqual(table.recreations(of: ids("S", "U")), [], "main leaves E1 out")
        XCTAssertEqual(table.aliases(of: ids("S", "U")), [])
    }
}
