import EventKit
import XCTest
@testable import CheICalMCP

/// #539 fix round 1 (PR #558 verify F1-F3, F6, F8; ruling A): an occurrence of a series that has a
/// time zone has one reading of its `/RID=`, the instant, and every undo path for it is `main`'s.
/// The shapes are the device cells S1 (iCloud, 2026-11-17, a host at `+08:00`): a zoned daily series,
/// its second occurrence retitled, then the whole series moved later the same day. The edited
/// occurrence moves with the series and keeps its `/RID=` at the old slot (N1), so the `/RID=` digits
/// read as wall-clock time can be a slot of the moved series. On the PR's `3587d72e` build the
/// whole-series undo lost that occurrence and the undo of its own delete wrote nothing; `main` restored
/// the series from its rules and wrote the one-off. Each test names its host zone; none reads the
/// process's. Everything runs through the production capture and undo arms on the in-memory store.
final class ZonedSeriesUndoOnMainTests: XCTestCase {
    private let day: TimeInterval = 86_400
    private let taipei = TimeZone(identifier: "Asia/Taipei")!
    private let losAngeles = TimeZone(identifier: "America/Los_Angeles")!
    private let utc = TimeZone(identifier: "UTC")!
    private var zones: [TimeZone] { [taipei, losAngeles, utc] }

