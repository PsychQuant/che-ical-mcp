import EventKit
import XCTest
@testable import CheICalMCP

/// #560 (strategy W): `CollisionYield.decide`, the pure decision made from a whole-series delete's record
/// before the undo writes anything, and again by the delete's advance note. A weekly series of six at 10:00 local time
/// in each zone; the record's colliding edited occurrence C is recorded at the series' first slot.
final class CollisionYieldTests: XCTestCase {
    private let zones = [TimeZone(identifier: "Asia/Taipei")!, TimeZone(identifier: "America/Los_Angeles")!, TimeZone(identifier: "UTC")!]

    /// Weekly 10:00 local slots in `zone` from 2027-03-01, by calendar day (across an offset change the wall time holds).
    private func weekly(_ count: Int, in zone: TimeZone) -> [Date] {
        let first = Calendar.gregorian(in: zone).date(from: DateComponents(year: 2027, month: 3, day: 1, hour: 10))!
        return (0..<count).map { Calendar.gregorian(in: zone).date(byAdding: .day, value: 7 * $0, to: first)! }
    }

    private func edited(_ title: String, recordedAt slot: Date, startingAt start: Date) -> DetachedOccurrence {
        DetachedOccurrence(slot: slot, snapshot: UndoSnapshotFixtures.event(title: title, startDate: start))
    }

    private func window(_ slots: [Date]) -> DateInterval {
        DateInterval(start: slots[0].addingTimeInterval(-86_400), end: slots[slots.count - 1].addingTimeInterval(86_400))
    }

