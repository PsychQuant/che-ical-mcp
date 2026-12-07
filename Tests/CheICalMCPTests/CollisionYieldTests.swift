import EventKit
import XCTest
@testable import CheICalMCP

/// #560 (colliding exception yields): `CollisionYield.decide`, the pure decision made from a whole-series delete's record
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

    /// C starts at its true slot, the second, which the record holds in neither list, and no other slot is missing: it
    /// yields to it. Verify r6 row 3: with a later occurrence deleted on its own there are two candidates, and C's start
    /// is no evidence: the same record arises when C's own slot is the deleted one's and C was moved onto the second by its
    /// own edit while the second was deleted. Refused.
    // spec-example: undo-history-discard / #560 a start at one of two candidates is not evidence
    func testAStartMatchIsEvidenceOnlyWithOneCandidate() {
        for zone in zones {
            let s = weekly(6, in: zone)
            let exceptions = SeriesExceptions(window: window(s), keptSlots: [s[0], s[2], s[3], s[4], s[5]],
                                              detached: [edited("C", recordedAt: s[0], startingAt: s[1])])
            XCTAssertEqual(CollisionYield.decide(exceptions, seriesStart: s[0], rules: rules(start: s[0], zone: zone), zone: zone),
                           .yield(trueSlot: s[1]), zone.identifier)
            let deleted = SeriesExceptions(window: window(s), keptSlots: [s[0], s[2], s[4], s[5]],
                                           detached: [edited("C", recordedAt: s[0], startingAt: s[1])])
            XCTAssertEqual(CollisionYield.decide(deleted, seriesStart: s[0], rules: rules(start: s[0], zone: zone), zone: zone),
                           .refuse(.slotNotIdentified), zone.identifier)
            // Verify r6 (Codex 2): C's true slot the second, C moved by its edit onto the third, the third deleted on its own.
            let ontoDeleted = SeriesExceptions(window: window(s), keptSlots: [s[0], s[3], s[4], s[5]],
                                               detached: [edited("C", recordedAt: s[0], startingAt: s[2])])
            XCTAssertEqual(CollisionYield.decide(ontoDeleted, seriesStart: s[0], rules: rules(start: s[0], zone: zone), zone: zone),
                           .refuse(.slotNotIdentified), zone.identifier)
        }
    }

    /// C moved off its slot by its own edit (an hour later): the only candidate is its slot.
    func testAnEditOffItsSlotYieldsToTheOnlyCandidate() {
        for zone in zones {
            let s = weekly(6, in: zone)
            let exceptions = SeriesExceptions(window: window(s), keptSlots: [s[0], s[2], s[3], s[4], s[5]],
                                              detached: [edited("C", recordedAt: s[0], startingAt: s[1].addingTimeInterval(3600))])
            XCTAssertEqual(CollisionYield.decide(exceptions, seriesStart: s[0], rules: rules(start: s[0], zone: zone), zone: zone),
                           .yield(trueSlot: s[1]), zone.identifier)
        }
    }

    /// C off its slot and another occurrence deleted on its own: two candidates, the record does not say which is C's.
    // spec-example: undo-history-discard / #560 the colliding occurrence's slot cannot be identified
    func testTwoCandidatesAndAnEditOffItsSlotRefuse() {
        for zone in zones {
            let s = weekly(6, in: zone)
            let exceptions = SeriesExceptions(window: window(s), keptSlots: [s[0], s[2], s[4], s[5]],
                                              detached: [edited("C", recordedAt: s[0], startingAt: s[1].addingTimeInterval(3600))])
            XCTAssertEqual(CollisionYield.decide(exceptions, seriesStart: s[0], rules: rules(start: s[0], zone: zone), zone: zone),
                           .refuse(.slotNotIdentified), zone.identifier)
        }
    }

    /// Verify r6 row 3 (finding 4): another edited occurrence's own slot is no candidate, nor where it starts.
    /// - D recorded at the third (its own `/RID=`) and moved by its edit onto the second: the second is where D starts and
    ///   the third is D's slot, so nothing is left; refused (the earlier rule yielded to the third, a plain occurrence on a
    ///   day that held none).
    /// - The stale chain: D, its `/RID=` stale too, recorded at the second and starting at the third. The second is D's
    ///   recorded slot and the third where D starts: refused (the earlier rule yielded to the second).
    // spec-example: undo-history-discard / #560 another edited occurrence's slot is no candidate
    func testAnotherEditedOccurrencesSlotAndStartAreNoCandidates() {
        for zone in zones {
            let s = weekly(6, in: zone)
            let r = rules(start: s[0], zone: zone)
            let movedOntoC = SeriesExceptions(window: window(s), keptSlots: [s[0], s[3], s[4], s[5]],
                                              detached: [edited("C", recordedAt: s[0], startingAt: s[1]), edited("D", recordedAt: s[2], startingAt: s[1])])
            XCTAssertEqual(CollisionYield.candidateSlots(movedOntoC, seriesStart: s[0], slots: Array(s[0..<6])), [], zone.identifier)
            XCTAssertEqual(CollisionYield.decide(movedOntoC, seriesStart: s[0], rules: r, zone: zone), .refuse(.slotNotIdentified), zone.identifier)
            let staleChain = SeriesExceptions(window: window(s), keptSlots: [s[0], s[3], s[4], s[5]],
                                              detached: [edited("C", recordedAt: s[0], startingAt: s[1]), edited("D", recordedAt: s[1], startingAt: s[2])])
            XCTAssertEqual(CollisionYield.decide(staleChain, seriesStart: s[0], rules: r, zone: zone), .refuse(.slotNotIdentified), zone.identifier)
            // Another edited occurrence elsewhere (recorded and starting at the fourth) leaves C's slot the only candidate.
            let elsewhere = SeriesExceptions(window: window(s), keptSlots: [s[0], s[2], s[4], s[5]],
                                             detached: [edited("C", recordedAt: s[0], startingAt: s[1]), edited("B", recordedAt: s[3], startingAt: s[3])])
            XCTAssertEqual(CollisionYield.decide(elsewhere, seriesStart: s[0], rules: r, zone: zone), .yield(trueSlot: s[1]), zone.identifier)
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
            XCTAssertEqual(CollisionYield.decide(two, seriesStart: s[0], rules: r, zone: zone), .refuse(.slotNotIdentified), zone.identifier)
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
                           .refuse(.slotNotIdentified), "a start the rule does not give, \(zone.identifier)")
        }
    }

    /// Read through a stand-in, an edit less than a second before a series start that is not on a whole second counts as at
    /// the start (`UndoPostState.sameInstant`), so it is not refused as an edit before the stand-in.
    func testAnEditWithinASecondBeforeTheStartIsNotBeforeIt() {
        for zone in zones {
            let s = weekly(6, in: zone)
            let start = s[0].addingTimeInterval(0.5)
            let shifted = s.map { $0.addingTimeInterval(0.5) }
            var within = SeriesExceptions(window: window(s), keptSlots: [s[0], s[2], s[3], s[4], s[5]], detached: [edited("C", recordedAt: s[0], startingAt: s[0])])
            within.readThroughStandIn = true
            XCTAssertLessThan(within.detached[0].snapshot.startDate, start)
            XCTAssertEqual(CollisionYield.decide(within, seriesStart: start, rules: rules(start: s[0], zone: zone), zone: zone),
                           .yield(trueSlot: shifted[1]), zone.identifier)
        }
    }

    /// A record over two windows: the rule's slots in the gap between them are not candidates (nothing there was recorded).
    func testSlotsBetweenTheWindowsAreNotCandidates() {
        for zone in zones {
            let s = weekly(6, in: zone)
            let first = DateInterval(start: s[0].addingTimeInterval(-86_400), end: s[1].addingTimeInterval(86_400))
            let second = DateInterval(start: s[4].addingTimeInterval(-86_400), end: s[5].addingTimeInterval(86_400))
            let exceptions = SeriesExceptions(window: first, keptSlots: [s[0], s[4], s[5]],
                                              detached: [edited("C", recordedAt: s[0], startingAt: s[1].addingTimeInterval(3600))], extraWindows: [second])
            XCTAssertEqual(CollisionYield.decide(exceptions, seriesStart: s[0], rules: rules(start: s[0], zone: zone), zone: zone),
                           .yield(trueSlot: s[1]), zone.identifier)
        }
    }

    /// Two edited records at the first slot, no rule, two rules, or a rule the expansion does not follow (an nth weekday):
    /// the slot cannot be identified, so the undo refuses.
    func testWhatTheRecordCannotDecideRefuses() throws {
        for zone in zones {
            let s = weekly(6, in: zone)
            let r = rules(start: s[0], zone: zone)
            let two = SeriesExceptions(window: window(s), keptSlots: [s[0], s[3], s[4], s[5]],
                                       detached: [edited("C", recordedAt: s[0], startingAt: s[1]), edited("D", recordedAt: s[0], startingAt: s[2])])
            XCTAssertEqual(CollisionYield.decide(two, seriesStart: s[0], rules: r, zone: zone), .refuse(.slotNotIdentified), zone.identifier)
            let one = SeriesExceptions(window: window(s), keptSlots: [s[0], s[2], s[3], s[4], s[5]], detached: [edited("C", recordedAt: s[0], startingAt: s[1])])
            XCTAssertEqual(CollisionYield.decide(one, seriesStart: s[0], rules: [], zone: zone), .refuse(.slotNotIdentified), zone.identifier)
            XCTAssertEqual(CollisionYield.decide(one, seriesStart: s[0], rules: r + r, zone: zone), .refuse(.slotNotIdentified), zone.identifier)
            let nth = EKRecurrenceRule(recurrenceWith: .monthly, interval: 1, daysOfTheWeek: [EKRecurrenceDayOfWeek(.monday, weekNumber: 1)],
                                       daysOfTheMonth: nil, monthsOfTheYear: nil, weeksOfTheYear: nil, daysOfTheYear: nil, setPositions: nil,
                                       end: EKRecurrenceEnd(occurrenceCount: 6))
            XCTAssertEqual(CollisionYield.decide(one, seriesStart: s[0], rules: rules(nth, start: s[0], zone: zone), zone: zone),
                           .refuse(.slotNotIdentified), zone.identifier)
            // A weekly rule with its weekday listed is followed (`days_of_week` without a week number).
            let monday = EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, daysOfTheWeek: [EKRecurrenceDayOfWeek(.monday)],
                                          daysOfTheMonth: nil, monthsOfTheYear: nil, weeksOfTheYear: nil, daysOfTheYear: nil, setPositions: nil,
                                          end: EKRecurrenceEnd(occurrenceCount: 6))
            XCTAssertEqual(CollisionYield.decide(one, seriesStart: s[0], rules: rules(monday, start: s[0], zone: zone), zone: zone),
                           .yield(trueSlot: s[1]), zone.identifier)
        }
    }

    /// Read through a stand-in (#326): a rule ending by count refuses before anything else; an edit that starts before the
    /// series' start (by a second or more; an event's start is whole seconds, so a second before is the nearest case)
    /// refuses. Through the series object neither does.
    func testAStandInRefusesACountRuleAndAnEditBeforeTheStart() {
        for zone in zones {
            let s = weekly(6, in: zone)
            let r = rules(start: s[0], zone: zone)
            var count = SeriesExceptions(window: window(s), keptSlots: [s[0], s[2], s[3], s[4], s[5]], detached: [edited("C", recordedAt: s[0], startingAt: s[1])])
            count.anyRuleEndsByCount = true
            XCTAssertEqual(CollisionYield.decide(count, seriesStart: s[0], rules: r, zone: zone), .yield(trueSlot: s[1]), "through the series object")
            count.readThroughStandIn = true
            XCTAssertEqual(CollisionYield.decide(count, seriesStart: s[0], rules: r, zone: zone), .refuse(.countRuleThroughStandIn), zone.identifier)
            for (offset, decision) in [(-3600.0, CollisionYield.Decision.refuse(.editBeforeStandIn)), (-1.0, .refuse(.editBeforeStandIn)),
                                       (0.0, .yield(trueSlot: s[1])), (1.0, .yield(trueSlot: s[1]))] {
                var before = SeriesExceptions(window: window(s), keptSlots: [s[0], s[2], s[3], s[4], s[5]],
                                              detached: [edited("C", recordedAt: s[0], startingAt: s[0].addingTimeInterval(offset))])
                // Off-slot starts are identified by the only candidate, the second.
                XCTAssertEqual(CollisionYield.decide(before, seriesStart: s[0], rules: r, zone: zone), .yield(trueSlot: s[1]), "series object, \(offset)")
                before.readThroughStandIn = true
                XCTAssertEqual(CollisionYield.decide(before, seriesStart: s[0], rules: r, zone: zone), decision, "\(zone.identifier), \(offset)")
            }
        }
    }

    /// The rule is expanded in the series' own zone (a timed series) or the host's (an all-day series, or one without a
    /// zone): across Los Angeles' offset change a weekly slot keeps its local time, which an expansion in UTC would miss.
    func testTheRuleIsExpandedInTheSeriesZone() {
        let la = TimeZone(identifier: "America/Los_Angeles")!
        let s = weekly(6, in: la)   // 2027-03-14 starts daylight time: the third slot on is an hour earlier in UTC
        let exceptions = SeriesExceptions(window: window(s), keptSlots: [s[0], s[1], s[2], s[4], s[5]],
                                          detached: [edited("C", recordedAt: s[0], startingAt: s[3])])
        XCTAssertEqual(CollisionYield.decide(exceptions, seriesStart: s[0], rules: rules(start: s[0], zone: la), zone: la), .yield(trueSlot: s[3]))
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
        for message in [CollisionYield.refusal(.slotNotIdentified, title: hostile).message,
                        CollisionYield.batchRefusal(.slotNotIdentified, title: hostile, items: 2).message] {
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
        for refusal in [CollisionYield.Refusal.slotNotIdentified, .countRuleThroughStandIn, .editBeforeStandIn] {
            let message = CollisionYield.refusal(refusal, title: "Standup").message
            XCTAssertTrue(message.hasPrefix("Cannot undo the deletion of the recurring event 'Standup': " + CollisionYield.collisionClause), message)
            XCTAssertTrue(message.contains(CollisionYield.reason(refusal)), message)
            XCTAssertTrue(message.hasSuffix(". Nothing was written, and this history entry was kept. " + SeriesUpdateUndo.wayOn), message)
        }
    }
}

