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

    /// A weekly or daily rule of six, ending by count, recorded at `start` in `zone`.
    private func recorded(_ exceptions: SeriesExceptions, stepDays: Int, start: Date, zone: TimeZone, count: Int = 6,
                          openRuleBeside: Bool = false) -> EventSnapshot {
        let rule = EKRecurrenceRule(recurrenceWith: stepDays == 1 ? .daily : .weekly, interval: 1, end: EKRecurrenceEnd(occurrenceCount: count))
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
    /// measured. The whole series deleted and the delete undone: only the colliding record yields, so every occurrence
    /// is back and the second without its edit, and the answer says so; `main`'s restore of the same record loses the
    /// edited occurrence's slot.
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
                XCTAssertEqual(CollisionYield.decide(snapshot, host: zone), .yield(trueSlot: moved[1]), label)
                let after = FakeSeriesExceptionsStore()
                after.zone = zone
                after.seriesSlots = moved
                let (text, outcome) = try SeriesExceptionsUndo.undoDeleteEvent(snapshot, calendar: snapshot.calendarIdentifier, in: after)

                var expected = SeriesExceptionsRestorer.Outcome(stayedDeleted: 0, oneOffs: 0)
                expected.cameBackWithoutEdit = 1
                XCTAssertEqual(outcome, .seriesWithExceptions(expected), label)
                XCTAssertEqual(after.starts(of: "E1"), moved, "every occurrence is back, \(label)")
                XCTAssertTrue(text.hasSuffix(". " + UndoOperation.collisionYieldedNote(1)), text)
                XCTAssertTrue(text.contains("0 occurrence(s) deleted on their own earlier stayed deleted, 0 occurrence(s) edited on their own came back"), text)

                // `main`'s restore of the same record (ruling A's copy) leaves five occurrences, none at the second moved slot
                // (whatever its title).
                let main = restore(exceptions, slots: moved, zone: zone, onMain: true)
                XCTAssertEqual(main.left.count, 5, label)
                XCTAssertFalse(main.left.contains { $0.hasSuffix("@\(moved[1].timeIntervalSinceReferenceDate)") }, "\(label): \(main.left)")
            }
        }
    }

    /// #560 fix round 1 (verify r1 row 1): the second occurrence edited to start an hour before the first, then the
    /// whole series moved one period later, read through the series object (no stand-in). Its stale `/RID=` names the
    /// moved first slot; it starts at no slot of the rule, and the second slot is the only one the record neither keeps
    /// nor gives another edit, so it yields there. Not measured on a device.
    // spec-example: undo-history-discard / #560 edited occurrence moved before the first slot
    func testAnEditedOccurrenceMovedBeforeTheFirstSlotYieldsToItsSlotThroughTheSeriesObject() throws {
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
                let after = FakeSeriesExceptionsStore()
                after.zone = zone
                after.seriesSlots = moved
                let (text, outcome) = try SeriesExceptionsUndo.undoDeleteEvent(snapshot, calendar: snapshot.calendarIdentifier, in: after)

                var expected = SeriesExceptionsRestorer.Outcome(stayedDeleted: 0, oneOffs: 0)
                expected.cameBackWithoutEdit = 1
                XCTAssertEqual(outcome, .seriesWithExceptions(expected), label)
                XCTAssertEqual(after.starts(of: "E1"), moved, label)
                XCTAssertTrue(text.hasSuffix(". " + UndoOperation.collisionYieldedNote(1)), text)
            }
        }
    }

    /// #560 fix round 2, refused since the decision of 2026-12-07: a record read through a stand-in (#326) whose
    /// colliding edited occurrence starts before the series' start. Whether a delete through a stand-in removes
    /// occurrences before the stand-in is not measured (#662, #673), so the undo writes nothing and keeps the entry.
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
    /// count. The record yields to the third's slot: the rule's slots from the stand-in on come back; `main`'s path loses
    /// the third occurrence's slot.
    // spec-example: undo-history-discard / #560 later move read through a stand-in
    func testALaterMoveReadThroughAStandInYieldsToItsSlot() throws {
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
                XCTAssertEqual(CollisionYield.decide(snapshot, host: zone), .yield(trueSlot: moved[2]), label)
                let ruleSlots = Array(moved.dropFirst())
                let after = FakeSeriesExceptionsStore()
                after.zone = zone
                after.seriesSlots = ruleSlots
                let (text, outcome) = try SeriesExceptionsUndo.undoDeleteEvent(snapshot, calendar: snapshot.calendarIdentifier, in: after)

                var expected = SeriesExceptionsRestorer.Outcome(stayedDeleted: 0, oneOffs: 0)
                expected.cameBackWithoutEdit = 1
                XCTAssertEqual(outcome, .seriesWithExceptions(expected), label)
                XCTAssertEqual(after.starts(of: "E1"), ruleSlots, "every slot the rule gives from the stand-in on, \(label)")
                XCTAssertTrue(text.hasSuffix(". " + UndoOperation.collisionYieldedNote(1)), text)
                let main = restore(exceptions, slots: ruleSlots, zone: zone, onMain: true)
                XCTAssertFalse(main.left.contains { $0.hasSuffix("@\(moved[2].timeIntervalSinceReferenceDate)") }, "main loses the third's slot, \(label): \(main.left)")
            }
        }
    }

    /// #560 fix rounds 3-4, refused since the decision of 2026-12-07 (verify r3 row 1, r4 row 1): a series with a rule
    /// that ends by count, alone or beside an open rule, read through a stand-in. The stand-in's snapshot keeps the rule's
    /// count and the recreated series starts at the stand-in, so the rule gives as many slots past the series' end as
    /// occurrences precede the stand-in, which the record cannot tell apart from ones deleted on their own. The undo
    /// writes nothing and keeps the entry. Through the series object there is no extra slot and the record yields (the
    /// other tests).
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

    /// #560 (verify r1 row 9; verify r6 row 3): a record of this shape that also holds other exceptions. The second
    /// occurrence retitled, the whole series moved one day later; then:
    /// - the third retitled after the move (its slot recorded correctly), nothing deleted: only C's slot is missing from
    ///   the record, so C yields; the third is written back as a one-off, as on `main`, which loses C;
    /// - the same with the fifth deleted on its own: two slots are missing, and the record cannot say which is C's, so
    ///   the undo is refused and nothing is written (`main` restores without C);
    /// - the third retitled before the move too (its `/RID=` stale, recorded at the second slot): the second is that
    ///   record's slot, so no candidate is left; refused.
    // spec-example: undo-history-discard / #560 record with other exceptions
    func testARecordWithOtherExceptionsYieldsOnlyWhenOneSlotIsMissing() throws {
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
                let at = { (title: String, slot: Date) in "\(title)@\(slot.timeIntervalSinceReferenceDate)" }
                let main = restore(exceptions, slots: moved, zone: zone, onMain: true)
                XCTAssertFalse(main.left.contains(at("Standup", moved[1])), "main loses C, \(label)")
                if staleThird || deleteFifth {
                    XCTAssertEqual(CollisionYield.decide(snapshot, host: zone), .refuse(.slotNotIdentified), label)
                    assertRefused(snapshot, slots: moved, zone: zone, reason: .slotNotIdentified, label)
                    continue
                }
                XCTAssertEqual(CollisionYield.decide(snapshot, host: zone), .yield(trueSlot: moved[1]), label)
                let after = FakeSeriesExceptionsStore()
                after.zone = zone
                after.seriesSlots = moved
                let (text, outcome) = try SeriesExceptionsUndo.undoDeleteEvent(snapshot, calendar: snapshot.calendarIdentifier, in: after)
                var expected = SeriesExceptionsRestorer.Outcome(stayedDeleted: 0, oneOffs: 1)
                expected.cameBackWithoutEdit = 1
                XCTAssertEqual(outcome, .seriesWithExceptions(expected), label)
                XCTAssertTrue(text.hasSuffix(". " + UndoOperation.collisionYieldedNote(1)), text)
                let expectedLeft: Set<String> = [at("Standup", moved[0]), at("Standup", moved[1]), at("Third", moved[2]), at("Standup", moved[3]),
                                                 at("Standup", moved[4]), at("Standup", moved[5])]
                XCTAssertEqual(Set(after.events.map { at($0.title, $0.start) }), expectedLeft, label)
                XCTAssertEqual(after.events.count, expectedLeft.count, "no duplicate, \(label)")
                XCTAssertEqual(Set(main.left), expectedLeft.subtracting([at("Standup", moved[1])]), label)
            }
        }
    }

    // MARK: - the zoned production path is main's (F8)

    /// A zoned series' stale `/RID=` after a whole-series move by 24 hours minus the host's offset, by
    /// minus the offset, by three hours, and by none, on a daily and a weekly series, the edit at the
    /// second, third or fifth occurrence: the production capture records what `main`'s capture recorded
    /// (one reading each), and the store-level restore removes, creates and answers what `main`'s did, in every
    /// cell but one. #560: the cell at UTC, daily, moved 24 hours, second occurrence edited (the stale `/RID=` is
    /// the moved series' first slot, also kept as plain) is carved out by its coordinates: there `main` loses the
    /// second slot and production, the colliding record yielding, has it back plain; nothing else differs. Every other
    /// cell's record has no collision (`CollisionYield.decide` is `.none`).
    func testAZonedRecordIsCapturedAndRestoredAsOnMain() throws {
        var cases = 0, notApplied = 0, applied = 0, divergedFor560 = 0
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
                        var yielding: Date?
                        if case .yield(let slot) = decision { yielding = slot }
                        let (answer, log, left) = restore(current, slots: moved, zone: zone, onMain: false, yielding: yielding)
                        let main = restore(onMain, slots: moved, zone: zone, onMain: true)
                        cases += 1
                        // #560 (PR #558 round 2: H3, H28, H44): a move by one whole period puts the stale `/RID=` on
                        // the series' first slot, its anchor. `main` applies the record there, writes no one-off and
                        // removes the edited occurrence's true slot; production's record collides there and yields that slot, the only one
                        // missing from the record, so the edited occurrence comes back plain (verify r6 row 8).
                        let is560Cell = zone == utc && move == day && step == day && edited == 1
                        if is560Cell {
                            divergedFor560 += 1
                            XCTAssertEqual(decision, .yield(trueSlot: moved[1]), label)
                            XCTAssertEqual(main.answer, "Outcome(stayedDeleted: 1, oneOffs: 0, firstOccurrenceKeptFromRule: true, notApplied: false, recreatedFromStandIn: false, cameBackWithoutEdit: 0)", label)
                            XCTAssertEqual(main.left.count, 5, "main loses the second slot, \(label)")
                            XCTAssertEqual(answer, "Outcome(stayedDeleted: 0, oneOffs: 0, firstOccurrenceKeptFromRule: false, notApplied: false, recreatedFromStandIn: false, cameBackWithoutEdit: 1)", label)
                            XCTAssertEqual(left, moved.map { "Standup@\($0.timeIntervalSinceReferenceDate)" }, "every slot is back, \(label)")
                            // Beside `main`, the calendar differs only by the second slot, back plain.
                            XCTAssertEqual(Set(left).subtracting(main.left), ["Standup@\(moved[1].timeIntervalSinceReferenceDate)"], label)
                            XCTAssertTrue(Set(main.left).isSubset(of: left), label)
                            continue
                        }
                        XCTAssertEqual(decision, .none, "no collision, \(label)")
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
        print("ZONED cases \(cases) applied \(applied) notApplied \(notApplied) diverged from main (#560) \(divergedFor560)")
    }

    /// The store-level restore of `exceptions` on a store whose recreated series ("R") generates `slots`.
    private func restore(_ exceptions: SeriesExceptions, slots: [Date], zone: TimeZone, onMain: Bool, yielding: Date? = nil) -> (answer: String, log: [String], left: [String]) {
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
                                 : try SeriesExceptionsUndo.restore(exceptions, of: restored, yielding: yielding, in: store)
            answer = "\(outcome)"
        } catch {
            answer = "threw \(error)"
        }
        return (answer, store.log, store.events.map { "\($0.title)@\($0.start.timeIntervalSinceReferenceDate)" })
    }
}