    private func rules(_ rule: EKRecurrenceRule = EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, end: EKRecurrenceEnd(occurrenceCount: 6)),
                       start: Date, zone: TimeZone) -> [RecurrenceRuleSnapshot] {
        UndoSnapshotFixtures.event(title: "Standup", startDate: start, recurrence: rule, timeZone: zone).recurrenceRules ?? []
    }

    /// Strategy W: C is written back whenever at least one slot the rule gives inside the windows is not accounted for by
    /// the record (C's own slot is one of them); which one does not matter, so several are fine. Shapes X (C's slot the
    /// second, C moved by its edit onto the third, the third deleted on its own) and Y (C's slot the third, the second
    /// deleted on its own) have the same record and are written back alike; so is one slot missing.
    // spec-example: undo-history-discard / #560 several unaccounted slots are written back
    func testSeveralUnaccountedSlotsAreWrittenBack() {
        for zone in zones {
            let s = weekly(6, in: zone)
            let r = rules(start: s[0], zone: zone)
            let one = SeriesExceptions(window: window(s), keptSlots: [s[0], s[2], s[3], s[4], s[5]],
                                       detached: [edited("C", recordedAt: s[0], startingAt: s[1])])
            XCTAssertEqual(CollisionYield.decide(one, seriesStart: s[0], rules: r, zone: zone), .writeBack, zone.identifier)
            let xy = SeriesExceptions(window: window(s), keptSlots: [s[0], s[3], s[4], s[5]],
                                      detached: [edited("C", recordedAt: s[0], startingAt: s[2])])
            XCTAssertEqual(CollisionYield.unaccountedSlots(xy, seriesStart: s[0], slots: s), [s[1], s[2]], zone.identifier)
            XCTAssertEqual(CollisionYield.decide(xy, seriesStart: s[0], rules: r, zone: zone), .writeBack, zone.identifier)
        }
    }

    /// (c): C moved off its slot by its own edit (an hour later), with one or two slots unaccounted for: written back.
    func testAnEditOffItsSlotIsWrittenBack() {
        for zone in zones {
            let s = weekly(6, in: zone)
            for kept in [[s[0], s[2], s[3], s[4], s[5]], [s[0], s[2], s[4], s[5]]] {
                let exceptions = SeriesExceptions(window: window(s), keptSlots: kept,
                                                  detached: [edited("C", recordedAt: s[0], startingAt: s[1].addingTimeInterval(3600))])
                XCTAssertEqual(CollisionYield.decide(exceptions, seriesStart: s[0], rules: rules(start: s[0], zone: zone), zone: zone),
                               .writeBack, zone.identifier)
            }
        }
    }

    /// No slot unaccounted for: C's own slot cannot be among them (every slot is kept, or held by another edited record),
    /// so the record cannot be restored as it stands; refused. (The store half is the handler test with the same marker.)
    // spec-example: undo-history-discard / #560 no unaccounted slot is refused
    func testNoUnaccountedSlotRefuses() {
        for zone in zones {
            let s = weekly(6, in: zone)
            let r = rules(start: s[0], zone: zone)
            let allKept = SeriesExceptions(window: window(s), keptSlots: s, detached: [edited("C", recordedAt: s[0], startingAt: s[1])])
            XCTAssertEqual(CollisionYield.decide(allKept, seriesStart: s[0], rules: r, zone: zone), .refuse(.noUnaccountedSlot), zone.identifier)
            let heldByD = SeriesExceptions(window: window(s), keptSlots: [s[0], s[2], s[3], s[4], s[5]],
                                           detached: [edited("C", recordedAt: s[0], startingAt: s[1]), edited("D", recordedAt: s[1], startingAt: s[1].addingTimeInterval(1800))])
            XCTAssertEqual(CollisionYield.unaccountedSlots(heldByD, seriesStart: s[0], slots: s), [], zone.identifier)
            XCTAssertEqual(CollisionYield.decide(heldByD, seriesStart: s[0], rules: r, zone: zone), .refuse(.noUnaccountedSlot), zone.identifier)
        }
    }

    /// Another edited record's recorded slot is accounted for (`main` writes that record as a one-off and removes its slot
    /// as its own); where that record starts does not matter. D moved onto C's start, the stale chain (D recorded at the
    /// second and starting at the third), and D elsewhere: each leaves a slot unaccounted for, written back.
    // spec-example: undo-history-discard / #560 another edited occurrence's slot is not unaccounted
    func testAnotherEditedOccurrencesRecordedSlotIsAccountedFor() {
        for zone in zones {
            let s = weekly(6, in: zone)
            let r = rules(start: s[0], zone: zone)
            let movedOntoC = SeriesExceptions(window: window(s), keptSlots: [s[0], s[3], s[4], s[5]],
                                              detached: [edited("C", recordedAt: s[0], startingAt: s[1]), edited("D", recordedAt: s[2], startingAt: s[1])])
            XCTAssertEqual(CollisionYield.unaccountedSlots(movedOntoC, seriesStart: s[0], slots: s), [s[1]], zone.identifier)
            XCTAssertEqual(CollisionYield.decide(movedOntoC, seriesStart: s[0], rules: r, zone: zone), .writeBack, zone.identifier)
            let staleChain = SeriesExceptions(window: window(s), keptSlots: [s[0], s[3], s[4], s[5]],
                                              detached: [edited("C", recordedAt: s[0], startingAt: s[1]), edited("D", recordedAt: s[1], startingAt: s[2])])
            XCTAssertEqual(CollisionYield.unaccountedSlots(staleChain, seriesStart: s[0], slots: s), [s[2]], zone.identifier)
            XCTAssertEqual(CollisionYield.decide(staleChain, seriesStart: s[0], rules: r, zone: zone), .writeBack, zone.identifier)
            let elsewhere = SeriesExceptions(window: window(s), keptSlots: [s[0], s[2], s[4], s[5]],
                                             detached: [edited("C", recordedAt: s[0], startingAt: s[1]), edited("B", recordedAt: s[3], startingAt: s[3])])
            XCTAssertEqual(CollisionYield.decide(elsewhere, seriesStart: s[0], rules: r, zone: zone), .writeBack, zone.identifier)
        }
    }

    /// Verify r6 row 4: the order. The stand-in refusals and the record the decision cannot read (two edited records at the
    /// first slot) come before `main`'s path for a recorded slot off the rule: a refusal writes nothing, where `main`'s
    /// restore from the rules alone would add occurrences past the series' end (a count through a stand-in) or lose an
    /// edit it cannot place.
    // spec-example: undo-history-discard / #560 the refusals come before main's path
    func testTheRefusalsComeBeforeMainsPath() {
        for zone in zones {
            let s = weekly(6, in: zone)
            let r = rules(start: s[0], zone: zone)
            let offRule = edited("D", recordedAt: s[2].addingTimeInterval(1800), startingAt: s[2].addingTimeInterval(3600))
            var count = SeriesExceptions(window: window(s), keptSlots: [s[0], s[3], s[4], s[5]], detached: [edited("C", recordedAt: s[0], startingAt: s[1]), offRule])
            XCTAssertEqual(CollisionYield.decide(count, seriesStart: s[0], rules: r, zone: zone), .none, "off the rule through the series object")
            count.readThroughStandIn = true
            count.anyRuleEndsByCount = true
            XCTAssertEqual(CollisionYield.decide(count, seriesStart: s[0], rules: r, zone: zone), .refuse(.countRuleThroughStandIn), zone.identifier)
            var before = SeriesExceptions(window: window(s), keptSlots: [s[0], s[3], s[4], s[5]],
                                          detached: [edited("C", recordedAt: s[0], startingAt: s[0].addingTimeInterval(-3600)), offRule])
            before.readThroughStandIn = true
            XCTAssertEqual(CollisionYield.decide(before, seriesStart: s[0], rules: r, zone: zone), .refuse(.editBeforeStandIn), zone.identifier)
            let two = SeriesExceptions(window: window(s), keptSlots: [s[0], s[3], s[4], s[5]],
                                       detached: [edited("C", recordedAt: s[0], startingAt: s[1]), edited("E", recordedAt: s[0], startingAt: s[2]), offRule])
            XCTAssertEqual(CollisionYield.decide(two, seriesStart: s[0], rules: r, zone: zone), .refuse(.twoRecordsAtFirstSlot), zone.identifier)
        }
    }

    /// No collision (an edit of the first occurrence itself, or a later plain slot claimed twice, #659), or a recorded slot
    /// the rule does not give (`main` then applies none of the exceptions): `.none`, the undo is `main`'s.
    func testNoCollisionOrARecordedSlotOutsideTheRuleIsMains() {
        for zone in zones {
            let s = weekly(6, in: zone)
            let r = rules(start: s[0], zone: zone)
            let firstEdited = SeriesExceptions(window: window(s), keptSlots: Array(s[1...]), detached: [edited("First", recordedAt: s[0], startingAt: s[0])])
            XCTAssertEqual(CollisionYield.decide(firstEdited, seriesStart: s[0], rules: r, zone: zone), .none, zone.identifier)
            let later = SeriesExceptions(window: window(s), keptSlots: [s[0], s[1], s[3], s[4], s[5]], detached: [edited("C", recordedAt: s[1], startingAt: s[2])])
            XCTAssertEqual(CollisionYield.decide(later, seriesStart: s[0], rules: r, zone: zone), .none, zone.identifier)
            let off = s[2].addingTimeInterval(1800)
            let outsideRule = SeriesExceptions(window: window(s), keptSlots: [s[0], off, s[3], s[4], s[5]],
                                               detached: [edited("C", recordedAt: s[0], startingAt: s[1])])
            XCTAssertEqual(CollisionYield.decide(outsideRule, seriesStart: s[0], rules: r, zone: zone), .none, zone.identifier)
        }
    }

    /// `main`'s first check, clause by clause: an edited record recorded at a slot the rule does not give makes the decision
    /// `main`'s path (a kept slot the rule does not give: `testNoCollisionOrARecordedSlotOutsideTheRuleIsMains`).
    // spec-example: undo-history-discard / #560 a recorded slot off the rule takes main's path
    func testEachClauseOfMainsFirstCheckGivesMainsPath() {
        for zone in zones {
            let s = weekly(6, in: zone)
            let r = rules(start: s[0], zone: zone)
            let detachedOff = SeriesExceptions(window: window(s), keptSlots: [s[0], s[3], s[4], s[5]],
                                               detached: [edited("C", recordedAt: s[0], startingAt: s[1]),
                                                          edited("D", recordedAt: s[2].addingTimeInterval(1800), startingAt: s[2].addingTimeInterval(3600))])
            XCTAssertEqual(CollisionYield.decide(detachedOff, seriesStart: s[0], rules: r, zone: zone), .none, "an edited slot off the rule, \(zone.identifier)")
            let tuesday = EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, daysOfTheWeek: [EKRecurrenceDayOfWeek(.tuesday)],
                                           daysOfTheMonth: nil, monthsOfTheYear: nil, weeksOfTheYear: nil, daysOfTheYear: nil, setPositions: nil,
                                           end: EKRecurrenceEnd(occurrenceCount: 6))
            let one = SeriesExceptions(window: window(s), keptSlots: [s[0], s[2], s[3], s[4], s[5]], detached: [edited("C", recordedAt: s[0], startingAt: s[1])])
            // A start the rule does not give is a rule the expansion does not follow (`DeletedOccurrenceCheck.expansion` takes
            // the first start as its first slot or answers not followed), so the series start needs no clause of its own.
            XCTAssertEqual(CollisionYield.decide(one, seriesStart: s[0], rules: rules(tuesday, start: s[0], zone: zone), zone: zone),
                           .refuse(.ruleNotFollowed), "a start the rule does not give, \(zone.identifier)")
        }
    }

    /// Read through a stand-in, an edit less than a second before a series start that is not on a whole second counts as at
    /// the start (`UndoPostState.sameInstant`), so it is not refused as an edit before the stand-in.
    func testAnEditWithinASecondBeforeTheStartIsNotBeforeIt() {
        for zone in zones {
            let s = weekly(6, in: zone)
            let start = s[0].addingTimeInterval(0.5)
            var within = SeriesExceptions(window: window(s), keptSlots: [s[0], s[2], s[3], s[4], s[5]], detached: [edited("C", recordedAt: s[0], startingAt: s[0])])
            within.readThroughStandIn = true
            XCTAssertLessThan(within.detached[0].snapshot.startDate, start)
            // Not refused as an edit before the stand-in; C does not start at the unaccounted slot (verify r7 row 2).
            XCTAssertEqual(CollisionYield.decide(within, seriesStart: start, rules: rules(start: s[0], zone: zone), zone: zone),
                           .refuse(.standInEditOffMissingSlot), zone.identifier)
            // Starting within a second of the unaccounted slot counts as starting at it: a series start half a second past
            // a whole second gives slots half a second past, while an event's start is a whole second.
            let half = s.map { $0.addingTimeInterval(0.5) }
            var atSecond = SeriesExceptions(window: window(half), keptSlots: [half[0], half[2], half[3], half[4], half[5]],
                                            detached: [edited("C", recordedAt: half[0], startingAt: s[1])])
            atSecond.readThroughStandIn = true
            XCTAssertEqual(atSecond.detached[0].snapshot.startDate, s[1])
            XCTAssertEqual(CollisionYield.decide(atSecond, seriesStart: half[0], rules: rules(start: s[0], zone: zone), zone: zone),
                           .writeBack, zone.identifier)
        }
    }

    /// A record over two windows: the rule's slots in the gap between them are not unaccounted for (nothing there was
    /// recorded).
    func testSlotsBetweenTheWindowsAreNotUnaccounted() {
        for zone in zones {
            let s = weekly(6, in: zone)
            let first = DateInterval(start: s[0].addingTimeInterval(-86_400), end: s[1].addingTimeInterval(86_400))
            let second = DateInterval(start: s[4].addingTimeInterval(-86_400), end: s[5].addingTimeInterval(86_400))
            let exceptions = SeriesExceptions(window: first, keptSlots: [s[0], s[4], s[5]],
                                              detached: [edited("C", recordedAt: s[0], startingAt: s[1].addingTimeInterval(3600))], extraWindows: [second])
            XCTAssertEqual(CollisionYield.decide(exceptions, seriesStart: s[0], rules: rules(start: s[0], zone: zone), zone: zone),
                           .writeBack, zone.identifier)
            // Every slot inside the windows accounted for: the slots in the gap are not unaccounted (nothing there was
            // recorded), so no slot is left and the record is refused.
            let gapOnly = SeriesExceptions(window: first, keptSlots: [s[0], s[1], s[4], s[5]],
                                           detached: [edited("C", recordedAt: s[0], startingAt: s[1].addingTimeInterval(3600))], extraWindows: [second])
            XCTAssertEqual(CollisionYield.unaccountedSlots(gapOnly, seriesStart: s[0], slots: s), [], zone.identifier)
            XCTAssertEqual(CollisionYield.decide(gapOnly, seriesStart: s[0], rules: rules(start: s[0], zone: zone), zone: zone),
                           .refuse(.noUnaccountedSlot), zone.identifier)
        }
    }

    /// Verify r7 row 2: C starting outside the windows, past their end or in the gap between a count rule's two windows,
    /// refuses: the slot C left may be outside them too. Its start at a window's start or inside is not refused.
    // spec-example: undo-history-discard / #560 an edited occurrence that starts outside the windows refuses
    func testAnEditedStartOutsideTheWindowsRefuses() {
        for zone in zones {
            let s = weekly(6, in: zone)
            let r = rules(start: s[0], zone: zone)
            let past = SeriesExceptions(window: window(s), keptSlots: [s[0], s[2], s[3], s[4], s[5]],
                                        detached: [edited("C", recordedAt: s[0], startingAt: window(s).end.addingTimeInterval(3600))])
            XCTAssertEqual(CollisionYield.decide(past, seriesStart: s[0], rules: r, zone: zone), .refuse(.editedStartOutsideWindows), zone.identifier)
            let first = DateInterval(start: s[0].addingTimeInterval(-86_400), end: s[1].addingTimeInterval(86_400))
            let second = DateInterval(start: s[4].addingTimeInterval(-86_400), end: s[5].addingTimeInterval(86_400))
            let inGap = SeriesExceptions(window: first, keptSlots: [s[0], s[4], s[5]],
                                         detached: [edited("C", recordedAt: s[0], startingAt: s[2])], extraWindows: [second])
            XCTAssertEqual(CollisionYield.decide(inGap, seriesStart: s[0], rules: r, zone: zone), .refuse(.editedStartOutsideWindows), zone.identifier)
            let inSecond = SeriesExceptions(window: first, keptSlots: [s[0], s[4], s[5]],
                                            detached: [edited("C", recordedAt: s[0], startingAt: second.start)], extraWindows: [second])
            XCTAssertEqual(CollisionYield.decide(inSecond, seriesStart: s[0], rules: r, zone: zone), .writeBack, zone.identifier)
        }
    }

    /// Two edited records at the first slot, no rule, two rules, or a rule the expansion does not follow (an nth weekday):
    /// the record cannot be restored as it stands, so the undo refuses.
    func testWhatTheRecordCannotDecideRefuses() throws {
        for zone in zones {
            let s = weekly(6, in: zone)
            let r = rules(start: s[0], zone: zone)
            let two = SeriesExceptions(window: window(s), keptSlots: [s[0], s[3], s[4], s[5]],
                                       detached: [edited("C", recordedAt: s[0], startingAt: s[1]), edited("D", recordedAt: s[0], startingAt: s[2])])
            XCTAssertEqual(CollisionYield.decide(two, seriesStart: s[0], rules: r, zone: zone), .refuse(.twoRecordsAtFirstSlot), zone.identifier)
            let one = SeriesExceptions(window: window(s), keptSlots: [s[0], s[2], s[3], s[4], s[5]], detached: [edited("C", recordedAt: s[0], startingAt: s[1])])
            XCTAssertEqual(CollisionYield.decide(one, seriesStart: s[0], rules: [], zone: zone), .refuse(.ruleNotFollowed), zone.identifier)
            XCTAssertEqual(CollisionYield.decide(one, seriesStart: s[0], rules: r + r, zone: zone), .refuse(.ruleNotFollowed), zone.identifier)
            let nth = EKRecurrenceRule(recurrenceWith: .monthly, interval: 1, daysOfTheWeek: [EKRecurrenceDayOfWeek(.monday, weekNumber: 1)],
                                       daysOfTheMonth: nil, monthsOfTheYear: nil, weeksOfTheYear: nil, daysOfTheYear: nil, setPositions: nil,
                                       end: EKRecurrenceEnd(occurrenceCount: 6))
            XCTAssertEqual(CollisionYield.decide(one, seriesStart: s[0], rules: rules(nth, start: s[0], zone: zone), zone: zone),
                           .refuse(.ruleNotFollowed), zone.identifier)
            // A weekly rule with its weekday listed is followed (`days_of_week` without a week number).
            let monday = EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, daysOfTheWeek: [EKRecurrenceDayOfWeek(.monday)],
                                          daysOfTheMonth: nil, monthsOfTheYear: nil, weeksOfTheYear: nil, daysOfTheYear: nil, setPositions: nil,
                                          end: EKRecurrenceEnd(occurrenceCount: 6))
            XCTAssertEqual(CollisionYield.decide(one, seriesStart: s[0], rules: rules(monday, start: s[0], zone: zone), zone: zone),
                           .writeBack, zone.identifier)
        }
    }

    /// Read through a stand-in (#326): a rule ending by count refuses before anything else; an edit that starts before the
    /// series' start (by a second or more; an event's start is whole seconds, so a second before is the nearest case)
    /// refuses. Through the series object neither does.
    // spec-example: undo-history-discard / #560 an edit before the start read through a stand-in refuses
    func testAStandInRefusesACountRuleAndAnEditBeforeTheStart() {
        for zone in zones {
            let s = weekly(6, in: zone)
            let r = rules(start: s[0], zone: zone)
            var count = SeriesExceptions(window: window(s), keptSlots: [s[0], s[2], s[3], s[4], s[5]], detached: [edited("C", recordedAt: s[0], startingAt: s[1])])
            count.anyRuleEndsByCount = true
            XCTAssertEqual(CollisionYield.decide(count, seriesStart: s[0], rules: r, zone: zone), .writeBack, "through the series object")
            count.readThroughStandIn = true
            XCTAssertEqual(CollisionYield.decide(count, seriesStart: s[0], rules: r, zone: zone), .refuse(.countRuleThroughStandIn), zone.identifier)
            // Verify r7 row 2: at and after the start, C does not start at the unaccounted slot (the second), so through a
            // stand-in the premise is not shown and the record is refused; starting at the second, it is written back.
            for (offset, decision) in [(-3600.0, CollisionYield.Decision.refuse(.editBeforeStandIn)), (-1.0, .refuse(.editBeforeStandIn)),
                                       (0.0, .refuse(.standInEditOffMissingSlot)), (1.0, .refuse(.standInEditOffMissingSlot)),
                                       (s[1].timeIntervalSince(s[0]), .writeBack),
                                       (s[1].timeIntervalSince(s[0]) + 3600, .refuse(.standInEditOffMissingSlot))] {
                var before = SeriesExceptions(window: window(s), keptSlots: [s[0], s[2], s[3], s[4], s[5]],
                                              detached: [edited("C", recordedAt: s[0], startingAt: s[0].addingTimeInterval(offset))])
                // Through the series object every start is written back (the second slot is unaccounted for).
                XCTAssertEqual(CollisionYield.decide(before, seriesStart: s[0], rules: r, zone: zone), .writeBack, "series object, \(offset)")
                before.readThroughStandIn = true
                XCTAssertEqual(CollisionYield.decide(before, seriesStart: s[0], rules: r, zone: zone), decision, "\(zone.identifier), \(offset)")
            }
            // Verify r8 row 4: half a second after the unaccounted slot. An event's start is a whole second, so the slots
            // are taken half a second before a whole second and C starts on the whole second, half a second after its slot.
            let early = s.map { $0.addingTimeInterval(-0.5) }
            var halfAfter = SeriesExceptions(window: window(early), keptSlots: [early[0], early[2], early[3], early[4], early[5]],
                                             detached: [edited("C", recordedAt: early[0], startingAt: s[1])])
            halfAfter.readThroughStandIn = true
            XCTAssertEqual(halfAfter.detached[0].snapshot.startDate.timeIntervalSince(early[1]), 0.5, accuracy: 0.001)
            XCTAssertEqual(CollisionYield.decide(halfAfter, seriesStart: early[0], rules: r, zone: zone), .writeBack, "half a second after, \(zone.identifier)")
        }
    }

    /// The rule is expanded in the series' own zone (a timed series) or the host's (an all-day series, or one without a
    /// zone): across Los Angeles' offset change a weekly slot keeps its local time, which an expansion in UTC would miss.
    func testTheRuleIsExpandedInTheSeriesZone() {
        let la = TimeZone(identifier: "America/Los_Angeles")!
        let s = weekly(6, in: la)   // 2027-03-14 starts daylight time: the third slot on is an hour earlier in UTC
        let exceptions = SeriesExceptions(window: window(s), keptSlots: [s[0], s[1], s[2], s[4], s[5]],
                                          detached: [edited("C", recordedAt: s[0], startingAt: s[3])])
        XCTAssertEqual(CollisionYield.decide(exceptions, seriesStart: s[0], rules: rules(start: s[0], zone: la), zone: la), .writeBack)
        XCTAssertEqual(CollisionYield.decide(exceptions, seriesStart: s[0], rules: rules(start: s[0], zone: la), zone: TimeZone(identifier: "UTC")!), .none,
                       "in UTC the kept slots after the change are not the rule's, so main's first check applies")
        XCTAssertEqual(CollisionYield.zone(isAllDay: false, timeZone: la, host: TimeZone(identifier: "Asia/Taipei")!), la)
        XCTAssertEqual(CollisionYield.zone(isAllDay: true, timeZone: la, host: TimeZone(identifier: "Asia/Taipei")!), TimeZone(identifier: "Asia/Taipei")!)
        XCTAssertEqual(CollisionYield.zone(isAllDay: false, timeZone: nil, host: la), la)
    }

    /// Verify r6 row 8 (finding 22): a hostile title is shown through `undoShownTitle` in the trusted refusal: the quote
    /// replaced, hidden characters removed, capped at 120 scalars; in the single and the batch refusal.
    func testAHostileTitleIsShownSafely() {
        let hostile = "Bob's\u{202E} sync" + String(repeating: "x", count: 200)
        for message in [CollisionYield.refusal(.noUnaccountedSlot, title: hostile).message,
                        CollisionYield.batchRefusal(.noUnaccountedSlot, title: hostile, items: 2).message] {
            XCTAssertTrue(message.contains("'" + undoShownTitle(hostile) + "'"), message)
            XCTAssertFalse(message.contains("Bob's"), message)
            XCTAssertFalse(message.contains("\u{202E}"), message)
            XCTAssertFalse(message.contains(String(repeating: "x", count: 130)), message)
        }
    }

    /// The batch refusal: the whole batch, restore_available not applying, discard_id dropping every item.
    func testTheBatchRefusalSaysTheWholeBatchIsRefused() {
        let message = CollisionYield.batchRefusal(.countRuleThroughStandIn, title: "Standup", items: 3).message
        XCTAssertTrue(message.hasPrefix("Cannot undo this batch of 3 items: the undo of the deletion of the recurring event 'Standup' in it is refused: " + CollisionYield.reason(.countRuleThroughStandIn)), message)
        XCTAssertTrue(message.contains("The whole batch is refused, restore_available does not apply to it, and nothing was written; this history entry was kept. Giving up this undo with discard_id drops all 3 items of this entry."), message)
        XCTAssertTrue(message.hasSuffix(" " + SeriesUpdateUndo.wayOn), message)
    }

    /// The refusal text: the reason, no calendar name or identifier, nothing written, the entry kept, the standard way on.
    func testTheRefusalTextNamesTheReasonAndTheWayOn() {
        let all: [CollisionYield.Refusal] = [.noUnaccountedSlot, .twoRecordsAtFirstSlot, .ruleNotFollowed, .editedStartOutsideWindows,
                                             .standInEditOffMissingSlot, .countRuleThroughStandIn, .editBeforeStandIn]
        XCTAssertEqual(Set(all.map { CollisionYield.reason($0) }).count, all.count, "each refusal has its own reason")
        for refusal in all {
            // Verify r7 row 3: the yield's reason (which slot the occurrence had, several slots missing) is retired.
            for retired in ["which slot that occurrence really had", "more than one slot of the series is missing", "the slot not identified"] {
                XCTAssertFalse(CollisionYield.reason(refusal).contains(retired), "\(refusal): \(retired)")
            }
            let message = CollisionYield.refusal(refusal, title: "Standup").message
            XCTAssertTrue(message.hasPrefix("Cannot undo the deletion of the recurring event 'Standup': " + CollisionYield.collisionClause), message)
            XCTAssertTrue(message.contains(CollisionYield.reason(refusal)), message)
            XCTAssertTrue(message.hasSuffix(". Nothing was written, and this history entry was kept. " + SeriesUpdateUndo.wayOn), message)
        }
    }
}

