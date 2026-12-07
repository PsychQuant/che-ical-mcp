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

    /// #560: a series' second occurrence retitled, the whole series then moved later by one whole period (daily
    /// +24 h, weekly +7 days), the edited occurrence keeping its `/RID=` at the old slot, which is now the moved
    /// series' first slot, where the plain new first occurrence is also listed. Measured on a device (iCloud,
    /// 2026-11-17) for the daily +24 h case on `main` only; the weekly case follows by the same arithmetic and is not
    /// measured. The whole series deleted and the delete undone: the series comes back from its rules alone with every
    /// occurrence and says so, while `main`'s restore of the same record loses the edited occurrence's slot.
    // spec-example: undo-history-discard / #560 moved one period later
    func testTheWholeSeriesUndoAfterAMoveByOnePeriodKeepsEveryOccurrence() throws {
        for zone in zones {
            for stepDays in [1, 7] {
                let label = "\(zone.identifier), step \(stepDays) d"
                let (store, occurrences, original, moved) = movedByPeriods(stepDays: stepDays, edited: 1, in: zone)
                let exceptions = try XCTUnwrap(SeriesExceptionsUndo.capture(of: occurrences[0], in: store, now: original[0].addingTimeInterval(-30 * day)), label)
                XCTAssertTrue(exceptions.keptSlots.contains(moved[0]), label)
                XCTAssertEqual(exceptions.detached.map(\.slot), [moved[0]], "the stale /RID= names the first slot, \(label)")

                let rule = EKRecurrenceRule(recurrenceWith: stepDays == 1 ? .daily : .weekly, interval: 1, end: EKRecurrenceEnd(occurrenceCount: 6))
                let recorded = UndoSnapshotFixtures.event(title: "Standup", startDate: moved[0], recurrence: rule, timeZone: zone)
                    .withExceptions(exceptions).withSeriesIdentity(.init(eventIdentifier: "S", externalIdentifier: "X-S"))
                let after = FakeSeriesExceptionsStore()
                after.zone = zone
                after.seriesSlots = moved
                let (text, outcome) = try SeriesExceptionsUndo.undoDeleteEvent(recorded, calendar: recorded.calendarIdentifier, in: after)

                XCTAssertEqual(outcome, .seriesWithExceptions(.init(stayedDeleted: 0, oneOffs: 0, notApplied: true)), label)
                XCTAssertEqual(after.starts(of: "E1"), moved, "every occurrence is back, \(label)")
                XCTAssertTrue(text.contains("Restored from the series rules alone: the recorded exceptions did not match"), text)
                XCTAssertFalse(text.contains("stayed deleted"), text)

                // `main`'s restore of the same record (ruling A's copy) leaves five occurrences, none at the second moved slot
                // (whatever its title).
                let main = restore(exceptions, slots: moved, zone: zone, onMain: true)
                XCTAssertEqual(main.left.count, 5, label)
                XCTAssertFalse(main.left.contains { $0.hasSuffix("@\(moved[1].timeIntervalSinceReferenceDate)") }, "\(label): \(main.left)")
            }
        }
    }

    /// #560 fix round 1 (verify r1 row 1): the second occurrence edited to start an hour before the first, then the
    /// whole series moved one period later, read through the series object (no stand-in). The edited occurrence
    /// moves with the series and still starts before the moved first slot; its stale `/RID=` names that slot, where
    /// the plain first occurrence is kept. The round's head kept such a record on `main`'s path by its start time
    /// alone, and lost the occurrence with the two false counts; now only a record read through a stand-in is told
    /// apart, so this one restores from the rules alone. Not measured on a device.
    // spec-example: undo-history-discard / #560 edited occurrence moved before the first slot
    func testAnEditedOccurrenceMovedBeforeTheFirstSlotIsRestoredFromTheRulesAloneThroughTheSeriesObject() throws {
        for zone in zones {
            for stepDays in [1, 7] {
                let label = "\(zone.identifier), step \(stepDays) d"
                let (store, occurrences, original, moved) = movedByPeriods(stepDays: stepDays, edited: 1, in: zone)
                occurrences[1].start = moved[0].addingTimeInterval(-3600)
                occurrences[1].occurrenceDate = occurrences[1].start
                let exceptions = try XCTUnwrap(SeriesExceptionsUndo.capture(of: occurrences[0], in: store, now: original[0].addingTimeInterval(-30 * day)), label)
                XCTAssertEqual(exceptions.detached.map(\.slot), [moved[0]], label)
                XCTAssertLessThan(try XCTUnwrap(exceptions.detached.first).snapshot.startDate, moved[0], label)

                let rule = EKRecurrenceRule(recurrenceWith: stepDays == 1 ? .daily : .weekly, interval: 1, end: EKRecurrenceEnd(occurrenceCount: 6))
                let recorded = UndoSnapshotFixtures.event(title: "Standup", startDate: moved[0], recurrence: rule, timeZone: zone)
                    .withExceptions(exceptions).withSeriesIdentity(.init(eventIdentifier: "S", externalIdentifier: "X-S"))
                let after = FakeSeriesExceptionsStore()
                after.zone = zone
                after.seriesSlots = moved
                let (text, outcome) = try SeriesExceptionsUndo.undoDeleteEvent(recorded, calendar: recorded.calendarIdentifier, in: after)

                XCTAssertEqual(outcome, .seriesWithExceptions(.init(stayedDeleted: 0, oneOffs: 0, notApplied: true)), label)
                XCTAssertEqual(after.starts(of: "E1"), moved, label)
                XCTAssertFalse(text.contains("stayed deleted"), text)
            }
        }
    }

    /// #560 fix round 2: a record read through a stand-in (#326) whose claiming edited occurrence starts before the
    /// series' start keeps `main`'s path: the second slot removed and counted as deleted on its own, the first occurrence
    /// kept from the rule, five occurrences left. Whether a delete through a stand-in removes occurrences before the
    /// stand-in is not measured (#662). (The edited second occurrence starts an hour before the moved first slot.)
    // spec-example: undo-history-discard / #560 an edit before the start read through a stand-in keeps main's path
    func testTheSameRecordReadThroughAStandInKeepsMainsPath() throws {
        for zone in zones {
            let first = date(2027, 3, 1, 6, in: zone)
            let slots = (0..<6).map { first.addingTimeInterval(Double($0) * day) }
            let (store, occurrences, moved) = movedSeries(slots: slots, edited: 1, move: day)
            occurrences[1].start = moved[0].addingTimeInterval(-3600)
            occurrences[1].occurrenceDate = occurrences[1].start
            let exceptions = try XCTUnwrap(SeriesExceptionsUndo.capture(of: occurrences[0], in: store, now: slots[0].addingTimeInterval(-30 * day),
                                                                        readThroughStandIn: true), zone.identifier)
            XCTAssertTrue(exceptions.readThroughStandIn)
            let rule = EKRecurrenceRule(recurrenceWith: .daily, interval: 1, end: EKRecurrenceEnd(occurrenceCount: 6))
            let recorded = UndoSnapshotFixtures.event(title: "Standup", startDate: moved[0], recurrence: rule, timeZone: zone)
                .withExceptions(exceptions).withSeriesIdentity(.init(eventIdentifier: "S", externalIdentifier: "X-S"))
            let after = FakeSeriesExceptionsStore()
            after.zone = zone
            after.seriesSlots = moved
            let (_, outcome) = try SeriesExceptionsUndo.undoDeleteEvent(recorded, calendar: recorded.calendarIdentifier, in: after)
            XCTAssertEqual(outcome, .seriesWithExceptions(.init(stayedDeleted: 1, oneOffs: 0, firstOccurrenceKeptFromRule: true)), zone.identifier)
            XCTAssertEqual(after.starts(of: "E1"), moved.enumerated().filter { $0.offset != 1 }.map(\.element), "main's path, \(zone.identifier)")
        }
    }

    /// #560 fix round 2 (verify r2 row 1): the first occurrence deleted on its own and the third retitled, then the
    /// whole series moved one period later, deleted through the stand-in (the moved second occurrence, plain). The third
    /// occurrence's stale `/RID=` names the stand-in's slot, where the plain stand-in is kept; the edited occurrence
    /// starts after it and nothing is before it, so the unmeasured question of #662 does not arise. The undo restores the
    /// rule's slots from the stand-in on; `main`'s path loses the third occurrence's slot.
    // spec-example: undo-history-discard / #560 later move read through a stand-in
    func testALaterMoveReadThroughAStandInIsRestoredFromTheRulesAlone() throws {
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
                let recorded = UndoSnapshotFixtures.event(title: "Standup", startDate: moved[1], recurrence: rule, timeZone: zone)
                    .withExceptions(exceptions).withSeriesIdentity(.init(eventIdentifier: "S", externalIdentifier: "X-S"))
                let ruleSlots = Array(moved.dropFirst())
                let after = FakeSeriesExceptionsStore()
                after.zone = zone
                after.seriesSlots = ruleSlots
                let (text, outcome) = try SeriesExceptionsUndo.undoDeleteEvent(recorded, calendar: recorded.calendarIdentifier, in: after)

                var expected = SeriesExceptionsRestorer.Outcome(stayedDeleted: 0, oneOffs: 0, notApplied: true)
                expected.recreatedFromStandIn = true
                XCTAssertEqual(outcome, .seriesWithExceptions(expected), label)
                // #560 fix round 4: the first occurrence was deleted on its own and lies before the stand-in; the answer
                // says such occurrences stay deleted.
                XCTAssertTrue(text.contains("those before the first remaining occurrence stay deleted"), text)
                XCTAssertEqual(after.starts(of: "E1"), ruleSlots, "every slot the rule gives from the stand-in on, \(label)")
                XCTAssertFalse(text.contains("stayed deleted"), text)
                let main = restore(exceptions, slots: ruleSlots, zone: zone, onMain: true)
                XCTAssertFalse(main.left.contains { $0.hasSuffix("@\(moved[2].timeIntervalSinceReferenceDate)") }, "main loses the third's slot, \(label): \(main.left)")
            }
        }
    }

    /// #560 fix rounds 3-4 (verify r3 row 1, r4 row 1): a series with a rule that ends by count, alone or beside an open
    /// rule, read through a stand-in. The stand-in's snapshot keeps the rule's count (`RecurrenceRuleSnapshot`) and the
    /// recreated series starts at the stand-in, so the rule gives as many slots past the series' end as occurrences precede
    /// the stand-in (one here); the recreated series generates its slots from that count. From the rules alone that extra
    /// occurrence would stay; in this shape the earlier path removes it as surplus (as on #335's device record) but loses the
    /// edited occurrence. Neither is right; the narrower path is kept: such a record keeps `main`'s path (#662).
    /// Through the series object there is no extra slot: the recreated series starts at the series' original first slot,
    /// so the count gives exactly the series' slots (the other store-level tests).
    // spec-example: undo-history-discard / #560 a count read through a stand-in keeps main's path
    func testACountReadThroughAStandInKeepsMainsPath() throws {
        for zone in zones {
            for stepDays in [1, 7] {
                let label = "\(zone.identifier), step \(stepDays) d"
                for mixed in [false, true] {
                    let label = "\(label)\(mixed ? ", a count rule beside an open rule" : "")"
                    let (store, occurrences, _, moved) = movedByPeriods(stepDays: stepDays, edited: 2, in: zone)
                    let ruleFromStandIn = Array(localSlots(stepDays: stepDays, count: 8, in: zone)[2..<8])   // 6 slots from the stand-in
                    XCTAssertEqual(Array(ruleFromStandIn.prefix(5)), Array(moved.dropFirst()), label)
                    // #560 fix round 4: with an open rule beside the count the series reads as open; the count rule still
                    // gives the recreated series its slot past the end (one occurrence precedes the stand-in here; the open rule's slots are not modelled).
                    store.seriesEnd = mixed ? .open : .endsBy(ruleFromStandIn[5])
                    store.anyRuleEndsByCountOverride = mixed ? true : nil
                    store.drop(occurrences[0])
                    let exceptions = try XCTUnwrap(SeriesExceptionsUndo.capture(of: occurrences[1], in: store, now: moved[0].addingTimeInterval(-30 * day),
                                                                                readThroughStandIn: true), label)
                    XCTAssertTrue(exceptions.anyRuleEndsByCount, label)
                    XCTAssertFalse(exceptions.claimsFirstSlotTwice(seriesStart: moved[1]), label)

                    let rule = EKRecurrenceRule(recurrenceWith: stepDays == 1 ? .daily : .weekly, interval: 1, end: EKRecurrenceEnd(occurrenceCount: 6))
                    let recorded = UndoSnapshotFixtures.event(title: "Standup", startDate: moved[1], recurrence: rule, timeZone: zone)
                        .withExceptions(exceptions).withSeriesIdentity(.init(eventIdentifier: "S", externalIdentifier: "X-S"))
                    let after = FakeSeriesExceptionsStore()
                    after.zone = zone
                    after.seriesSlots = ruleFromStandIn
                    let (_, outcome) = try SeriesExceptionsUndo.undoDeleteEvent(recorded, calendar: recorded.calendarIdentifier, in: after)
                    // `main`'s path: the edited third occurrence's slot and the extra slot removed, both counted as deleted on
                    // their own (false), the anchor kept from the rule; no occurrence past the series' end.
                    XCTAssertEqual(outcome, .seriesWithExceptions(.init(stayedDeleted: 2, oneOffs: 0, firstOccurrenceKeptFromRule: true)), label)
                    XCTAssertEqual(after.starts(of: "E1"), [moved[1], moved[3], moved[4], moved[5]], label)
                }
            }
        }
    }

    /// #560 (verify r1 row 9): a record of this shape that also holds other exceptions. The second and third occurrences
    /// retitled and the fifth deleted on its own, then the whole series moved one day later. The rules alone bring every
    /// slot back: the fifth comes back, the third without its edit. `main` kept the fifth deleted and wrote the third as
    /// a one-off, but lost the second. That is the trade-off of restoring from the rules alone, and the answer says it.
    // spec-example: undo-history-discard / #560 record with other exceptions
    func testARecordWithOtherExceptionsComesBackFromTheRulesAloneWithoutThem() throws {
        for zone in zones {
            let first = date(2027, 3, 1, 6, in: zone)
            let slots = (0..<6).map { first.addingTimeInterval(Double($0) * day) }
            let (store, occurrences, moved) = movedSeries(slots: slots, edited: 1, move: day)
            occurrences[2].id = "S" + zonedRID(slots[2])
            occurrences[2].external = "X-S" + zonedRID(slots[2])
            occurrences[2].detached = true
            occurrences[2].title = "Third"
            store.drop(occurrences[4])
            let exceptions = try XCTUnwrap(SeriesExceptionsUndo.capture(of: occurrences[0], in: store, now: slots[0].addingTimeInterval(-30 * day)), zone.identifier)
            XCTAssertEqual(exceptions.detached.count, 2, zone.identifier)
            let rule = EKRecurrenceRule(recurrenceWith: .daily, interval: 1, end: EKRecurrenceEnd(occurrenceCount: 6))
            let recorded = UndoSnapshotFixtures.event(title: "Standup", startDate: moved[0], recurrence: rule, timeZone: zone)
                .withExceptions(exceptions).withSeriesIdentity(.init(eventIdentifier: "S", externalIdentifier: "X-S"))
            let after = FakeSeriesExceptionsStore()
            after.zone = zone
            after.seriesSlots = moved
            let (text, outcome) = try SeriesExceptionsUndo.undoDeleteEvent(recorded, calendar: recorded.calendarIdentifier, in: after)
            XCTAssertEqual(outcome, .seriesWithExceptions(.init(stayedDeleted: 0, oneOffs: 0, notApplied: true)), zone.identifier)
            XCTAssertEqual(after.starts(of: "E1"), moved, "every slot back, the deleted fifth too, \(zone.identifier)")
            XCTAssertTrue(text.contains("an occurrence deleted on its own earlier comes back, one edited on its own comes back without its edit"), text)
            let main = restore(exceptions, slots: moved, zone: zone, onMain: true)
            // Before the delete: the first, the second (edited), the third (edited), the fourth, the sixth. `main` leaves four:
            // nothing at the second's slot (lost), the third as a one-off, the fifth still deleted.
            let at = { (title: String, slot: Date) in "\(title)@\(slot.timeIntervalSinceReferenceDate)" }
            XCTAssertEqual(Set(main.left), [at("Standup", moved[0]), at("Third", moved[2]), at("Standup", moved[3]), at("Standup", moved[5])],
                           zone.identifier)
            // Production: every slot the rule gives, all plain, the fifth back, the third without its edit.
            XCTAssertEqual(after.events.filter { $0.id == "E1" }.map(\.title), Array(repeating: "Standup", count: 6), zone.identifier)
        }
    }

    // MARK: - the zoned production path is main's (F8)

    /// A zoned series' stale `/RID=` after a whole-series move by 24 hours minus the host's offset, by
    /// minus the offset, by three hours, and by none, on a daily and a weekly series, the edit at the
    /// second, third or fifth occurrence: the production capture records what `main`'s capture recorded
    /// (one reading each), and the store-level restore removes, creates and answers what `main`'s did, in every
    /// cell but one. #560: the cell at UTC, daily, moved 24 hours, second occurrence edited (the stale `/RID=` is
    /// the moved series' first slot, also kept as plain) is carved out by its coordinates: there `main` loses the
    /// second slot and production restores from the rules alone with every slot.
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

                        let (answer, log, left) = restore(current, slots: moved, zone: zone, onMain: false)
                        let main = restore(onMain, slots: moved, zone: zone, onMain: true)
                        cases += 1
                        // #560 (PR #558 round 2: H3, H28, H44): a move by one whole period puts the stale `/RID=` on
                        // the series' first slot, its anchor. `main` applies the record there, writes no one-off and
                        // removes the edited occurrence's true slot; production restores from the rules alone.
                        let is560Cell = zone == utc && move == day && step == day && edited == 1
                        if is560Cell {
                            divergedFor560 += 1
                            XCTAssertEqual(main.answer, "Outcome(stayedDeleted: 1, oneOffs: 0, firstOccurrenceKeptFromRule: true, notApplied: false, recreatedFromStandIn: false)", label)
                            XCTAssertEqual(main.left.count, 5, "main loses the second slot, \(label)")
                            XCTAssertEqual(answer, "Outcome(stayedDeleted: 0, oneOffs: 0, firstOccurrenceKeptFromRule: false, notApplied: true, recreatedFromStandIn: false)", label)
                            XCTAssertEqual(left, moved.map { "Standup@\($0.timeIntervalSinceReferenceDate)" }, "every slot is back, \(label)")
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
        print("ZONED cases \(cases) applied \(applied) notApplied \(notApplied) diverged from main (#560) \(divergedFor560)")
    }

    /// The store-level restore of `exceptions` on a store whose recreated series ("R") generates `slots`.
    private func restore(_ exceptions: SeriesExceptions, slots: [Date], zone: TimeZone, onMain: Bool) -> (answer: String, log: [String], left: [String]) {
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
                                 : try SeriesExceptionsUndo.restore(exceptions, of: restored, in: store)
            answer = "\(outcome)"
        } catch {
            answer = "threw \(error)"
        }
        return (answer, store.log, store.events.map { "\($0.title)@\($0.start.timeIntervalSinceReferenceDate)" })
    }
}