/// #560 (verify r6 row 5): `undo_history` lists a whole-series delete record from the same decision the undo makes: a
/// refused record says the undo will be refused and how to give it up, a yielding one says the occurrence comes back
/// plain, single and in a batch; a record without a collision is listed as before.
final class CollisionHistoryListingTests: XCTestCase {
    private func weekly(_ count: Int, in zone: TimeZone) -> [Date] {
        let first = Calendar.gregorian(in: zone).date(from: DateComponents(year: 2027, month: 3, day: 1, hour: 10))!
        return (0..<count).map { Calendar.gregorian(in: zone).date(byAdding: .day, value: 7 * $0, to: first)! }
    }

    private func record(kept: [Date], start: Date, slots s: [Date]) -> UndoOperation {
        let exceptions = SeriesExceptions(window: DateInterval(start: s[0].addingTimeInterval(-86_400), end: s[5].addingTimeInterval(86_400)), keptSlots: kept,
                                          detached: [DetachedOccurrence(slot: s[0], snapshot: UndoSnapshotFixtures.event(title: "C", startDate: start))])
        return .deleteEvent(id: "S", snapshot: UndoSnapshotFixtures.event(title: "Standup", startDate: s[0],
            recurrence: EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, end: EKRecurrenceEnd(occurrenceCount: 6)), timeZone: TimeZone.current)
            .withExceptions(exceptions))
    }

    // spec-example: undo-history-discard / #560 undo_history says what the undo will do
    func testTheListingFollowsTheDecision() {
        let s = weekly(6, in: TimeZone.current)
        let refused = record(kept: [s[0], s[2], s[4], s[5]], start: s[1], slots: s)
        let yields = record(kept: [s[0], s[2], s[3], s[4], s[5]], start: s[1], slots: s)
        XCTAssertEqual(refused.description, "Deleted event: Standup (undo will be refused, writing nothing: " + CollisionYield.reason(.slotNotIdentified) + "; discard_id gives this entry up)")
        XCTAssertTrue(yields.description.hasPrefix("Deleted event: Standup (undo recreates the series and its exceptions"), yields.description)
        XCTAssertTrue(yields.description.hasSuffix("; " + UndoOperation.collisionYieldedListing + ")"), yields.description)
        let plain = UndoOperation.createEvent(id: "x", title: "X", created: UndoSnapshotFixtures.event(title: "X"))
        XCTAssertEqual(UndoOperation.batch([plain, refused]).description,
                       "Batch (2 operations; undo will be refused, writing nothing, because in one of its series " + CollisionYield.reason(.slotNotIdentified) + "; discard_id gives up every item of this entry)")
        XCTAssertTrue(UndoOperation.batch([plain, yields]).description.hasSuffix("; " + UndoOperation.collisionYieldedListing + ")"), UndoOperation.batch([plain, yields]).description)
        let noCollision = record(kept: [s[1], s[2], s[3], s[4], s[5]], start: s[0], slots: s)
        XCTAssertFalse(noCollision.description.contains("#560"), noCollision.description)
    }
}