/// #560 (verify r6 row 5): `undo_history` lists a whole-series delete record from the same decision the undo makes: a
/// refused record says the undo will be refused and how to give it up, a written-back one says the occurrence comes back
/// as a one-off with its edit, single and in a batch; a record without a collision is listed as before.
final class CollisionHistoryListingTests: XCTestCase {
    private func weekly(_ count: Int, in zone: TimeZone) -> [Date] {
        let first = Calendar.gregorian(in: zone).date(from: DateComponents(year: 2027, month: 3, day: 1, hour: 10))!
        return (0..<count).map { Calendar.gregorian(in: zone).date(byAdding: .day, value: 7 * $0, to: first)! }
    }

    private func record(kept: [Date], start: Date, slots s: [Date], title: String = "Standup") -> UndoOperation {
        let exceptions = SeriesExceptions(window: DateInterval(start: s[0].addingTimeInterval(-86_400), end: s[5].addingTimeInterval(86_400)), keptSlots: kept,
                                          detached: [DetachedOccurrence(slot: s[0], snapshot: UndoSnapshotFixtures.event(title: "C", startDate: start))])
        return .deleteEvent(id: "S", snapshot: UndoSnapshotFixtures.event(title: title, startDate: s[0],
            recurrence: EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, end: EKRecurrenceEnd(occurrenceCount: 6)), timeZone: TimeZone.current)
            .withExceptions(exceptions))
    }

    // spec-example: undo-history-discard / #560 undo_history says what the undo will do
    func testTheListingFollowsTheDecision() {
        let s = weekly(6, in: TimeZone.current)
        let refused = record(kept: s, start: s[1], slots: s)
        let writtenBack = record(kept: [s[0], s[2], s[3], s[4], s[5]], start: s[1], slots: s)
        XCTAssertEqual(refused.description, "Deleted event: Standup (undo will be refused, writing nothing: " + CollisionYield.reason(.noUnaccountedSlot) + "; discard_id gives this entry up)")
        XCTAssertTrue(writtenBack.description.hasPrefix("Deleted event: Standup (undo recreates the series and its exceptions"), writtenBack.description)
        XCTAssertTrue(writtenBack.description.hasSuffix("; " + UndoOperation.collisionWrittenBackListing + ")"), writtenBack.description)
        let plain = UndoOperation.createEvent(id: "x", title: "X", created: UndoSnapshotFixtures.event(title: "X"))
        XCTAssertEqual(UndoOperation.batch([plain, refused]).description,
                       "Batch (2 operations; undo will be refused, writing nothing, because in one of its series " + CollisionYield.reason(.noUnaccountedSlot) + "; discard_id gives up every item of this entry)")
        XCTAssertTrue(UndoOperation.batch([plain, writtenBack]).description.hasSuffix("; " + UndoOperation.collisionWrittenBackListing + ")"), UndoOperation.batch([plain, writtenBack]).description)
        // Verify r9 row 7: listed as before, the listing `main` gives such a record, not only one without "#560".
        let noCollision = record(kept: [s[1], s[2], s[3], s[4], s[5]], start: s[0], slots: s)
        let window = DateInterval(start: s[0].addingTimeInterval(-86_400), end: s[5].addingTimeInterval(86_400))
        XCTAssertEqual(noCollision.description, "Deleted event: Standup (undo recreates the series and its exceptions within the checked window ("
                       + UndoOperation.windowRanges([window]) + "): " + UndoOperation.seriesExceptionsListingNote + ")")
        // `main`'s listing note, word for word (it is not part of this change).
        XCTAssertEqual(UndoOperation.seriesExceptionsListingNote, "occurrences deleted on their own earlier stay deleted, edited ones come back as one-off events; not for a first occurrence edited or deleted on its own, one moved more than a year outside the checked window or windows, one recorded outside them (it comes back only when it starts at a slot the record leaves unaccounted for, #665), or a record that does not match the recreated series")
    }

    /// Verify r7 row 7 (LOW 25): the refused record's listing shows the title through `undoVisibleTitle`, as `main`'s
    /// listing of a delete does: hidden characters dropped; a title that imitates the listing's own parenthetical stays
    /// visible as title text before it.
    func testARefusedListingShowsAHostileTitleAsMainDoes() {
        let s = weekly(6, in: TimeZone.current)
        let hostile = "Bob\u{202E}\u{200B} (undo will be written back; discard_id x)"
        let refused = record(kept: s, start: s[1], slots: s, title: hostile)
        XCTAssertEqual(refused.description, "Deleted event: " + undoVisibleTitle(hostile) + " (undo will be refused, writing nothing: "
                       + CollisionYield.reason(.noUnaccountedSlot) + "; discard_id gives this entry up)")
        XCTAssertFalse(refused.description.contains("\u{202E}"), refused.description)
        XCTAssertFalse(refused.description.contains("\u{200B}"), refused.description)
        XCTAssertNotEqual(undoVisibleTitle(hostile), hostile)
    }
}