    private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int, in zone: TimeZone) -> Date {
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = zone
        return calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h))!
    }

    /// The suffix of an occurrence edited while its series had a time zone: the slot's instant (#311).
    private func zonedRID(_ slot: Date) -> String { "/RID=\(Int(slot.timeIntervalSinceReferenceDate))" }

    /// A zoned series of `slots` whose occurrence `edited` was retitled at its slot, then the whole
    /// series moved by `move`: every occurrence moves, the edited one keeps its `/RID=` at the old slot.
    /// Returns the store and its occurrences, and the moved slots.
    private func movedSeries(slots: [Date], edited: Int, move: TimeInterval) -> (FakeSeriesExceptionsStore, [FakeSeriesExceptionsStore.Event], [Date]) {
        let store = FakeSeriesExceptionsStore()
        let moved = slots.map { $0.addingTimeInterval(move) }
        let occurrences = store.addSeries(id: "S", calendar: "C", title: "Standup", slots: moved)
        let occurrence = occurrences[edited]
        occurrence.id = "S" + zonedRID(slots[edited])
        occurrence.external = "X-S" + zonedRID(slots[edited])
        occurrence.detached = true
        occurrence.title = "Edited"
        return (store, occurrences, moved)
    }

    private func daily(from first: Date, count: Int) -> [Date] { (0..<count).map { first.addingTimeInterval(Double($0) * day) } }

    /// Slots of a daily (`stepDays` 1) or weekly (7) rule at 06:00 local time in `zone` from 2027-03-01, as the rule gives
    /// them (calendar days, so across an offset change a weekly slot keeps its local time); `count` of them.
    private func localSlots(stepDays: Int, count: Int, in zone: TimeZone) -> [Date] {
        let first = date(2027, 3, 1, 6, in: zone)
        return (0..<count).map { Calendar.gregorian(in: zone).date(byAdding: .day, value: $0 * stepDays, to: first)! }
    }

    /// A series of `count` occurrences on `localSlots`, its occurrence `edited` retitled at its slot, then the whole series
    /// moved later by `periods` whole periods of the rule: the moved slots are the rule's slots `periods` on, and the edited
    /// occurrence keeps its `/RID=` at its old slot. Returns the store, the occurrences, the original and the moved slots.
    private func movedByPeriods(stepDays: Int, count: Int = 6, periods: Int = 1, edited: Int, in zone: TimeZone)
        -> (store: FakeSeriesExceptionsStore, occurrences: [FakeSeriesExceptionsStore.Event], original: [Date], moved: [Date]) {
        let all = localSlots(stepDays: stepDays, count: count + periods + 1, in: zone)
        let original = Array(all[0..<count]), moved = Array(all[periods..<(periods + count)])
        let store = FakeSeriesExceptionsStore()
        let occurrences = store.addSeries(id: "S", calendar: "C", title: "Standup", slots: moved)
        occurrences[edited].id = "S" + zonedRID(original[edited])
        occurrences[edited].external = "X-S" + zonedRID(original[edited])
        occurrences[edited].detached = true
        occurrences[edited].title = "Edited"
        return (store, occurrences, original, moved)
    }

    // MARK: - S1

    /// S1 (a): the whole series deleted and the delete undone. The record's one reading is the old
    /// slot, which the moved series does not generate, so the series comes back from its rules alone
    /// with every occurrence, as on `main` (the PR's build removed the second occurrence's slot and wrote
    /// no one-off, and said one occurrence deleted on its own stayed deleted).
    // spec-example: undo-history-discard / S1
    func testS1TheWholeSeriesUndoOfAZonedSeriesMovedLaterKeepsEveryOccurrence() throws {
        for zone in zones {
            let slots = daily(from: date(2027, 3, 1, 6, in: zone), count: 6)
            let (store, occurrences, moved) = movedSeries(slots: slots, edited: 1, move: 16 * 3600)
            let exceptions = try XCTUnwrap(SeriesExceptionsUndo.capture(of: occurrences[0], in: store, now: slots[0].addingTimeInterval(-30 * day)))

            let dailyRule = EKRecurrenceRule(recurrenceWith: .daily, interval: 1, end: EKRecurrenceEnd(occurrenceCount: 6))
            let recorded = UndoSnapshotFixtures.event(title: "Standup", startDate: moved[0], recurrence: dailyRule, timeZone: zone)
                .withExceptions(exceptions).withSeriesIdentity(.init(eventIdentifier: "S", externalIdentifier: "X-S"))
            XCTAssertEqual(recorded.recurrenceRules?.first?.frequency, .daily)
            let after = FakeSeriesExceptionsStore()
            after.zone = zone
            after.seriesSlots = moved
            let (text, outcome) = try SeriesExceptionsUndo.undoDeleteEvent(recorded, calendar: recorded.calendarIdentifier, in: after)

            XCTAssertEqual(outcome, .seriesWithExceptions(.init(stayedDeleted: 0, oneOffs: 0, notApplied: true)), zone.identifier)
            XCTAssertEqual(after.starts(of: "E1"), moved, "every occurrence is back, \(zone.identifier)")
            XCTAssertTrue(text.contains("Restored from the series rules alone: the recorded exceptions did not match"), text)
        }
    }

    /// S1 (b): the retitled occurrence deleted through its own identifier and that delete undone, with
    /// the series still in place. Its one reading is the old slot, where the series has no occurrence, so
    /// the one-off is written, as on `main` (the PR's build matched the series' first moved occurrence at
    /// the wall-clock reading, wrote nothing and used the entry up).
    func testS1TheOwnDeleteOfAStaleZonedOccurrenceIsWrittenBack() throws {
        for zone in zones {
            let slots = daily(from: date(2027, 3, 1, 6, in: zone), count: 6)
            let (store, occurrences, _) = movedSeries(slots: slots, edited: 1, move: 16 * 3600)
            store.zone = zone
            let edited = occurrences[1]
            let origin = try XCTUnwrap(OccurrenceOrigin.of(eventIdentifier: edited.id, externalIdentifier: edited.external,
                                                           occurrenceDate: edited.occurrenceDate, isAllDay: false, isDetached: true, zone: zone))
            store.drop(edited)
            let record = UndoSnapshotFixtures.event(title: "Edited", startDate: edited.start).withOccurrenceOrigin(origin)

            let (_, outcome) = try SeriesExceptionsUndo.undoDeleteOccurrence(record, notCarriedOver: [], calendar: "C", in: store)

            XCTAssertEqual(outcome, .occurrenceOneOff(notCarriedOver: []), zone.identifier)
            XCTAssertEqual(store.events.filter { $0.title == "Edited" }.count, 1, zone.identifier)
        }
    }

    // MARK: - #560: a move by one whole period

    /// A weekly or daily rule of six, ending by count, recorded at `start` in `zone`; `count` nil: a rule with no end.
    private func recorded(_ exceptions: SeriesExceptions, stepDays: Int, start: Date, zone: TimeZone, count: Int? = 6,
                          openRuleBeside: Bool = false) -> EventSnapshot {
        let rule = EKRecurrenceRule(recurrenceWith: stepDays == 1 ? .daily : .weekly, interval: 1, end: count.map { EKRecurrenceEnd(occurrenceCount: $0) })
        var snapshot = UndoSnapshotFixtures.event(title: "Standup", startDate: start, recurrence: rule, timeZone: zone)
        if openRuleBeside {
            // Verify r6 row 6: the mixed case's snapshot carries both rules, the count and an open one, as the store had them.
            let event = EKEvent(eventStore: SharedTestStore.store)
            event.calendar = EKCalendar(for: .event, eventStore: SharedTestStore.store)
            event.title = "Standup"
            event.startDate = start
            event.endDate = start.addingTimeInterval(3600)
            event.timeZone = zone
            event.addRecurrenceRule(rule)
            event.addRecurrenceRule(EKRecurrenceRule(recurrenceWith: stepDays == 1 ? .daily : .weekly, interval: 2, end: nil))
            snapshot = EventSnapshot(from: event)
        }
        return snapshot.withExceptions(exceptions).withSeriesIdentity(.init(eventIdentifier: "S", externalIdentifier: "X-S"))
    }

    /// The calendar a store holds: each event's title and start.
    private func calendar(of store: FakeSeriesExceptionsStore) -> Set<String> {
        Set(store.events.map { "\($0.title)@\($0.start.timeIntervalSinceReferenceDate)" })
    }

    /// #560 (strategy W): the undo of `snapshot` on a fresh store whose recreated series generates `slots`, which must
    /// leave `before`, the calendar before the delete, event for event, with the outcome `expected`.
    private func assertWrittenBack(_ snapshot: EventSnapshot, slots: [Date], zone: TimeZone, before: Set<String>,
                                   stayedDeleted: Int, oneOffs: Int, _ label: String) throws -> String {
        XCTAssertEqual(CollisionYield.decide(snapshot, host: zone), .writeBack, label)
        let after = FakeSeriesExceptionsStore()
        after.zone = zone
        after.seriesSlots = slots
        let (text, outcome) = try SeriesExceptionsUndo.undoDeleteEvent(snapshot, calendar: snapshot.calendarIdentifier, in: after)
        var expected = SeriesExceptionsRestorer.Outcome(stayedDeleted: stayedDeleted, oneOffs: oneOffs)
        expected.firstSlotOneOffs = 1
        // Verify r9 rows 1-2: the hedge on other edited occurrences when the record holds another one.
        let others = (snapshot.exceptions?.detached.count ?? 0) > 1 ? 1 : 0
        expected.firstSlotWithOtherEdits = others
        XCTAssertEqual(outcome, .seriesWithExceptions(expected), label)
        XCTAssertEqual(calendar(of: after), before, "the calendar as before the delete, \(label)")
        XCTAssertEqual(after.events.count, before.count, "no duplicate, \(label)")
        XCTAssertTrue(text.hasSuffix(". " + UndoOperation.collisionWrittenBackNote(1, withOtherEdits: others)), text)
        XCTAssertEqual(text.contains(UndoOperation.collisionOtherEditsHedge(1)), others == 1, text)
        XCTAssertTrue(text.contains("\(stayedDeleted) occurrence(s) deleted on their own earlier stayed deleted, \(oneOffs) occurrence(s) edited on their own came back"), text)
        XCTAssertFalse(text.contains("first occurrence was edited or deleted on its own"), text)
        return text
    }

    /// #560: a refused undo wrote nothing to the store and threw the kept refusal for `reason`.
    private func assertRefused(_ snapshot: EventSnapshot, slots: [Date], zone: TimeZone, reason: CollisionYield.Refusal, _ label: String) {
        let after = FakeSeriesExceptionsStore()
        after.zone = zone
        after.seriesSlots = slots
        XCTAssertThrowsError(try SeriesExceptionsUndo.undoDeleteEvent(snapshot, calendar: snapshot.calendarIdentifier, in: after), label) { error in
            XCTAssertEqual((error as? SeriesCollisionUndoRefusal)?.message, CollisionYield.refusal(reason, title: "Standup").message, label)
            XCTAssertFalse(error is UnrecoverableUndoError, label)
        }
        XCTAssertEqual(after.events.count, 0, "nothing written, \(label)")
        XCTAssertFalse(after.log.contains { $0.hasPrefix("save") || $0.hasPrefix("remove") }, "\(label): \(after.log)")
    }

    /// #560: a series' second occurrence retitled, the whole series then moved later by one whole period (daily
    /// +24 h, weekly +7 days), the edited occurrence keeping its `/RID=` at the old slot, which is now the moved
    /// series' first slot, where the plain new first occurrence is also listed. Measured on a device (iCloud,
    /// 2026-11-17) for the daily +24 h case on `main` only; the weekly case follows by the same arithmetic and is not
    /// measured. The whole series deleted and the delete undone (strategy W): the calendar is as before the delete, the
    /// second occurrence back as a one-off with its edit, and the answer says so; `main`'s restore loses it.
    // spec-example: undo-history-discard / #560 moved one period later
    func testTheWholeSeriesUndoAfterAMoveByOnePeriodKeepsEveryOccurrence() throws {
        for zone in zones {
            for stepDays in [1, 7] {
                let label = "\(zone.identifier), step \(stepDays) d"
                let (store, occurrences, original, moved) = movedByPeriods(stepDays: stepDays, edited: 1, in: zone)
                let exceptions = try XCTUnwrap(SeriesExceptionsUndo.capture(of: occurrences[0], in: store, now: original[0].addingTimeInterval(-30 * day)), label)
                XCTAssertTrue(exceptions.keptSlots.contains(moved[0]), label)
                XCTAssertEqual(exceptions.detached.map(\.slot), [moved[0]], "the stale /RID= names the first slot, \(label)")
                let snapshot = recorded(exceptions, stepDays: stepDays, start: moved[0], zone: zone)
                _ = try assertWrittenBack(snapshot, slots: moved, zone: zone, before: calendar(of: store), stayedDeleted: 0, oneOffs: 1, label)
                let main = restore(exceptions, slots: moved, zone: zone, onMain: true)
                XCTAssertEqual(main.left.count, 5, label)
                XCTAssertFalse(main.left.contains { $0.hasSuffix("@\(moved[1].timeIntervalSinceReferenceDate)") }, "\(label): \(main.left)")
            }
        }
    }

    /// #560: the second occurrence edited to start an hour before the first, then the whole series moved one period
    /// later, read through the series object (no stand-in). Its stale `/RID=` names the moved first slot; the second slot
    /// is unaccounted for. Written back: the second occurrence as a one-off an hour before the first, the second slot
    /// empty, as before the delete. Not measured on a device.
    // spec-example: undo-history-discard / #560 edited occurrence moved before the first slot
    func testAnEditedOccurrenceMovedBeforeTheFirstSlotIsWrittenBackThroughTheSeriesObject() throws {
        for zone in zones {
            for stepDays in [1, 7] {
                let label = "\(zone.identifier), step \(stepDays) d"
                let (store, occurrences, original, moved) = movedByPeriods(stepDays: stepDays, edited: 1, in: zone)
                occurrences[1].start = moved[0].addingTimeInterval(-3600)
                occurrences[1].occurrenceDate = occurrences[1].start
                let exceptions = try XCTUnwrap(SeriesExceptionsUndo.capture(of: occurrences[0], in: store, now: original[0].addingTimeInterval(-30 * day)), label)
                XCTAssertEqual(exceptions.detached.map(\.slot), [moved[0]], label)
                XCTAssertLessThan(try XCTUnwrap(exceptions.detached.first).snapshot.startDate, moved[0], label)
                let snapshot = recorded(exceptions, stepDays: stepDays, start: moved[0], zone: zone)
                _ = try assertWrittenBack(snapshot, slots: moved, zone: zone, before: calendar(of: store), stayedDeleted: 0, oneOffs: 1, label)
            }
        }
    }

    /// #560 (strategy W), the shapes the record cannot tell apart, weekly, in each zone, each on the store:
    /// - X: C (the second) moved by its own edit onto the third's slot, the third deleted on its own;
    /// - Y: the series moved two weeks, so the third (C) names the first slot; C on its own slot, the second deleted on
    ///   its own. X and Y leave the same record (two slots unaccounted for, C starting at the later one);
    /// - (c): C moved an hour off its own slot, one slot unaccounted for.
    /// Each is written back: the calendar is as before the delete, C as a one-off at its start with its edit, and the
    /// count of occurrences deleted on their own is true (X: the third's; Y: the second's; (c): none). Y' (verify r7 row 5):
    /// Y's record from a history where the second was edited, not deleted, with its stale `/RID=` before the window. Until
    /// #665 the second was lost and counted as deleted on its own; with #665 (a) the capture keeps it apart and the undo
    /// writes it back with its edit, the count 0 (`main` loses both).
    // spec-example: undo-history-discard / #560 shapes the record cannot tell apart come back as before
    func testShapesTheRecordCannotTellApartComeBackAsBefore() throws {
        for zone in zones {
            // X
            do {
                let label = "\(zone.identifier), X"
                let (store, occurrences, original, moved) = movedByPeriods(stepDays: 7, edited: 1, in: zone)
                occurrences[1].start = moved[2]
                store.drop(occurrences[2])
                let exceptions = try XCTUnwrap(SeriesExceptionsUndo.capture(of: occurrences[0], in: store, now: original[0].addingTimeInterval(-30 * day)), label)
                XCTAssertEqual(Set(exceptions.keptSlots), Set([moved[0], moved[3], moved[4], moved[5]]), label)
                let snapshot = recorded(exceptions, stepDays: 7, start: moved[0], zone: zone)
                _ = try assertWrittenBack(snapshot, slots: moved, zone: zone, before: calendar(of: store), stayedDeleted: 1, oneOffs: 1, label)
            }
            // Y
            do {
                let label = "\(zone.identifier), Y"
                let (store, occurrences, original, moved) = movedByPeriods(stepDays: 7, periods: 2, edited: 2, in: zone)
                store.drop(occurrences[1])
                let exceptions = try XCTUnwrap(SeriesExceptionsUndo.capture(of: occurrences[0], in: store, now: original[0].addingTimeInterval(-30 * day)), label)
                XCTAssertEqual(exceptions.detached.map(\.slot), [moved[0]], label)
                XCTAssertEqual(exceptions.detached.map(\.snapshot.startDate), [moved[2]], "the same record as X, \(label)")
                XCTAssertEqual(Set(exceptions.keptSlots), Set([moved[0], moved[3], moved[4], moved[5]]), label)
                let snapshot = recorded(exceptions, stepDays: 7, start: moved[0], zone: zone)
                _ = try assertWrittenBack(snapshot, slots: moved, zone: zone, before: calendar(of: store), stayedDeleted: 1, oneOffs: 1, label)
            }
            // Y', verify r7 row 5: Y's record from another history. The second occurrence (E) retitled instead of deleted, and
            // the third (C) retitled, then the series moved two weeks later: E's stale `/RID=` is before the window, so the
            // capture keeps E apart from the records it compares with the series (#665 (a)), which are Y's. The undo writes C
            // and E back and removes the slots they left; nothing is counted as deleted on its own and the calendar is the
            // calendar before the delete. `main` loses E and C and counts 2.
            do {
                let label = "\(zone.identifier), Y'"
                let (store, occurrences, original, moved) = movedByPeriods(stepDays: 7, periods: 2, edited: 2, in: zone)
                occurrences[1].id = "S" + zonedRID(original[1])
                occurrences[1].external = "X-S" + zonedRID(original[1])
                occurrences[1].detached = true
                occurrences[1].title = "E edited"
                let exceptions = try XCTUnwrap(SeriesExceptionsUndo.capture(of: occurrences[0], in: store, now: original[0].addingTimeInterval(-30 * day)), label)
                XCTAssertFalse(SeriesExceptionsPlanner.inWindows(original[1], exceptions.windows), "E's stale /RID= is before the window, \(label)")
                XCTAssertEqual(exceptions.detached.map(\.slot), [moved[0]], "E is not among the records compared with the series, \(label)")
                XCTAssertEqual(exceptions.strays.map(\.snapshot.title), ["E edited"], "#665 (a): E is kept apart, \(label)")
                XCTAssertEqual(Set(exceptions.keptSlots), Set([moved[0], moved[3], moved[4], moved[5]]), "Y's record, \(label)")
                let snapshot = recorded(exceptions, stepDays: 7, start: moved[0], zone: zone)
                XCTAssertEqual(CollisionYield.decide(snapshot, host: zone), .writeBack, label)
                let after = FakeSeriesExceptionsStore()
                after.zone = zone
                after.seriesSlots = moved
                let (text, outcome) = try SeriesExceptionsUndo.undoDeleteEvent(snapshot, calendar: snapshot.calendarIdentifier, in: after)
                // #665 (a): E is written back too, and the slot it left is not counted.
                var expected = SeriesExceptionsRestorer.Outcome(stayedDeleted: 0, oneOffs: 2)
                expected.firstSlotOneOffs = 1
                expected.firstSlotWithOtherEdits = 1
                XCTAssertEqual(outcome, .seriesWithExceptions(expected), "none deleted on its own, \(label)")
                XCTAssertTrue(text.contains("0 occurrence(s) deleted on their own earlier stayed deleted, 2 occurrence(s) edited on their own came back"), text)
                XCTAssertEqual(calendar(of: after), calendar(of: store), "the calendar as before the delete, E with its edit, \(label)")
                let main = restore(exceptions, slots: moved, zone: zone, onMain: true)
                XCTAssertFalse(main.left.contains { $0.hasPrefix("E edited@") || $0.hasPrefix("Edited@") }, "\(label): \(main.left)")
                XCTAssertTrue(main.answer.contains("stayedDeleted: 2"), "\(label): \(main.answer)")
            }
            // (c)
            do {
                let label = "\(zone.identifier), (c)"
                let (store, occurrences, original, moved) = movedByPeriods(stepDays: 7, edited: 1, in: zone)
                occurrences[1].start = moved[1].addingTimeInterval(3600)
                let exceptions = try XCTUnwrap(SeriesExceptionsUndo.capture(of: occurrences[0], in: store, now: original[0].addingTimeInterval(-30 * day)), label)
                let snapshot = recorded(exceptions, stepDays: 7, start: moved[0], zone: zone)
                _ = try assertWrittenBack(snapshot, slots: moved, zone: zone, before: calendar(of: store), stayedDeleted: 0, oneOffs: 1, label)
            }
            // No slot unaccounted for: refused, nothing written.
            let s = localSlots(stepDays: 7, count: 6, in: zone)
            let allKept = SeriesExceptions(window: DateInterval(start: s[0].addingTimeInterval(-day), end: s[5].addingTimeInterval(day)), keptSlots: s,
                                           detached: [DetachedOccurrence(slot: s[0], snapshot: UndoSnapshotFixtures.event(title: "Edited", startDate: s[1].addingTimeInterval(1800)))])
            assertRefused(recorded(allKept, stepDays: 7, start: s[0], zone: zone), slots: s, zone: zone, reason: .noUnaccountedSlot, "\(zone.identifier), none unaccounted")
        }
    }

    /// #560 fix round 2, refused since the decision of 2026-12-07: a record read through a stand-in (#326) whose
    /// colliding edited occurrence starts before the series' start. Whether a delete through a stand-in removes
    /// occurrences before the stand-in is not measured (#662), so the undo writes nothing and keeps the entry.
    /// (The edited second occurrence starts an hour before the moved first slot.) `main` lost it.
    // spec-example: undo-history-discard / #560 an edit before the start read through a stand-in refuses
    func testTheSameRecordReadThroughAStandInRefuses() throws {
        for zone in zones {
            let first = date(2027, 3, 1, 6, in: zone)
            let slots = (0..<6).map { first.addingTimeInterval(Double($0) * day) }
            let (store, occurrences, moved) = movedSeries(slots: slots, edited: 1, move: day)
            occurrences[1].start = moved[0].addingTimeInterval(-3600)
            occurrences[1].occurrenceDate = occurrences[1].start
            let exceptions = try XCTUnwrap(SeriesExceptionsUndo.capture(of: occurrences[0], in: store, now: slots[0].addingTimeInterval(-30 * day),
                                                                        readThroughStandIn: true), zone.identifier)
            XCTAssertTrue(exceptions.readThroughStandIn)
            assertRefused(recorded(exceptions, stepDays: 1, start: moved[0], zone: zone), slots: moved, zone: zone,
                          reason: .editBeforeStandIn, zone.identifier)
            let main = restore(exceptions, slots: moved, zone: zone, onMain: true)
            XCTAssertEqual(main.left.count, 5, "main loses the second, \(zone.identifier)")
        }
    }

    /// #560 fix round 2 (verify r2 row 1): the first occurrence deleted on its own and the third retitled, then the
    /// whole series moved one period later, deleted through the stand-in (the moved second occurrence, plain). The third
    /// occurrence's stale `/RID=` names the stand-in's slot, where the plain stand-in is kept; the edited occurrence
    /// starts after it and nothing is before it, so the unmeasured question of #662 does not arise, and no rule ends by
    /// count. Written back: the series from the stand-in on, the third as a one-off with its edit, the calendar as before
    /// the delete; `main`'s path loses the third.
    // spec-example: undo-history-discard / #560 later move read through a stand-in
    func testALaterMoveReadThroughAStandInIsWrittenBack() throws {
        for zone in zones {
            for stepDays in [1, 7] {
                let label = "\(zone.identifier), step \(stepDays) d"
                let (store, occurrences, original, moved) = movedByPeriods(stepDays: stepDays, edited: 2, in: zone)
                // A series that ends by an end date on its last occurrence's day (a count ending is the next test).
                let end = moved[5].addingTimeInterval(3600)
                store.seriesEnd = .endsAt(end)
                store.drop(occurrences[0])
                let standIn = occurrences[1]
                let exceptions = try XCTUnwrap(SeriesExceptionsUndo.capture(of: standIn, in: store, now: original[0].addingTimeInterval(-30 * day),
                                                                            readThroughStandIn: true), label)
                XCTAssertFalse(exceptions.anyRuleEndsByCount, label)
                XCTAssertEqual(exceptions.detached.map(\.slot), [moved[1]], label)
                XCTAssertTrue(exceptions.keptSlots.contains(moved[1]), label)
                let rule = EKRecurrenceRule(recurrenceWith: stepDays == 1 ? .daily : .weekly, interval: 1, end: EKRecurrenceEnd(end: end))
                let snapshot = UndoSnapshotFixtures.event(title: "Standup", startDate: moved[1], recurrence: rule, timeZone: zone)
                    .withExceptions(exceptions).withSeriesIdentity(.init(eventIdentifier: "S", externalIdentifier: "X-S"))
                let ruleSlots = Array(moved.dropFirst())
                _ = try assertWrittenBack(snapshot, slots: ruleSlots, zone: zone, before: calendar(of: store), stayedDeleted: 0, oneOffs: 1, label)
                let main = restore(exceptions, slots: ruleSlots, zone: zone, onMain: true)
                XCTAssertFalse(main.left.contains { $0.hasSuffix("@\(moved[2].timeIntervalSinceReferenceDate)") }, "main loses the third, \(label): \(main.left)")
            }
        }
    }

    /// #560 fix rounds 3-4, refused since the decision of 2026-12-07 (verify r3 row 1, r4 row 1): a series with a rule
    /// that ends by count, alone or beside an open rule, read through a stand-in. The stand-in's snapshot keeps the rule's
    /// count and the recreated series starts at the stand-in, so the rule gives as many slots past the series' end as
    /// occurrences precede the stand-in, which the record cannot tell apart from ones deleted on their own. The undo
    /// writes nothing and keeps the entry. Through the series object there is no extra slot and the record is written back
    /// (the other tests).
    // spec-example: undo-history-discard / #560 a count read through a stand-in refuses
    func testACountReadThroughAStandInRefuses() throws {
        for zone in zones {
            for stepDays in [1, 7] {
                let label = "\(zone.identifier), step \(stepDays) d"
                for mixed in [false, true] {
                    let label = "\(label)\(mixed ? ", a count rule beside an open rule" : "")"
                    let (store, occurrences, _, moved) = movedByPeriods(stepDays: stepDays, edited: 2, in: zone)
                    let ruleFromStandIn = Array(localSlots(stepDays: stepDays, count: 8, in: zone)[2..<8])   // 6 slots from the stand-in
                    store.seriesEnd = mixed ? .open : .endsBy(ruleFromStandIn[5])
                    store.anyRuleEndsByCountOverride = mixed ? true : nil
                    store.drop(occurrences[0])
                    let exceptions = try XCTUnwrap(SeriesExceptionsUndo.capture(of: occurrences[1], in: store, now: moved[0].addingTimeInterval(-30 * day),
                                                                                readThroughStandIn: true), label)
                    XCTAssertTrue(exceptions.anyRuleEndsByCount, label)
                    XCTAssertTrue(exceptions.collidesAtFirstSlot(seriesStart: moved[1]), label)
                    let snapshot = recorded(exceptions, stepDays: stepDays, start: moved[1], zone: zone, openRuleBeside: mixed)
                    XCTAssertEqual(snapshot.recurrenceRules?.count, mixed ? 2 : 1, label)
                    assertRefused(snapshot, slots: ruleFromStandIn, zone: zone, reason: .countRuleThroughStandIn, label)
                }
            }
        }
    }

    /// #560 (strategy W): a record of this shape that also holds other exceptions. The second occurrence retitled, the
    /// whole series moved one day later; then:
    /// - the third retitled after the move (its slot recorded correctly), nothing deleted: C and the third come back as
    ///   one-offs with their edits, nothing counted as deleted;
    /// - the same with the fifth deleted on its own: also the fifth stays deleted, counted (two slots unaccounted for, less
    ///   C's own);
    /// - the third retitled before the move too (its `/RID=` stale, recorded at the second slot): its real slot, the third,
    ///   is unaccounted for and C's, the second, is the third's recorded slot; both come back as one-offs, nothing
    ///   counted as deleted (on `main` the count is one too many, #659).
    /// In each the calendar is as before the delete, event for event; `main` loses C.
    // spec-example: undo-history-discard / #560 record with other exceptions
    func testARecordWithOtherExceptionsIsWrittenBackAsBefore() throws {
        for zone in zones {
            for (shape, staleThird, deleteFifth) in [("third after the move", false, false), ("fifth deleted", false, true), ("stale chain", true, false)] {
                let label = "\(zone.identifier), \(shape)"
                let first = date(2027, 3, 1, 6, in: zone)
                let slots = (0..<6).map { first.addingTimeInterval(Double($0) * day) }
                let (store, occurrences, moved) = movedSeries(slots: slots, edited: 1, move: day)
                let thirdRID = staleThird ? slots[2] : moved[2]
                occurrences[2].id = "S" + zonedRID(thirdRID)
                occurrences[2].external = "X-S" + zonedRID(thirdRID)
                occurrences[2].detached = true
                occurrences[2].title = "Third"
                if deleteFifth { store.drop(occurrences[4]) }
                let exceptions = try XCTUnwrap(SeriesExceptionsUndo.capture(of: occurrences[0], in: store, now: slots[0].addingTimeInterval(-30 * day)), label)
                XCTAssertEqual(exceptions.detached.count, 2, label)
                let snapshot = recorded(exceptions, stepDays: 1, start: moved[0], zone: zone)
                let main = restore(exceptions, slots: moved, zone: zone, onMain: true)
                XCTAssertFalse(main.left.contains("Edited@\(moved[1].timeIntervalSinceReferenceDate)"), "main loses C, \(label)")
                _ = try assertWrittenBack(snapshot, slots: moved, zone: zone, before: calendar(of: store),
                                          stayedDeleted: deleteFifth ? 1 : 0, oneOffs: 2, label)
            }
        }
    }

    // MARK: - #560 verify round 7: the premise of the write-back

    /// #560 verify r7 row 2 (a): a weekly series moved later by 209 whole periods (1463 days), so the stale `/RID=` of the
    /// occurrence that was 210th (C) names the moved first slot while C's own slot, and its start, are 1463 days after it,
    /// past the window the delete checks; the fourth occurrence deleted on its own. The recreated series brings C's own
    /// slot back plain (it is outside the windows, so the undo leaves it to the rule): a write-back would put C beside it and
    /// count the fourth's slot as the one C left. Refused: C starts outside the windows. Not measured on a device; the move
    /// by span all of a series this long is not measured either.
    // spec-example: undo-history-discard / #560 an edited occurrence that starts outside the windows refuses
    func testAnEditedOccurrenceStartingOutsideTheWindowsRefuses() throws {
        for zone in zones {
            let label = zone.identifier
            let (store, occurrences, _, moved) = movedByPeriods(stepDays: 7, count: 215, periods: 209, edited: 209, in: zone)
            store.drop(occurrences[3])
            let exceptions = try XCTUnwrap(SeriesExceptionsUndo.capture(of: occurrences[0], in: store, now: moved[0].addingTimeInterval(-30 * day)), label)
            XCTAssertEqual(exceptions.detached.map(\.slot), [moved[0]], "the stale /RID= names the first slot, \(label)")
            XCTAssertFalse(SeriesExceptionsPlanner.inWindows(moved[209], exceptions.windows), "C's own slot is outside, \(label)")
            XCTAssertEqual(exceptions.detached.first?.snapshot.startDate, moved[209], label)
            let snapshot = recorded(exceptions, stepDays: 7, start: moved[0], zone: zone, count: 215)
            assertRefused(snapshot, slots: moved, zone: zone, reason: .editedStartOutsideWindows, label)
        }
    }

    /// #560 verify r7 row 2 (b), the devil's advocate's shape: a series ending on a date, its second occurrence (C) moved
    /// later by its own edit to two hours after the third's slot, then the whole series moved one period EARLIER, so C's
    /// stale `/RID=` names the moved third slot; the first deleted on its own (the moved third, plain, is the first remaining
    /// occurrence, the stand-in), then the fourth deleted on its own; the series deleted through the stand-in. C's own slot
    /// (the moved second) is before the stand-in, which the recreated series does not have, so it is not among the slots the
    /// record leaves unaccounted for: the fourth's is the only one, and a write-back would count 0 deleted on their own where
    /// 1 stayed deleted (and, if the delete through the stand-in left C, #662, would put it in the calendar twice). Refused:
    /// read through a stand-in, C does not start at a slot missing from the record. Not measured on a device.
    // spec-example: undo-history-discard / #560 an earlier move read through a stand-in refuses
    func testAnEarlierMoveReadThroughAStandInRefuses() throws {
        for zone in zones {
            for stepDays in [1, 7] {
                let label = "\(zone.identifier), step \(stepDays) d"
                let all = localSlots(stepDays: stepDays, count: 8, in: zone)
                let moved = Array(all[0..<6]), original = Array(all[1..<7])   // moved one period earlier
                let store = FakeSeriesExceptionsStore()
                let occurrences = store.addSeries(id: "S", calendar: "C", title: "Standup", slots: moved)
                let end = moved[5].addingTimeInterval(3600)
                store.seriesEnd = .endsAt(end)
                occurrences[1].id = "S" + zonedRID(original[1])          // = moved[2]
                occurrences[1].external = "X-S" + zonedRID(original[1])
                occurrences[1].detached = true
                occurrences[1].title = "Edited"
                occurrences[1].start = moved[2].addingTimeInterval(2 * 3600)
                store.drop(occurrences[0])
                store.drop(occurrences[3])
                let standIn = occurrences[2]
                let exceptions = try XCTUnwrap(SeriesExceptionsUndo.capture(of: standIn, in: store, now: moved[0].addingTimeInterval(-30 * day),
                                                                            readThroughStandIn: true), label)
                XCTAssertEqual(exceptions.detached.map(\.slot), [moved[2]], label)
                XCTAssertTrue(exceptions.collidesAtFirstSlot(seriesStart: moved[2]), label)
                let rule = EKRecurrenceRule(recurrenceWith: stepDays == 1 ? .daily : .weekly, interval: 1, end: EKRecurrenceEnd(end: end))
                let snapshot = UndoSnapshotFixtures.event(title: "Standup", startDate: moved[2], recurrence: rule, timeZone: zone)
                    .withExceptions(exceptions).withSeriesIdentity(.init(eventIdentifier: "S", externalIdentifier: "X-S"))
                assertRefused(snapshot, slots: Array(moved[2...]), zone: zone, reason: .standInEditOffMissingSlot, label)
            }
        }
    }

    /// KNOWN LIMIT (verify r8 rows 1 and 3, r9 rows 1-2, #673), recorded as current behaviour, not a requirement: a second
    /// stale record whose own slot lies past the window, here naming the colliding occurrence's own slot. A weekly series
    /// with no end (verify r9 row 7: the record's rule has no end too);
    /// before a whole move 110 weeks later the 111th occurrence (C) and the 221st (D) were retitled, so C's stale `/RID=`
    /// names the moved first slot and D's names C's own slot; then the 50th was deleted on its own. C starts inside the
    /// window, its own slot is held by D's record, and the only unaccounted slot is the 50th's, so the decision writes back.
    /// The restore counts 0 deleted on their own where one stayed deleted, and D, whose own slot is past the window's end,
    /// comes back as a one-off beside the rule's plain occurrence there. The record holds another edited occurrence, so
    /// the answer gives the count with the hedge (verify r9 row 2, r11 row 6). `main` counts 1 and loses C. The limit exists
    /// because the record holds each edited occurrence's start, not the slot it left; recording that slot is tracked in
    /// #673.
    // spec-example: undo-history-discard / #560 known limit, a second stale record past the window
    func testKnownLimitASecondStaleRecordPastTheWindowCountsOneTooFew() throws {
        for zone in zones {
            let label = zone.identifier
            let all = localSlots(stepDays: 7, count: 335, in: zone)
            let original = Array(all[0..<224]), moved = Array(all[110..<334])
            let store = FakeSeriesExceptionsStore()
            let occurrences = store.addSeries(id: "S", calendar: "C", title: "Standup", slots: moved)
            for (index, title) in [(110, "C edited"), (220, "D edited")] {
                occurrences[index].id = "S" + zonedRID(original[index])
                occurrences[index].external = "X-S" + zonedRID(original[index])
                occurrences[index].detached = true
                occurrences[index].title = title
            }
            store.drop(occurrences[49])
            let exceptions = try XCTUnwrap(SeriesExceptionsUndo.capture(of: occurrences[0], in: store, now: moved[0].addingTimeInterval(-30 * day)), label)
            XCTAssertEqual(Set(exceptions.detached.map(\.slot)), [moved[0], moved[110]], "D's stale slot is C's own, \(label)")
            XCTAssertTrue(SeriesExceptionsPlanner.inWindows(moved[110], exceptions.windows), label)
            XCTAssertFalse(SeriesExceptionsPlanner.inWindows(moved[220], exceptions.windows), "D's own slot is past the window, \(label)")
            let snapshot = recorded(exceptions, stepDays: 7, start: moved[0], zone: zone, count: nil)
            XCTAssertEqual(CollisionYield.decide(snapshot, host: zone), .writeBack, label)
            let after = FakeSeriesExceptionsStore()
            after.zone = zone
            after.seriesSlots = moved
            let (text, outcome) = try SeriesExceptionsUndo.undoDeleteEvent(snapshot, calendar: snapshot.calendarIdentifier, in: after)
            var current = SeriesExceptionsRestorer.Outcome(stayedDeleted: 0, oneOffs: 2)
            current.firstSlotOneOffs = 1
            current.firstSlotWithOtherEdits = 1
            XCTAssertEqual(outcome, .seriesWithExceptions(current), "known limit: 0 counted, 1 stayed deleted, \(label)")
            XCTAssertTrue(text.hasSuffix(". " + UndoOperation.collisionWrittenBackNote(1, withOtherEdits: 1)), "the hedge, \(label)")
            XCTAssertTrue(text.contains(UndoOperation.collisionOtherEditsHedge(1)), "the hedge, \(label)")
            XCTAssertEqual(after.events.filter { UndoPostState.sameInstant($0.start, moved[49]) }.count, 0, "the own delete stays deleted, \(label)")
            XCTAssertEqual(after.events.filter { UndoPostState.sameInstant($0.start, moved[220]) }.count, 2,
                           "known limit: D beside the rule's plain occurrence, \(label)")
        }
    }

    /// KNOWN LIMIT (verify r9 rows 1-2, #673), recorded as current behaviour, and the condition it rests on. A weekly series
    /// with no end, moved one week later after its 2nd occurrence (C) and others were retitled, so each retitled
    /// occurrence's stale `/RID=` names the moved slot one before its own, C's the first slot; one moved slot deleted on its
    /// own. Three records:
    /// - r9's shape: D (the 210th) names the 209th moved slot, deleted on its own, while D's own slot is past the window:
    ///   0 counted where 1 stayed deleted, D beside the rule's plain occurrence at its own slot;
    /// - a chain: E (the 209th) names the 208th moved slot, deleted on its own, and D names E's own slot, D's own past the
    ///   window: the same miscount and the same duplicate;
    /// - the contrast: D (the 101st) names the 100th moved slot, deleted on its own, while D's own slot is inside the window:
    ///   the count (1) and the calendar are right.
    /// The count is one too low for each recorded edited occurrence whose own slot is not a slot of the recreated series
    /// inside the windows; which record names which slot does not matter. The record holds no own slot, so every one of
    /// the three gives the hedge (the record holds another edited occurrence).
    // spec-example: undo-history-discard / #560 known limit, a stale record whose own slot is past the window
    func testKnownLimitAStaleRecordWithItsOwnSlotPastTheWindowCountsOneTooFew() throws {
        // (retitled original indexes besides C's 1, the moved index deleted, its own slot past the window, count, D's own index)
        let cases: [(label: String, retitled: [Int], deleted: Int, pastWindow: Bool, stayedDeleted: Int, own: Int)] = [
            ("r9 shape", [209], 208, true, 0, 209),
            ("chain", [208, 209], 207, true, 0, 209),
            ("own slot inside", [100], 99, false, 1, 100),
        ]
        for zone in zones {
            for shape in cases {
                let label = "\(shape.label), \(zone.identifier)"
                let all = localSlots(stepDays: 7, count: 336, in: zone)
                let original = Array(all[0..<334]), moved = Array(all[1..<335])
                let store = FakeSeriesExceptionsStore()
                let occurrences = store.addSeries(id: "S", calendar: "C", title: "Standup", slots: moved)
                for index in [1] + shape.retitled {
                    occurrences[index].id = "S" + zonedRID(original[index])
                    occurrences[index].external = "X-S" + zonedRID(original[index])
                    occurrences[index].detached = true
                    occurrences[index].title = "Edited \(index)"
                }
                store.drop(occurrences[shape.deleted])
                let exceptions = try XCTUnwrap(SeriesExceptionsUndo.capture(of: occurrences[0], in: store, now: moved[0].addingTimeInterval(-30 * day)), label)
                XCTAssertEqual(exceptions.detached.count, 1 + shape.retitled.count, label)
                XCTAssertTrue(SeriesExceptionsPlanner.inWindows(moved[shape.deleted], exceptions.windows), label)
                XCTAssertEqual(!SeriesExceptionsPlanner.inWindows(moved[shape.own], exceptions.windows), shape.pastWindow, label)
                let snapshot = recorded(exceptions, stepDays: 7, start: moved[0], zone: zone, count: nil)
                XCTAssertEqual(CollisionYield.decide(snapshot, host: zone), .writeBack, label)
                let after = FakeSeriesExceptionsStore()
                after.zone = zone
                after.seriesSlots = moved
                let (text, outcome) = try SeriesExceptionsUndo.undoDeleteEvent(snapshot, calendar: snapshot.calendarIdentifier, in: after)
                var current = SeriesExceptionsRestorer.Outcome(stayedDeleted: shape.stayedDeleted, oneOffs: 1 + shape.retitled.count)
                current.firstSlotOneOffs = 1
                current.firstSlotWithOtherEdits = 1
                XCTAssertEqual(outcome, .seriesWithExceptions(current), label)
                XCTAssertEqual(after.events.filter { UndoPostState.sameInstant($0.start, moved[shape.deleted]) }.count, 0, "the own delete stays deleted, \(label)")
                XCTAssertEqual(after.events.filter { UndoPostState.sameInstant($0.start, moved[shape.own]) }.count, shape.pastWindow ? 2 : 1, label)
                XCTAssertEqual(after.events.filter { UndoPostState.sameInstant($0.start, moved[1]) }.map(\.title), ["Edited 1"], "C back with its edit, \(label)")
                XCTAssertTrue(text.contains(UndoOperation.collisionOtherEditsHedge(1)), "the hedge, \(label)")
            }
        }
    }

    /// Until #659 a known limit (verify r10 row 1), and the test keeps its name: a weekly series of eight, its 2nd (C) and
    /// 4th (D) occurrences retitled, then the whole series moved one week later, nothing deleted. C's stale `/RID=` names
    /// the moved first slot; D's names the moved third slot, which a plain occurrence keeps. The decision writes back; the
    /// restore removes C's and D's own slots and writes both back, so the calendar is the calendar before the delete.
    /// The count read 1 where none was deleted on its own (a kept slot is never surplus, so D's own slot is unaccounted).
    /// #659: D's record is stale (its slot is also kept) and D starts at an unaccounted slot, so that slot is not counted:
    /// the count reads 0. The record holds D, so the answer still gives the hedge, which names no direction.
    // spec-example: undo-history-discard / #560 known limit, a record at a later plain slot
    func testKnownLimitARecordAtALaterPlainSlotCountsOneTooMany() throws {
        for zone in zones {
            let label = zone.identifier
            let all = localSlots(stepDays: 7, count: 10, in: zone)
            let original = Array(all[0..<8]), moved = Array(all[1..<9])
            let store = FakeSeriesExceptionsStore()
            let occurrences = store.addSeries(id: "S", calendar: "C", title: "Standup", slots: moved)
            for index in [1, 3] {
                occurrences[index].id = "S" + zonedRID(original[index])
                occurrences[index].external = "X-S" + zonedRID(original[index])
                occurrences[index].detached = true
                occurrences[index].title = "Edited \(index)"
            }
            let before = calendar(of: store)
            let exceptions = try XCTUnwrap(SeriesExceptionsUndo.capture(of: occurrences[0], in: store, now: moved[0].addingTimeInterval(-30 * day)), label)
            XCTAssertEqual(Set(exceptions.detached.map(\.slot)), [moved[0], moved[2]], "D's stale slot is the plain third, \(label)")
            XCTAssertTrue(exceptions.keptSlots.contains { UndoPostState.sameInstant($0, moved[2]) }, label)
            let snapshot = recorded(exceptions, stepDays: 7, start: moved[0], zone: zone, count: 8)
            XCTAssertEqual(CollisionYield.decide(snapshot, host: zone), .writeBack, label)
            let after = FakeSeriesExceptionsStore()
            after.zone = zone
            after.seriesSlots = moved
            let (text, outcome) = try SeriesExceptionsUndo.undoDeleteEvent(snapshot, calendar: snapshot.calendarIdentifier, in: after)
            var current = SeriesExceptionsRestorer.Outcome(stayedDeleted: 0, oneOffs: 2)
            current.firstSlotOneOffs = 1
            current.firstSlotWithOtherEdits = 1
            XCTAssertEqual(outcome, .seriesWithExceptions(current), "#659: none counted, none was deleted, \(label)")
            XCTAssertEqual(calendar(of: after), before, "the calendar as before the delete, \(label)")
            XCTAssertEqual(after.events.count, before.count, label)
            XCTAssertTrue(text.contains("can be off by one for each of them, in either direction"), "the hedge, \(label)")
        }
    }

    // MARK: - #659: a stale record at a later plain slot

    /// #659: an occurrence retitled on its own, then the whole series moved by one whole period so its stale `/RID=`
    /// names a slot of the moved series that a plain occurrence keeps, and not the first slot (later by one period with
    /// the third or fifth occurrence edited; earlier by one period with the second edited). Nothing collides at the first
    /// slot, so the decision is `main`'s path. The restore removes the edited occurrence's own slot and writes the one-off
    /// at its start, which is that slot: the calendar is the calendar before the delete, and the count of occurrences
    /// deleted on their own does not include that slot. With one occurrence really deleted on its own the count is 1.
    /// `main` counted one more in each.
    // spec-example: undo-history-discard / #659 a stale record at a later plain slot is not counted as deleted
    func testAStaleRecordAtALaterPlainSlotIsNotCountedAsDeleted() throws {
        for zone in zones {
            for stepDays in [1, 7] {
                // (label, the moved slots' offset in periods against the original, the edited index, an index deleted on its own)
                let shapes: [(String, Int, Int, Int?)] = [
                    ("later, third edited", 1, 2, nil), ("later, fifth edited", 1, 4, nil), ("earlier, second edited", -1, 1, nil),
                    ("later, third edited, sixth deleted", 1, 2, 5), ("earlier, second edited, fifth deleted", -1, 1, 4),
                ]
                for (name, shift, edited, deleted) in shapes {
                    let label = "\(zone.identifier), step \(stepDays) d, \(name)"
                    let all = localSlots(stepDays: stepDays, count: 10, in: zone)
                    let original = Array(all[1..<7]), moved = Array(all[(1 + shift)..<(7 + shift)])
                    let store = FakeSeriesExceptionsStore()
                    let occurrences = store.addSeries(id: "S", calendar: "C", title: "Standup", slots: moved)
                    occurrences[edited].id = "S" + zonedRID(original[edited])
                    occurrences[edited].external = "X-S" + zonedRID(original[edited])
                    occurrences[edited].detached = true
                    occurrences[edited].title = "Edited"
                    if let deleted { store.drop(occurrences[deleted]) }
                    let before = calendar(of: store)
                    let exceptions = try XCTUnwrap(SeriesExceptionsUndo.capture(of: occurrences[0], in: store, now: moved[0].addingTimeInterval(-30 * day)), label)
                    let stale = moved[edited - shift]
                    XCTAssertEqual(exceptions.detached.map(\.slot), [stale], "the stale /RID= names another slot of the moved series, \(label)")
                    XCTAssertTrue(exceptions.keptSlots.contains { UndoPostState.sameInstant($0, stale) }, "which a plain occurrence keeps, \(label)")
                    XCTAssertFalse(exceptions.collidesAtFirstSlot(seriesStart: moved[0]), label)
                    let snapshot = recorded(exceptions, stepDays: stepDays, start: moved[0], zone: zone, count: 6)
                    XCTAssertEqual(CollisionYield.decide(snapshot, host: zone), .none, label)
                    let after = FakeSeriesExceptionsStore()
                    after.zone = zone
                    after.seriesSlots = moved
                    let (_, outcome) = try SeriesExceptionsUndo.undoDeleteEvent(snapshot, calendar: snapshot.calendarIdentifier, in: after)
                    XCTAssertEqual(outcome, .seriesWithExceptions(SeriesExceptionsRestorer.Outcome(stayedDeleted: deleted == nil ? 0 : 1, oneOffs: 1)), label)
                    XCTAssertEqual(calendar(of: after), before, "the calendar as before the delete, \(label)")
                    XCTAssertEqual(after.events.count, before.count, label)
                }
            }
        }
    }

    /// #659, where the count is left as on `main`: the edited occurrence was also moved by its own edit (two hours later)
    /// before the whole-series move, so it starts at no slot the record leaves unaccounted for and the record cannot show
    /// that the slot removed is the one it left. The calendar is the calendar before the delete; the count stays 1 where
    /// none was deleted on its own.
    // spec-example: undo-history-discard / #659 the count is left where the edited occurrence starts at no unaccounted slot
    func testAStaleRecordThatStartsAtNoUnaccountedSlotKeepsTheCount() throws {
        for zone in zones {
            let label = zone.identifier
            let all = localSlots(stepDays: 7, count: 10, in: zone)
            let original = Array(all[1..<7]), moved = Array(all[2..<8])
            let store = FakeSeriesExceptionsStore()
            let occurrences = store.addSeries(id: "S", calendar: "C", title: "Standup", slots: moved)
            occurrences[2].id = "S" + zonedRID(original[2])
            occurrences[2].external = "X-S" + zonedRID(original[2])
            occurrences[2].detached = true
            occurrences[2].title = "Edited"
            occurrences[2].start = moved[2].addingTimeInterval(2 * 3600)
            let before = calendar(of: store)
            let exceptions = try XCTUnwrap(SeriesExceptionsUndo.capture(of: occurrences[0], in: store, now: moved[0].addingTimeInterval(-30 * day)), label)
            XCTAssertEqual(exceptions.detached.map(\.slot), [moved[1]], label)
            let snapshot = recorded(exceptions, stepDays: 7, start: moved[0], zone: zone, count: 6)
            let after = FakeSeriesExceptionsStore()
            after.zone = zone
            after.seriesSlots = moved
            let (_, outcome) = try SeriesExceptionsUndo.undoDeleteEvent(snapshot, calendar: snapshot.calendarIdentifier, in: after)
            XCTAssertEqual(outcome, .seriesWithExceptions(SeriesExceptionsRestorer.Outcome(stayedDeleted: 1, oneOffs: 1)), "the count as on main, \(label)")
            XCTAssertEqual(calendar(of: after), before, "the calendar as before the delete, \(label)")
        }
    }

    // MARK: - #665 (a): a stale record outside the windows

    /// #665 (a): an occurrence retitled on its own, then the whole series moved later by two or three whole periods, so
    /// its stale `/RID=` names a slot more than a day before the moved first slot, before the window the delete checks.
    /// The capture keeps it apart (`strays`): its recorded slot is outside the windows and it starts inside them. The undo
    /// removes the slot it left (unaccounted), writes it back as a one-off at its start with its edit, and does not count
    /// that slot as deleted on its own: the calendar is the calendar before the delete. With one other occurrence deleted
    /// on its own the count is 1. On `main` the record held no edit, the occurrence was lost and its slot was counted.
    // spec-example: undo-history-discard / #665 a stale record outside the windows is written back
    func testAStaleRecordOutsideTheWindowsIsWrittenBack() throws {
        for zone in zones {
            for (stepDays, periods) in [(7, 2), (1, 3)] {
                for deleted in [nil, 4] as [Int?] {
                    let label = "\(zone.identifier), step \(stepDays) d, moved \(periods) periods, deleted \(String(describing: deleted))"
                    let all = localSlots(stepDays: stepDays, count: 12, in: zone)
                    let original = Array(all[0..<6]), moved = Array(all[periods..<(6 + periods)])
                    let store = FakeSeriesExceptionsStore()
                    let occurrences = store.addSeries(id: "S", calendar: "C", title: "Standup", slots: moved)
                    occurrences[1].id = "S" + zonedRID(original[1])
                    occurrences[1].external = "X-S" + zonedRID(original[1])
                    occurrences[1].detached = true
                    occurrences[1].title = "Edited"
                    if let deleted { store.drop(occurrences[deleted]) }
                    let before = calendar(of: store)
                    let exceptions = try XCTUnwrap(SeriesExceptionsUndo.capture(of: occurrences[0], in: store, now: moved[0].addingTimeInterval(-30 * day)), label)
                    XCTAssertFalse(SeriesExceptionsPlanner.inWindows(original[1], exceptions.windows), "the stale slot is before the windows, \(label)")
                    XCTAssertTrue(exceptions.detached.isEmpty, label)
                    XCTAssertEqual(exceptions.strays.map(\.slot), [original[1]], label)
                    XCTAssertEqual(exceptions.strays.map(\.snapshot.startDate), [moved[1]], label)
                    let snapshot = recorded(exceptions, stepDays: stepDays, start: moved[0], zone: zone, count: 6)
                    XCTAssertEqual(CollisionYield.decide(snapshot, host: zone), .none, label)
                    let after = FakeSeriesExceptionsStore()
                    after.zone = zone
                    after.seriesSlots = moved
                    let (_, outcome) = try SeriesExceptionsUndo.undoDeleteEvent(snapshot, calendar: snapshot.calendarIdentifier, in: after)
                    XCTAssertEqual(outcome, .seriesWithExceptions(SeriesExceptionsRestorer.Outcome(stayedDeleted: deleted == nil ? 0 : 1, oneOffs: 1)), label)
                    XCTAssertEqual(calendar(of: after), before, "the calendar as before the delete, \(label)")
                    XCTAssertEqual(after.events.count, before.count, label)
                }
            }
        }
    }

    /// #665 (a), known limit (the cross-model review of 2026-12-11): strays alone do not make a record. With no kept and no
    /// recorded slot inside the windows the capture gives none, as before #665, so the undo restores from the rules alone:
    /// the edit is not applied and occurrences deleted on their own come back (the answer says so).
    func testStraysAloneDoNotMakeARecord() {
        let window = DateInterval(start: date(2027, 3, 1, 0, in: utc), duration: 10 * day)
        let inside = date(2027, 3, 2, 6, in: utc), before = date(2027, 2, 1, 6, in: utc)
        let row = SeriesExceptionsPlanner.ObservedOccurrence(
            ids: .init(eventIdentifier: "S" + zonedRID(before), externalIdentifier: "X-S" + zonedRID(before)), isDetached: true,
            occurrenceDate: inside, startDate: inside, snapshot: UndoSnapshotFixtures.event(title: "Edited", startDate: inside))
        XCTAssertNil(SeriesExceptionsPlanner.capture([row], of: .init(eventIdentifier: "S", externalIdentifier: "X-S"), windows: [window]))
    }

    /// #665 (a), what is not recorded: an edited occurrence whose recorded slot AND start are outside the windows is left
    /// to the rule as before (a one-off there would stand beside the rule's own occurrence).
    func testAnEditedOccurrenceRecordedAndStartingOutsideTheWindowsIsNotAStray() {
        let window = DateInterval(start: date(2027, 3, 1, 0, in: utc), duration: 10 * day)
        let inside = date(2027, 3, 2, 6, in: utc), outside = date(2027, 3, 20, 6, in: utc), before = date(2027, 2, 1, 6, in: utc)
        func observed(_ id: String, start: Date, detached: Bool) -> SeriesExceptionsPlanner.ObservedOccurrence {
            .init(ids: .init(eventIdentifier: id, externalIdentifier: "X-" + id), isDetached: detached, occurrenceDate: start, startDate: start,
                  snapshot: UndoSnapshotFixtures.event(title: detached ? "Edited" : "Standup", startDate: start))
        }
        let rows = [observed("S", start: inside, detached: false),
                    observed("S" + zonedRID(before), start: outside, detached: true)]
        let exceptions = SeriesExceptionsPlanner.capture(rows, of: .init(eventIdentifier: "S", externalIdentifier: "X-S"), windows: [window])
        XCTAssertEqual(exceptions?.strays.count, 0)
        XCTAssertEqual(exceptions?.detached.count, 0)
    }

    /// Verify r7 row 7 (U4): a series with no time zone is decided in the store's host zone. A weekly series across Los
    /// Angeles' 2027-03-14 offset change, no time zone, its record colliding at the first slot with C starting at the
    /// fourth slot: in the host zone (Los Angeles) the kept slots are the rule's and the fourth is unaccounted for, so C is
    /// written back; expanded in UTC the kept slots after the change would not be the rule's and the decision would be
    /// `main`'s path (`.none`). Verify r9 row 7: at this head that path does not lose C where the store generates every
    /// recorded slot, as it does here: the restore meets the collision the decision did not show, deletes the recreated
    /// series again and refuses, entry kept (`SeriesExceptionsRestorer.restore`); `main` itself keeps the first
    /// occurrence from the rule and loses C.
    func testASeriesWithoutAZoneIsDecidedInTheHostZone() throws {
        let la = losAngeles
        let s = localSlots(stepDays: 7, count: 6, in: la)
        let window = DateInterval(start: s[0].addingTimeInterval(-day), end: s[5].addingTimeInterval(day))
        let exceptions = SeriesExceptions(window: window, keptSlots: [s[0], s[1], s[2], s[4], s[5]],
                                          detached: [DetachedOccurrence(slot: s[0], snapshot: UndoSnapshotFixtures.event(title: "Edited", startDate: s[3]))])
        let rule = EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, end: EKRecurrenceEnd(occurrenceCount: 6))
        let snapshot = UndoSnapshotFixtures.event(title: "Standup", startDate: s[0], recurrence: rule, timeZone: nil)
            .withExceptions(exceptions).withSeriesIdentity(.init(eventIdentifier: "S", externalIdentifier: "X-S"))
        XCTAssertNil(snapshot.timeZone)
        XCTAssertEqual(CollisionYield.decide(snapshot, host: utc), .none, "in UTC the decision would differ")
        let after = FakeSeriesExceptionsStore()
        after.zone = la
        after.seriesSlots = s
        let (_, outcome) = try SeriesExceptionsUndo.undoDeleteEvent(snapshot, calendar: snapshot.calendarIdentifier, in: after)
        var expected = SeriesExceptionsRestorer.Outcome(stayedDeleted: 0, oneOffs: 1)
        expected.firstSlotOneOffs = 1
        XCTAssertEqual(outcome, .seriesWithExceptions(expected))
        XCTAssertEqual(after.events.filter { $0.title == "Edited" }.map(\.start), [s[3]])
    }

    // MARK: - the zoned production path is main's (F8)

    /// A zoned series' stale `/RID=` after a whole-series move by 24 hours minus the host's offset, by
    /// minus the offset, by three hours, and by none, on a daily and a weekly series, the edit at the
    /// second, third or fifth occurrence: the production capture records what `main`'s capture recorded
    /// (one reading each), and the store-level restore removes, creates and answers what `main`'s did, in every
    /// cell but one. #560: the cell at UTC, daily, moved 24 hours, second occurrence edited (the stale `/RID=` is
    /// the moved series' first slot, also kept as plain) is carved out by its coordinates: there `main` loses the
    /// second occurrence and production, writing the colliding record back, has it back with its edit; nothing else differs. Every other
    /// cell's record has no collision (`CollisionYield.decide` is `.none`).
    func testAZonedRecordIsCapturedAndRestoredAsOnMain() throws {
        var cases = 0, notApplied = 0, applied = 0, divergedFor560 = 0, divergedFor659 = 0
        for zone in zones {
            let offset = TimeInterval(zone.secondsFromGMT(for: date(2027, 3, 1, 6, in: zone)))
            for move: TimeInterval in [24 * 3600 - offset, -offset, 3 * 3600, 0] {
                for step: TimeInterval in [day, 7 * day] {
                    for edited: Int in [1, 2, 4] {
                        let first = date(2027, 3, 1, 6, in: zone)
                        let slots = (0..<6).map { first.addingTimeInterval(Double($0) * step) }
                        let (store, occurrences, moved) = movedSeries(slots: slots, edited: edited, move: move)
                        let now = slots[0].addingTimeInterval(-30 * day)
                        let label = "\(zone.identifier) move \(move / 3600) h, step \(step / day) d, edited \(edited)"

                        let current = try XCTUnwrap(SeriesExceptionsUndo.capture(of: occurrences[0], in: store, now: now), label)
                        let window = current.window
                        let observed = store.events.map(store.observed)
                        let onMain = try XCTUnwrap(SeriesExceptionsPlanner.captureOnMain(observed, of: .init(eventIdentifier: "S", externalIdentifier: "X-S"),
                                                                                         windows: [window]), label)
                        XCTAssertEqual(current.keptSlots, onMain.keptSlots, label)
                        XCTAssertEqual(current.detached.map { $0.slot }, onMain.detached.map { $0.slot }, label)

                        let rule = EKRecurrenceRule(recurrenceWith: step == day ? .daily : .weekly, interval: 1, end: EKRecurrenceEnd(occurrenceCount: 6))
                        let decision = CollisionYield.decide(UndoSnapshotFixtures.event(title: "Standup", startDate: moved[0], recurrence: rule, timeZone: zone)
                            .withExceptions(current), host: zone)
                        let writingBack = decision == .writeBack
                        let (answer, log, left) = restore(current, slots: moved, zone: zone, onMain: false, writingBack: writingBack)
                        let main = restore(onMain, slots: moved, zone: zone, onMain: true)
                        cases += 1
                        // #560 (PR #558 round 2: H3, H28, H44): a move by one whole period puts the stale `/RID=` on
                        // the series' first slot, its anchor. `main` applies the record there, writes no one-off and
                        // removes the edited occurrence's own slot; production's record collides there and is written back
                        // (strategy W): the edited occurrence comes back as a one-off at its start, with its edit.
                        let is560Cell = zone == utc && move == day && step == day && edited == 1
                        if is560Cell {
                            divergedFor560 += 1
                            XCTAssertEqual(decision, .writeBack, label)
                            XCTAssertEqual(main.answer, "Outcome(stayedDeleted: 1, oneOffs: 0, firstOccurrenceKeptFromRule: true, notApplied: false, recreatedFromStandIn: false, firstSlotOneOffs: 0, firstSlotWithOtherEdits: 0)", label)
                            XCTAssertEqual(main.left.count, 5, "main loses the second slot, \(label)")
                            XCTAssertEqual(answer, "Outcome(stayedDeleted: 0, oneOffs: 1, firstOccurrenceKeptFromRule: false, notApplied: false, recreatedFromStandIn: false, firstSlotOneOffs: 1, firstSlotWithOtherEdits: 0)", label)
                            XCTAssertEqual(Set(left), calendar(of: store), "the calendar as before the delete, \(label)")
                            XCTAssertEqual(left.count, 6, label)
                            // Beside `main`, the calendar differs only by the second occurrence, back with its edit.
                            XCTAssertEqual(Set(left).subtracting(main.left), ["Edited@\(moved[1].timeIntervalSinceReferenceDate)"], label)
                            XCTAssertTrue(Set(main.left).isSubset(of: left), label)
                            continue
                        }
                        XCTAssertEqual(decision, .none, "no collision, \(label)")
                        // #659: at UTC, daily, moved 24 hours, the third or fifth occurrence edited: the stale `/RID=` is a
                        // later slot of the moved series that a plain occurrence keeps. `main` counts the edited occurrence's
                        // own slot as deleted on its own; production does not. The removals, the one-off and the calendar
                        // are `main`'s.
                        if zone == utc && move == day && step == day && edited != 1 {
                            divergedFor659 += 1
                            XCTAssertTrue(main.answer.hasPrefix("Outcome(stayedDeleted: 1, oneOffs: 1,"), label)
                            XCTAssertEqual(answer, main.answer.replacingOccurrences(of: "stayedDeleted: 1,", with: "stayedDeleted: 0,"), label)
                            XCTAssertEqual(log, main.log, label)
                            XCTAssertEqual(left, main.left, label)
                            XCTAssertEqual(Set(left), calendar(of: store), "the calendar as before the delete, \(label)")
                            applied += 1
                            continue
                        }
                        XCTAssertEqual(answer, main.answer, label)
                        XCTAssertEqual(log, main.log, label)
                        XCTAssertEqual(left, main.left, label)
                        if answer.contains("notApplied: true") {
                            notApplied += 1
                        } else if left.contains(where: { $0.hasPrefix("Edited@") }) {
                            applied += 1
                        } else {
                            XCTFail("no other cell loses the edited occurrence, \(label)")
                        }
                    }
                }
            }
        }
        XCTAssertEqual(cases, 72)
        // Both outcomes are reached: a move of none applies the edit, a move off the rule applies nothing.
        XCTAssertGreaterThan(applied, 10)
        XCTAssertGreaterThan(notApplied, 10)
        // #560: the daily move by 24 hours at UTC (24 hours minus an offset of 0), the second occurrence edited:
        // its stale `/RID=` is then the moved series' first slot. The only cell that differs from `main`.
        XCTAssertEqual(divergedFor560, 1)
        // #659: the same move with the third or the fifth occurrence edited: the count alone differs from `main`.
        XCTAssertEqual(divergedFor659, 2)
        print("ZONED cases \(cases) applied \(applied) notApplied \(notApplied) diverged from main (#560) \(divergedFor560)")
    }

    /// The store-level restore of `exceptions` on a store whose recreated series ("R") generates `slots`.
    private func restore(_ exceptions: SeriesExceptions, slots: [Date], zone: TimeZone, onMain: Bool, writingBack: Bool = false) -> (answer: String, log: [String], left: [String]) {
        let store = FakeSeriesExceptionsStore()
        store.zone = zone
        let restored = FakeSeriesExceptionsStore.Event(id: "R", external: "X-R", calendar: "C", title: "Standup", start: slots[0],
                                                      occurrenceDate: slots[0], hasRules: true)
        store.add(restored)
        for slot in slots.dropFirst() {
            store.add(FakeSeriesExceptionsStore.Event(id: "R", external: "X-R", calendar: "C", title: "Standup", start: slot,
                                                      occurrenceDate: slot, hasRules: true))
        }
        let answer: String
        do {
            let outcome = onMain ? try SeriesExceptionsUndo.restoreAtBase(exceptions, of: restored, in: store)
                                 : try SeriesExceptionsUndo.restore(exceptions, of: restored, writingBack: writingBack, in: store)
            answer = "\(outcome)"
        } catch {
            answer = "threw \(error)"
        }
        return (answer, store.log, store.events.map { "\($0.title)@\($0.start.timeIntervalSinceReferenceDate)" })
    }
}
