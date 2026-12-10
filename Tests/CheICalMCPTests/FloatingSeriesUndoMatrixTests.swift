import EventKit
import XCTest
@testable import CheICalMCP

/// PR #558 (findings H1, H4, H5, J1, J2; fix round 4: C1, C10, L1, L3, L4, L12, L14): the undo of a
/// whole-series delete of a series with no time zone, over a matrix of shapes, through the production
/// capture (`SeriesExceptionsUndo.capture`), the production resolution of a series whose first occurrence
/// is gone or edited (`FirstRemainingOccurrence.resolve`, `pick`) and the production undo arm
/// (`SeriesExceptionsUndo.undoDeleteEvent`) on the in-memory store, beside `main`'s own capture and undo
/// arm (`SeriesUndoOnMain`) on the same store. Modelled by the test, not production: whether the series
/// object refreshes, the recreated series' slots (`seriesSlots`), and what a delete through a stand-in
/// leaves (two models below).
///
/// A cell: a host at a fixed UTC offset (no daylight saving), a daily or weekly series of six occurrences
/// at 06:00 or 22:00, one occurrence retitled either while the series had no time zone (its `/RID=` digits
/// are that slot's wall-clock time written as UTC, #539) or while it had one (the slot's instant, #311),
/// the series' zone then cleared (L1, L3), then the whole series moved by a whole period or two either way,
/// a day minus the host's offset, minus or plus the offset, three hours, or not at all. Every occurrence
/// moves; the edited one keeps its `/RID=` (cell N1), which is then stale. Then some occurrences are
/// deleted on their own: none, the first, the one at a slot either reading of the edited occurrence's
/// `/RID=` names, the first and that one, or the fourth.
///
/// Two routes to the delete:
/// - `seriesObject`: the series object refreshes (a store other than iCloud): the capture is made from it,
///   and the recreated series starts at the rule's first slot.
/// - `standIn`: iCloud. The object refreshes only when its first slot holds a plain occurrence (#326);
///   otherwise the earliest plain occurrence stands in (`pick`, with the edited-before refusal), the
///   capture is made from it and the recreated series starts there. When no stand-in is accepted the
///   delete goes through the first edited occurrence (#428), which cannot be undone: no restorable
///   capture, and the cell is counted apart. What a delete from a stand-in leaves is not measured in
///   every shape, so two models: it removes every occurrence (`leavesNothing`), or it leaves the
///   occurrences before the stand-in (`leavesEarlier`). Device cell SA (2026-11-17) also saw the stand-in
///   itself left behind, on `main` and on this PR alike; that is `main`'s own defect (#561) and is
///   not modelled.
///
/// For every cell with a restorable capture (PR #558 fix round 4: the whole-series undo is `main`'s):
/// - the production undo leaves the calendar `main`'s leaves, with the same answer (its counts) and text (a rules-alone
///   answer through a stand-in compared after its stand-in clause is mapped back, `standInAnswersQualified`),
///   each from its own capture, except the cells whose production record collides with the series' first slot (#560),
///   listed cell by cell with production's decision in `FloatingSeriesUndoMatrix560Cells` and checked by `compare560`:
///   in a written-back cell production's calendar is the calendar before the delete, and beside `main`'s it has one event
///   more, the colliding occurrence as a one-off at its start with its edit, and nothing else differs (answer and text as
///   `main`'s with those changes); a refused cell writes nothing. Every series here ends by count, so a colliding
///   record read through a stand-in is refused; a second pass over the stand-in cells as series that end by an end date
///   is checked the same way against `main` on the same record (`FloatingSeriesUndoMatrix560StandInCells`);
/// - `main`'s calendar is sorted: as before the delete, as before with the first occurrence kept from the
///   rule (its answer says so), from the rules alone (its answer says the exceptions did not match), or
///   one the checks reject, among them two events at one start. The counts are pinned: they are `main`'s
///   own, recorded on #539, not this PR's;
/// - a cell whose edited `/RID=` reads as its slot (edited while zoned, or at offset 0), not moved, its
///   first occurrence plain, applies;
/// - where the delete's forecast can be read (the series object reached, its first occurrence plain),
///   the planner's forecast (`SeriesExceptionsPlanner.unplacedEdits`, from the test's first slot in the
///   host's zone) says the rules alone exactly when `main`'s undo applies nothing;
/// - where the delete has a forecast anchor (not through a stand-in), production's own forecast
///   (`SeriesDeleteAnchor.forecast` on the anchor that observed the capture) is given only when production's undo
///   applies nothing, and a colliding record's forecast is production's own decision (#560). The forecast may abstain.
///
/// The two store-level paths share one resolution result and the recreated slots supplied by
/// the fixture, over six fixed offsets. Of the 15,696 cells, 2,324 fail resolution and run neither
/// undo. For the rest, each path captures, restores and produces its own answer. The copy is
/// from 92d9b796. The copied routines match the corresponding bodies at b7cb36db, with the
/// one-window capture wrapper inlined. The calendar projection compares start, end, title,
/// recurrence, zone, and the fake's identifiers and membership flags. Separate handler and
/// wiring tests cover the preview and delete routes.
final class FloatingSeriesUndoMatrixTests: XCTestCase {
    private let hour: TimeInterval = 3_600
    private let day: TimeInterval = 86_400

    enum Leaves: String { case nothing = "leavesNothing", earlier = "leavesEarlier" }
    enum Route: Equatable {
        case seriesObject
        case standIn(Leaves)
        var label: String {
            switch self {
            case .seriesObject: return "object"
            case .standIn(let leaves): return "iCloud/\(leaves.rawValue)"
            }
        }
    }

    /// What the edited occurrence's `/RID=` digits are.
    enum RID: String { case floating, zoned }

    struct Cell {
        let host: TimeZone
        let step: TimeInterval
        let hourOfDay: Int
        let edited: Int
        let move: TimeInterval
        let deleted: [Int]
        let route: Route
        var rid: RID = .floating
        /// Occurrences in the series (six, or more for a series begun years before the delete).
        var count = 6
        /// The delete this many years after the series' first occurrence (0: thirty days before it).
        var yearsBefore = 0
        var label: String {
            (yearsBefore > 0 ? "begun \(yearsBefore) y before, " : "") + "host \(host.secondsFromGMT() / 60) min, step \(Int(step / 86_400)) d, \(hourOfDay):00, \(rid.rawValue) edit \(edited), "
                + "move \(move / 3_600) h, deleted \(deleted), \(route.label)"
        }
    }

    /// What `main`'s undo left in a cell with a restorable capture, or why there is none.
    enum Kind: String {
        case notRestorable, noCapture
        /// As before the delete.
        case asBefore
        /// As before with the first occurrence kept from the rule, which the answer says.
        case firstKeptFromRule
        /// The rules-alone calendar, with an answer that says the exceptions were not applied.
        case rulesAlone
        /// A calendar the checks reject: two events at one start, an occurrence lost or moved, or false counts.
        case rejected
    }

    struct Run {
        var kind: Kind
        /// Production against `main`, the forecast against the undo, a cell that must apply.
        var failures: [String] = []
        /// `main`'s calendar has two events at one start.
        var mainDuplicate = false
        /// The forecast could be read: whether it said the rules alone.
        var forecast: Bool? = nil
        /// `main`'s restore applied the recorded exceptions (its answer is not "not applied").
        var mainApplied = false
        /// #560: what production decided for the record before writing (`CollisionYield.decide`): `none`, `writeBack`, or
        /// `refuse <reason>`. Checked against `main` cell by cell (`compare560`).
        var decision560 = "none"
        /// #560: the second pass of a stand-in cell, its record as a series that ends by an end date (no rule ends by
        /// count): the decision there.
        var endDatedDecision560: String? = nil
        /// #560 fix round 4: production's rules-alone answer named the stand-in (`recreatedFromStandIn`), which `main`'s does
        /// not; compared with `main` after that clause is mapped back.
        var standInAnswerQualified = false
        /// #560: production's own forecast (`SeriesDeleteAnchor.forecast`), where the delete has an anchor: none, a
        /// count, or the collision's decision.
        var productionForecast: String? = nil
        /// #560: production's forecast of the second pass through the stand-in (`RulesAloneOnUndo.forecast(for:anchor:viaStandIn:)`).
        var standInForecast: String? = nil
        /// #560 (verify r6 INFO 37): in a refused cell of the second pass, whether `main` left the calendar as before.
        var endDatedMainAsBefore: Bool? = nil
        var label = ""
    }

    // MARK: - building a cell

    private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int, in zone: TimeZone) -> Date {
        Calendar.gregorian(in: zone).date(from: DateComponents(year: y, month: m, day: d, hour: h))!
    }

    /// The `/RID=` digits of an occurrence edited while its series had no time zone: the slot's wall-clock
    /// time in `zone` written as UTC; while it had one: the slot's instant.
    private func rid(_ slot: Date, in zone: TimeZone, _ kind: RID) -> String {
        guard kind == .floating else { return "/RID=\(Int(slot.timeIntervalSinceReferenceDate))" }
        let utc = Calendar.gregorian(in: TimeZone(identifier: "UTC")!)
        let digits = utc.date(from: Calendar.gregorian(in: zone).dateComponents([.year, .month, .day, .hour, .minute, .second], from: slot))!
        return "/RID=\(Int(digits.timeIntervalSinceReferenceDate))"
    }

    private func original(_ cell: Cell) -> [Date] {
        let first = date(2027, 3, 1, cell.hourOfDay, in: cell.host)
        return (0..<cell.count).map { first.addingTimeInterval(Double($0) * cell.step) }
    }

    private func key(_ start: Date, _ title: String) -> String { "\(Int(start.timeIntervalSinceReferenceDate)) \(title)" }

    /// The recorded series: a rule of `slots.count` occurrences by count, or (`endDated`) ending an hour after the last slot.
    private func recordedSeries(_ exceptions: SeriesExceptions, slots: [Date], frequency: EKRecurrenceFrequency,
                                seriesZone: TimeZone?, endDated: Bool = false) -> EventSnapshot {
        let end = endDated ? EKRecurrenceEnd(end: slots[slots.count - 1].addingTimeInterval(3_600)) : EKRecurrenceEnd(occurrenceCount: slots.count)
        let recurrence = EKRecurrenceRule(recurrenceWith: frequency, interval: 1, end: end)
        return UndoSnapshotFixtures.event(title: "Standup", startDate: slots[0], recurrence: recurrence, timeZone: seriesZone)
            .withExceptions(exceptions).withSeriesIdentity(.init(eventIdentifier: "S", externalIdentifier: "X-S"))
    }

    typealias Undone = (outcome: UndoEventOutcome?, text: String, calendar: [String], projection: [FakeSeriesExceptionsStore.CalendarRow])

    /// The undo of the recorded series on a fresh store whose recreated series generates `slots`, through
    /// the production arm or `main`'s: its outcome, text and the calendar it left (with `left`). #560: production's
    /// refusal is an answer too, `refused: ` and its message, with nothing written.
    private func undo(_ exceptions: SeriesExceptions, slots: [Date], host: TimeZone, left: [String],
                      frequency: EKRecurrenceFrequency, seriesZone: TimeZone?, onMain: Bool, endDated: Bool = false) throws -> Undone {
        let recorded = recordedSeries(exceptions, slots: slots, frequency: frequency, seriesZone: seriesZone, endDated: endDated)
        let after = FakeSeriesExceptionsStore()
        after.zone = host
        after.seriesSlots = slots
        let undone: (text: String, outcome: UndoEventOutcome?)
        if onMain {
            let main = try SeriesUndoOnMain.recreateDeletedEvent(recorded, calendar: recorded.calendarIdentifier, in: after)
            undone = (main.text, main.outcome)
        } else {
            do {
                undone = try SeriesExceptionsUndo.undoDeleteEvent(recorded, calendar: recorded.calendarIdentifier, in: after)
            } catch let refusal as SeriesCollisionUndoRefusal {
                undone = (text: "refused: " + refusal.message, outcome: nil)
            }
        }
        return (undone.outcome, undone.text, (after.events.map { key($0.start, $0.title) } + left).sorted(),
                after.calendarProjection)
    }

    /// #560 fix round 4: production's answer with the stand-in clause mapped back to `main`'s (the outcome's
    /// `recreatedFromStandIn` cleared, the text's clause replaced), and whether there was one to map.
    private func asOnMain(_ outcome: UndoEventOutcome?, _ text: String) -> (outcome: UndoEventOutcome?, text: String, mapped: Bool) {
        guard case .seriesWithExceptions(var restore)? = outcome, restore.recreatedFromStandIn else { return (outcome, text, false) }
        restore.recreatedFromStandIn = false
        let mapped = text.replacingOccurrences(of: "the series was " + UndoOperation.recreatedFromStandInClause,
                                               with: "an occurrence deleted on its own earlier comes back, one edited on its own comes back without its edit")
        return (.seriesWithExceptions(restore), mapped, true)
    }

    /// #659: the cells whose count differs from `main`'s (counted by `compare560`, read by the matrix test).
    nonisolated(unsafe) static var divergedFor659 = 0

    /// #665 (a): the cells whose production record holds a stray (an edited occurrence recorded outside the windows that
    /// starts inside them), by what the undo did, counted by `compare665` and pinned by the matrix test.
    nonisolated(unsafe) static var strayCells: [String: Int] = [:]

    /// #665 (a): a record with a stray. `main`'s record did not hold the occurrence and lost it. Where production applies
    /// the record, the calendar is the calendar before the delete, event for event, which `main`'s is not; where the
    /// record is not applied (rules alone) or the undo is refused, the answer and the calendar are `main`'s.
    private func compare665(production: Undone, main: Undone, before: [String], firstKept: [String], fail: (String) -> Void) {
        guard case .seriesWithExceptions(let p)? = production.outcome, !p.notApplied else {
            Self.strayCells[production.outcome == nil ? "refused" : "not applied", default: 0] += 1
            if production.outcome != main.outcome, production.outcome != nil { fail("#665: not applied, answer \(String(describing: production.outcome)) where main \(String(describing: main.outcome))") }
            return
        }
        if production.calendar == before {
            Self.strayCells["as before", default: 0] += 1
            if main.calendar == before { fail("#665: main already had the calendar as before") }
            if p.firstOccurrenceKeptFromRule { fail("#665: as before, yet the first occurrence is said to be kept from the rule") }
        } else if production.calendar == firstKept, p.firstOccurrenceKeptFromRule {
            // The anchor rule, as on `main`: the series' first slot holds no plain occurrence in the record and is kept from
            // the rule (a stray that starts at the first slot is not written: that slot is never unaccounted).
            Self.strayCells["first kept from the rule", default: 0] += 1
        } else {
            Self.strayCells["applied, otherwise", default: 0] += 1
            fail("#665: left \(production.calendar) where the calendar before the delete was \(before)")
        }
    }

    static func describe(_ decision: CollisionYield.Decision) -> String {
        switch decision {
        case .none: return "none"
        case .writeBack: return "writeBack"
        case .refuse(let refusal): return "refuse \(refusal)"
        }
    }

    /// #560: production against `main` for one record. No collision: the answer (the stand-in clause mapped back), the
    /// text and the calendar are `main`'s. A write-back (strategy W): production's calendar is the calendar before the
    /// delete, event for event; against `main`, it has one event more, the colliding occurrence as a one-off at its start
    /// with its edit, and nothing else differs: the same rows otherwise, one one-off more, the stayed-deleted count one
    /// less (C's own slot, which `main` counted), no first occurrence kept from the rule (where `main` kept it), and
    /// `main`'s text with those changes. A refusal: nothing written, the refusal's message.
    private func compare560(_ decision: CollisionYield.Decision, production: Undone, main: Undone, mainExceptions: SeriesExceptions,
                            left: [String], before: [String], comparable: (outcome: UndoEventOutcome?, text: String, mapped: Bool), fail: (String) -> Void) {
        switch decision {
        case .none:
            // #659: the count of occurrences deleted on their own is `main`'s less one for each stale record (its recorded
            // slot also kept as plain) whose occurrence starts at an unaccounted slot: at most one per stale record, and
            // nothing else of the answer, the text or the calendar differs.
            var mainOutcome = main.outcome, mainText = main.text
            if case .seriesWithExceptions(let m)? = main.outcome, case .seriesWithExceptions(let p)? = comparable.outcome,
               p.stayedDeleted < m.stayedDeleted {
                let stale = mainExceptions.detached.filter { record in mainExceptions.keptSlots.contains { UndoPostState.sameInstant($0, record.slot) } }.count
                if m.stayedDeleted - p.stayedDeleted > stale { fail("#659: the count is \(m.stayedDeleted - p.stayedDeleted) less than main's with \(stale) stale record(s)") }
                var mapped = m
                mapped = SeriesExceptionsRestorer.Outcome(stayedDeleted: p.stayedDeleted, oneOffs: m.oneOffs, firstOccurrenceKeptFromRule: m.firstOccurrenceKeptFromRule,
                                                           notApplied: m.notApplied)
                mapped.recreatedFromStandIn = m.recreatedFromStandIn
                mainOutcome = .seriesWithExceptions(mapped)
                mainText = main.text.replacingOccurrences(of: "\(m.stayedDeleted) occurrence(s) deleted on their own earlier stayed deleted",
                                                          with: "\(p.stayedDeleted) occurrence(s) deleted on their own earlier stayed deleted")
                Self.divergedFor659 += 1
            }
            if comparable.outcome != mainOutcome { fail("answer \(String(describing: production.outcome)) where main \(String(describing: main.outcome))") }
            if comparable.text != mainText { fail("text \(production.text) where main \(main.text)") }
            if production.projection != main.projection { fail("left \(production.projection) where main left \(main.projection)") }
        case .writeBack:
            guard case .seriesWithExceptions(let m)? = main.outcome, case .seriesWithExceptions(let p)? = production.outcome else {
                return fail("#560 write-back: answers \(String(describing: production.outcome)) and main \(String(describing: main.outcome))")
            }
            if production.calendar != before { fail("#560 write-back: left \(production.calendar) where the calendar before the delete was \(before)") }
            // The full projection (start, end, title, identifiers, membership, rules, zone): production's rows less the
            // colliding occurrence's one-off are `main`'s rows, as a multiset; that row is a one-off, not of the series.
            var rest = production.projection
            guard let oneOffRow = rest.firstIndex(where: { $0.title == "Edited" && !$0.hasRules }),
                  !main.projection.contains(where: { $0.title == "Edited" && !$0.hasRules }) else {
                return fail("#560 write-back: no one-off of the edited occurrence beside main's rows")
            }
            rest.remove(at: oneOffRow)
            var unmatched = main.projection
            for row in rest {
                if let index = unmatched.firstIndex(of: row) { unmatched.remove(at: index) } else { fail("#560 write-back: a row main does not have: \(row)") }
            }
            if !unmatched.isEmpty { fail("#560 write-back: main rows production does not have: \(unmatched)") }
            var expected = SeriesExceptionsRestorer.Outcome(stayedDeleted: m.stayedDeleted - 1, oneOffs: m.oneOffs + 1)
            expected.firstSlotOneOffs = 1
            if p != expected || !m.firstOccurrenceKeptFromRule || m.notApplied { fail("#560 write-back: answer \(p) where main \(m)") }
            let firstKept = ". The series' first occurrence was edited or deleted on its own; it is kept from the rule and not restored as an exception, because removing it would remove the series' anchor"
            var text = main.text.replacingOccurrences(of: "\(m.stayedDeleted) occurrence(s) deleted on their own earlier stayed deleted, \(m.oneOffs) occurrence(s) edited on their own came back",
                                                      with: "\(expected.stayedDeleted) occurrence(s) deleted on their own earlier stayed deleted, \(expected.oneOffs) occurrence(s) edited on their own came back")
            text = text.replacingOccurrences(of: firstKept, with: "")
            text += ". " + UndoOperation.collisionWrittenBackNote(1)
            if production.text != text { fail("#560 write-back: text \(production.text) where main's, changed, says \(text)") }
        case .refuse(let refusal):
            if production.outcome != nil || production.text != "refused: " + CollisionYield.refusal(refusal, title: "Standup").message {
                fail("#560 refusal: answer \(production.text)")
            }
            if production.calendar != left.sorted() { fail("#560 refusal: wrote \(production.calendar)") }
        }
    }

    /// Runs one cell.
    func run(_ cell: Cell) throws -> Run {
        let host = cell.host
        let original = original(cell)
        let moved = original.map { $0.addingTimeInterval(cell.move) }
        let store = FakeSeriesExceptionsStore()
        store.zone = host
        let occurrences = store.addSeries(id: "S", calendar: "C", title: "Standup", slots: moved)
        let edited = occurrences[cell.edited]
        let suffix = rid(original[cell.edited], in: host, cell.rid)
        edited.id = "S" + suffix
        edited.external = "X-S" + suffix
        edited.detached = true
        edited.hasRules = false
        edited.title = "Edited"
        for index in cell.deleted { store.drop(occurrences[index]) }
        let before = store.events.map { key($0.start, $0.title) }.sorted()

        // The route: the series object, or (iCloud, its first slot not a plain occurrence) a stand-in.
        let object = FakeSeriesExceptionsStore.Event(id: "S", external: "X-S", calendar: "C", title: "Standup", start: moved[0],
                                                     occurrenceDate: moved[0], hasRules: true)
        let firstIsPlain = store.events.contains { !$0.detached && UndoPostState.sameInstant($0.start, moved[0]) }
        let candidates = store.events.map { event in
            FirstRemainingOccurrence.Candidate(
                eventIdentifier: event.id, isDetached: event.detached, hasRecurrenceRules: event.hasRules, start: event.start,
                slot: UndoPostState.originalSlot(eventIdentifier: event.id, externalIdentifier: event.external, occurrenceDate: event.occurrenceDate),
                slotFromRID: FirstRemainingOccurrence.slotIsFromRID(eventIdentifier: event.id, externalIdentifier: event.external))
        }
        let resolved = FirstRemainingOccurrence.resolve(
            stored: object, refresh: { _ in cell.route == .seriesObject || firstIsPlain },
            standIn: { _ in FirstRemainingOccurrence.pick(candidates, identifier: "S").map { index in store.events[index] } })
        guard let resolved else {
            // #428: through the first edited occurrence, which records no restorable capture.
            return Run(kind: .notRestorable)
        }
        let now = cell.yearsBefore > 0 ? original[0].addingTimeInterval(Double(cell.yearsBefore) * 365 * day)
                                       : min(original[0], moved[0]).addingTimeInterval(-30 * day)
        let target = resolved.event
        // #560 fix round 1: the production capture as a delete makes it, with the route it resolved through and,
        // where the delete has one (not through a stand-in), the forecast anchor observing the capture's own rows.
        let forecastAnchor = resolved.viaStandIn ? nil
            : SeriesDeleteAnchor(start: store.startDate(of: target), occurrenceDate: target.occurrenceDate, isAllDay: false, zone: host)
        store.observeForForecast = forecastAnchor?.observe
        let capture = SeriesExceptionsUndo.capture(of: target, in: store, now: now, readThroughStandIn: resolved.viaStandIn)
        store.observeForForecast = nil
        let mainCapture = SeriesUndoOnMain.capture(of: target, in: store, now: now)
        var failures: [String] = []
        func fail(_ what: String) { failures.append("\(cell.label): \(what)") }
        guard var exceptions = capture, let mainExceptions = mainCapture else {
            if (capture == nil) != (mainCapture == nil) { fail("a capture where main has none, or the reverse") }
            return Run(kind: .noCapture, failures: failures)
        }
        // #560 fix round 3: every series of the matrix ends by count (`EKRecurrenceEnd(occurrenceCount:)` below), while its
        // fake store reports an open rule (`FakeSeriesExceptionsStore.seriesEnd`, left as it is: both captures read it, and it
        // places the windows `main`'s pins were counted with). The production record says what a real store would.
        XCTAssertFalse(exceptions.anyRuleEndsByCount, cell.label)
        exceptions.anyRuleEndsByCount = true
        let start = store.startDate(of: target)
        let ruleSlots = moved.filter { $0 >= start }
        var left: [String] = []
        if case .standIn(.earlier) = cell.route {
            left = store.events.filter { $0.start < start }.map { key($0.start, $0.title) }
        }
        let rulesAlone = (ruleSlots.map { key($0, "Standup") } + left).sorted()

        let frequency: EKRecurrenceFrequency = cell.step == day ? .daily : .weekly
        let seriesZone: TimeZone? = cell.rid == .zoned ? host : nil
        let production = try undo(exceptions, slots: ruleSlots, host: host, left: left,
                                  frequency: frequency, seriesZone: seriesZone, onMain: false)
        let main = try undo(mainExceptions, slots: ruleSlots, host: host, left: left,
                            frequency: frequency, seriesZone: seriesZone, onMain: true)
        // #560: production's decision, made from its own record as the undo makes it, compared with `main` cell by cell.
        let decision = CollisionYield.decide(recordedSeries(exceptions, slots: ruleSlots, frequency: frequency, seriesZone: seriesZone), host: host)
        let comparable = asOnMain(production.outcome, production.text)
        if comparable.mapped, !resolved.viaStandIn { fail("the stand-in answer on the series-object route") }
        // #665: the calendar before the delete with the series' first occurrence as the rule makes it.
        let firstKeptCalendar = (before.filter { !$0.hasPrefix("\(Int(start.timeIntervalSinceReferenceDate)) ") } + [key(start, "Standup")]).sorted()
        if exceptions.strays.isEmpty {
            compare560(decision, production: production, main: main, mainExceptions: mainExceptions, left: left, before: before, comparable: comparable, fail: fail)
        } else {
            compare665(production: production, main: main, before: before, firstKept: firstKeptCalendar, fail: fail)
        }
        if resolved.viaStandIn, case .writeBack = decision { fail("#560: a write-back through a stand-in whose rule ends by count") }

        // `main`'s calendar, sorted.
        guard case .seriesWithExceptions(let restore)? = main.outcome else {
            fail("no exceptions outcome on main: \(String(describing: main.outcome))")
            return Run(kind: .rejected, failures: failures)
        }
        let starts = main.calendar.map { $0.split(separator: " ")[0] }
        var run = Run(kind: .rejected)
        run.decision560 = Self.describe(decision)
        run.standInAnswerQualified = comparable.mapped
        // #560 fix round 4: the stand-in cells once more, as a series that ends by an end date: the capture's own record
        // (the fake store reports no count), the snapshot's rule ending by date too. The recreated series gives the same
        // `ruleSlots` (an end date gives no slot past the end).
        if resolved.viaStandIn, var endDated = capture {
            XCTAssertFalse(endDated.anyRuleEndsByCount, cell.label)
            endDated.anyRuleEndsByCount = false
            let second = try undo(endDated, slots: ruleSlots, host: host, left: left,
                                  frequency: frequency, seriesZone: seriesZone, onMain: false, endDated: true)
            let recorded = recordedSeries(endDated, slots: ruleSlots, frequency: frequency, seriesZone: seriesZone, endDated: true)
            let secondDecision = CollisionYield.decide(recorded, host: host)
            run.endDatedDecision560 = Self.describe(secondDecision)
            // `main` on the same end-dated record (the recreated series' rule is part of the calendar compared).
            let mainEndDated = try undo(mainExceptions, slots: ruleSlots, host: host, left: left,
                                        frequency: frequency, seriesZone: seriesZone, onMain: true, endDated: true)
            // Verify r6 INFO 37: in a refused cell of this pass, whether `main` left the calendar as before.
            if case .refuse = secondDecision { run.endDatedMainAsBefore = mainEndDated.calendar == before }
            if endDated.strays.isEmpty {
                compare560(secondDecision, production: second, main: mainEndDated, mainExceptions: mainExceptions, left: left, before: before,
                           comparable: asOnMain(second.outcome, second.text), fail: { fail("end-dated: " + $0) })
            } else {
                compare665(production: second, main: mainEndDated, before: before, firstKept: firstKeptCalendar, fail: { fail("end-dated: " + $0) })
            }
            // Production's forecast through the stand-in, from the record (no anchor), against the second decision.
            let note = RulesAloneOnUndo.forecast(for: recorded, anchor: nil, viaStandIn: true)
            run.standInForecast = note.map { $0.collision.map(Self.describe) ?? "count" } ?? "none"
            if note?.collision != (secondDecision == .none ? nil : secondDecision) { fail("stand-in forecast \(String(describing: note)) where the undo decides \(secondDecision)") }
            // The count pass: a collision through the stand-in is forecast as refused, as its undo is.
            let countNote = RulesAloneOnUndo.forecast(for: recordedSeries(exceptions, slots: ruleSlots, frequency: frequency, seriesZone: seriesZone),
                                                      anchor: nil, viaStandIn: true)
            if countNote?.collision != (decision == .none ? nil : decision) { fail("count-pass forecast \(String(describing: countNote)) where the undo decides \(decision)") }
        }
        run.label = cell.label
        run.mainDuplicate = Set(starts).count != starts.count
        run.mainApplied = !restore.notApplied
        let anchor = "\(Int(start.timeIntervalSinceReferenceDate)) "
        if restore.notApplied {
            if main.calendar == rulesAlone { run.kind = .rulesAlone }
        } else {
            var firstKept = before.filter { !$0.hasPrefix(anchor) }
            firstKept = (firstKept + [key(start, "Standup")]).sorted()
            // The counts: a recreated slot removed with no event there before stayed deleted; each one-off was written.
            let kept = Set(main.calendar.filter { $0.hasSuffix(" Standup") }.map { String($0.split(separator: " ")[0]) })
            let removed = ruleSlots.filter { !kept.contains("\(Int($0.timeIntervalSinceReferenceDate))") }
            let stayed = removed.filter { slot in !before.contains { $0.hasPrefix("\(Int(slot.timeIntervalSinceReferenceDate)) ") } }.count
            let oneOffs = main.calendar.filter { $0.hasSuffix(" Edited") }.count - left.filter { $0.hasSuffix(" Edited") }.count
            let truthful = restore.stayedDeleted == stayed && restore.oneOffs == oneOffs
            if truthful, !run.mainDuplicate {
                if main.calendar == before { run.kind = .asBefore }
                else if main.calendar == firstKept, restore.firstOccurrenceKeptFromRule { run.kind = .firstKeptFromRule }
            }
        }
        if run.mainDuplicate { run.kind = .rejected }

        // An edit whose `/RID=` reads as its slot, not moved, the first occurrence plain: it must come back.
        let readsAsSlot = cell.rid == .zoned || host.secondsFromGMT() == 0
        if readsAsSlot, cell.move == 0, cell.edited != 0, !cell.deleted.contains(0), restore.notApplied {
            fail("applied nothing where the edit must come back")
        }

        // Compare the planner against the restore using the fixture's first slot and rule. These
        // inputs model the case where the manager can establish a plain first occurrence.
        if firstIsPlain {
            let rule = DeletedOccurrenceCheck.Rule(frequency: frequency, interval: 1, daysOfWeek: [], daysOfMonth: [],
                                                   endDate: nil, occurrenceCount: cell.count, hasOtherParts: false)
            let edits = SeriesExceptionsPlanner.unplacedEdits(exceptions, rules: [rule], firstSlot: start, calendar: .gregorian(in: host))
            if let edits {
                run.forecast = edits > 0
                if (edits > 0) != restore.notApplied { fail("forecast \(edits) where the undo applied \(restore.notApplied ? "nothing" : "the exceptions")") }
            }
        }
        // #560: production's own forecast, through `SeriesDeleteAnchor.forecast` on the anchor that observed the production
        // capture, against production's undo: a count means the undo applied nothing; a collision forecast is the undo's own
        // decision. The forecast may abstain, so no forecast says nothing about the undo.
        if let forecastAnchor {
            let note = forecastAnchor.forecast(for: recordedSeries(exceptions, slots: ruleSlots, frequency: frequency, seriesZone: seriesZone))
            run.productionForecast = note.map { $0.collision.map(Self.describe) ?? "count" } ?? "none"
            if let note, note.collision == nil, case .seriesWithExceptions(let produced)? = production.outcome, !produced.notApplied {
                fail("production forecast \(String(describing: note)) where production's undo applied the exceptions")
            }
            if decision != .none, note?.collision != decision { fail("#560: forecast \(String(describing: note)) where the undo decides \(decision)") }
            if decision == .none, note?.collision != nil { fail("#560: a collision forecast where the undo decides none") }
        }
        run.failures = failures
        return run
    }

    // MARK: - the matrix

    private var hosts: [TimeZone] {
        [0, 8 * 60, -8 * 60, 5 * 60 + 45, 12 * 60, -12 * 60].map { TimeZone(secondsFromGMT: $0 * 60)! }
    }

    private func cells() -> [Cell] {
        var cells: [Cell] = []
        for host in hosts {
            let offset = TimeInterval(host.secondsFromGMT())
            for step in [day, 7 * day] {
                for hourOfDay in [6, 22] {
                    var moves: [TimeInterval] = []
                    for move in [0, step, -step, 2 * step, -2 * step, day - offset, -offset, offset, 3 * hour] where !moves.contains(move) {
                        moves.append(move)
                    }
                    for edited in [0, 1, 2, 4] {
                        for move in moves {
                            let probe = Cell(host: host, step: step, hourOfDay: hourOfDay, edited: edited, move: move, deleted: [], route: .seriesObject)
                            let original = original(probe)
                            let moved = original.map { $0.addingTimeInterval(move) }
                            // The slots either reading of the edited `/RID=` names.
                            let digits = original[edited].addingTimeInterval(offset)
                            let named = moved.indices.filter { index in
                                index != edited && (UndoPostState.sameInstant(moved[index], original[edited])
                                                    || UndoPostState.sameInstant(moved[index], digits))
                            }
                            var deletions: [[Int]] = [[]]
                            if edited != 0 { deletions.append([0]) }
                            for index in named {
                                deletions.append([index])
                                if edited != 0, index != 0 { deletions.append([0, index]) }
                            }
                            if edited != 3 { deletions.append([3]) }
                            var seen: [[Int]] = []
                            for deleted in deletions where !seen.contains(deleted) {
                                seen.append(deleted)
                                for route in [Route.seriesObject, .standIn(.nothing), .standIn(.earlier)] {
                                    for kind in [RID.floating, .zoned] {
                                        cells.append(Cell(host: host, step: step, hourOfDay: hourOfDay, edited: edited, move: move,
                                                          deleted: deleted, route: route, rid: kind))
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        // J1 (verify round 3): the window edges, where a stale record's true slot is outside every window and
        // its wall-clock reading names a slot inside one, deleted on its own (`windowEdgeCells`).
        return cells + windowEdgeCells()
    }

    /// J1's two shapes in every host, at 06:00 and 22:00, on the three routes: (i) a young weekly series moved
    /// one week later, the 210th occurrence edited and the 209th deleted, the window ending between them;
    /// (ii) a series begun three years before the delete, moved one week earlier, the second occurrence
    /// edited and the third deleted, the window starting after the second's true slot.
    private func windowEdgeCells() -> [Cell] {
        var cells: [Cell] = []
        for host in hosts {
            for hourOfDay in [6, 22] {
                for route in [Route.seriesObject, .standIn(.nothing), .standIn(.earlier)] {
                    cells.append(Cell(host: host, step: 7 * day, hourOfDay: hourOfDay, edited: 209, move: 7 * day, deleted: [208],
                                      route: route, count: 280))
                    cells.append(Cell(host: host, step: 7 * day, hourOfDay: hourOfDay, edited: 1, move: -7 * day, deleted: [2],
                                      route: route, count: 5 * 52 + 20, yearsBefore: 3))
                }
            }
        }
        return cells
    }

    /// Every cell of the matrix. The counts are printed for the round's record.
    func testEveryCellIsRestoredAsOnMain() throws {
        Self.divergedFor659 = 0
        Self.strayCells = [:]
        var failures: [String] = []
        var kinds: [String: Int] = [:]
        var byRID: [String: Int] = [:]
        var mainDuplicates = 0
        var forecasts: [String: Int] = [:]
        // #560: the cells whose record collides with the first slot, by decision, `main`'s kind and the cell's shape.
        var collisionBy: [String: Int] = [:]
        var productionForecasts: [String: Int] = [:]
        var collisionLabels: [String] = []
        var endDatedLabels: [String] = []
        var endDatedRefusedMain: [String: Int] = [:]
        var standInForecasts: [String: Int] = [:]
        var standInAnswersQualified = 0
        // `main`'s rejected and duplicate cells by the edit's `/RID=` kind, the host at offset 0 or not, and
        // whether `main` applied the record (the shape the earlier rounds' 40 and 6 were counted in is
        // floating, offset not 0, applied).
        var rejectedBy: [String: Int] = [:]
        var duplicateBy: [String: Int] = [:]
        let all = cells()
        for cell in all {
            let run = try run(cell)
            kinds[run.kind.rawValue, default: 0] += 1
            byRID["\(cell.rid.rawValue) \(run.kind.rawValue)", default: 0] += 1
            failures += run.failures
            if run.mainDuplicate { mainDuplicates += 1 }
            let bucket = "\(cell.rid.rawValue) \(cell.host.secondsFromGMT() == 0 ? "offset0" : "offsetN") \(run.mainApplied ? "applied" : "notApplied")"
            if run.kind == .rejected { rejectedBy[bucket, default: 0] += 1 }
            if run.mainDuplicate { duplicateBy[bucket, default: 0] += 1 }
            if let forecast = run.forecast { forecasts[forecast ? "rulesAlone" : "none", default: 0] += 1 }
            if let forecast = run.productionForecast { productionForecasts[forecast, default: 0] += 1 }
            if let forecast = run.standInForecast { standInForecasts[forecast, default: 0] += 1 }
            if run.standInAnswerQualified { standInAnswersQualified += 1 }
            if let asBefore = run.endDatedMainAsBefore { endDatedRefusedMain[asBefore ? "main asBefore" : "main otherwise", default: 0] += 1 }
            if let endDated = run.endDatedDecision560, endDated != "none" {
                endDatedLabels.append("\(endDated) | \(run.label)")
                if endDated == "writeBack", cell.move <= 0 { failures.append("\(cell.label): #560 end-dated write-back on a move that is not later") }
            }
            if run.decision560 != "none" {
                collisionLabels.append("\(run.decision560) | \(run.label)")
                collisionBy["\(run.decision560), main \(run.kind.rawValue)", default: 0] += 1
                collisionBy["\(run.decision560), main \(run.kind.rawValue), \(cell.route.label)", default: 0] += 1
                collisionBy["\(run.decision560), \(cell.rid.rawValue) \(cell.route.label)", default: 0] += 1
                collisionBy["\(run.decision560), step \(Int(cell.step / day)) d move \(Int(cell.move / hour)) h edited \(cell.edited)", default: 0] += 1
                // Every write-back is a whole-series move later (by whole periods, or by a floating reading of them); a refusal for an
                // edit before the stand-in is also a move earlier (the first or second occurrence edited, its stale `/RID=` on the
                // stand-in's slot).
                if run.decision560 == "writeBack", cell.move <= 0 { failures.append("\(cell.label): #560 write-back on a move that is not later") }
            }
        }
        let redCells = Set(failures.map { $0.components(separatedBy: ": ")[0] }).count
        var failureKinds: [String: Int] = [:]
        for failure in failures { failureKinds[String(failure.components(separatedBy: ": ").dropFirst().joined(separator: ": ").prefix(60)), default: 0] += 1 }
        if !failureKinds.isEmpty { print("MATRIX failure kinds \(failureKinds.sorted { $0.key < $1.key })") }
        print("MATRIX cells \(all.count) main's kinds \(kinds.sorted { $0.key < $1.key }) main's duplicates \(mainDuplicates) red \(redCells)")
        print("MATRIX by rid \(byRID.sorted { $0.key < $1.key })")
        print("MATRIX forecasts \(forecasts.sorted { $0.key < $1.key })")
        print("MATRIX #560 collisions \(collisionBy.sorted { $0.key < $1.key }) production forecasts \(productionForecasts.sorted { $0.key < $1.key })")
        if ProcessInfo.processInfo.environment["MATRIX_PRINT_560_CELLS"] != nil {
            for label in collisionLabels.sorted() { print("MATRIX560CELL \(label)") }
            for label in endDatedLabels.sorted() { print("MATRIX560STANDIN \(label)") }
        }
        print("MATRIX #560 end-dated refused, main \(endDatedRefusedMain.sorted { $0.key < $1.key })")
        print("MATRIX #560 end-dated stand-in collisions \(endDatedLabels.count) stand-in forecasts \(standInForecasts.sorted { $0.key < $1.key }) stand-in answers qualified \(standInAnswersQualified)")
        print("MATRIX main rejected by \(rejectedBy.sorted { $0.key < $1.key }) duplicates by \(duplicateBy.sorted { $0.key < $1.key })")
        XCTAssertEqual(redCells, 0, failures.prefix(12).joined(separator: "\n"))
        print("MATRIX #659 cells whose count differs from main \(Self.divergedFor659)")
        // #659: the cells with a stale record at a later plain slot whose occurrence starts at an unaccounted slot.
        XCTAssertEqual(Self.divergedFor659, 1_980, "#659: the cells whose count alone differs from main")
        print("MATRIX #665 stray cells \(Self.strayCells.sorted { $0.key < $1.key })")
        // #665 (a): 380 cells hold a stray. In 168 the calendar is the calendar before the delete, where `main` lost the
        // edited occurrence; in 212 the series' first occurrence was edited or deleted on its own and is kept from the rule,
        // the anchor rule as on `main` (a stray is never written at the first slot, which is never unaccounted). None is applied otherwise.
        XCTAssertEqual(Self.strayCells, ["as before": 168, "first kept from the rule": 212])
        // #560 (strategy W): the cells whose production record collides with the series' first slot, each checked against
        // `main` and against the calendar before the delete above (`compare560`). 360 written back, every one through the
        // series object (whatever the route label says), a later move by whole periods (12 h and 36 h are a floating reading
        // of one period on a host at +12:00 or -12:00), and `main`'s calendar rejected in every one: production's calendar is
        // the calendar before the delete, with the colliding occurrence as a one-off at its start with its edit, where `main`
        // lost it; 180 of them have the fourth occurrence also deleted on its own, which stays deleted. 240 refuse, read
        // through a stand-in with a rule ending by count (every series of the matrix ends by count), nothing written; in 90 of
        // them (all in the model where a delete through a stand-in leaves the occurrences before it) `main` restored the
        // series as before, and in the other 150 `main`'s calendar is rejected. Whether that delete leaves them is not
        // measured (#662).
        XCTAssertEqual(collisionBy, [
                                     "refuse countRuleThroughStandIn, floating iCloud/leavesEarlier": 24,
                                     "refuse countRuleThroughStandIn, floating iCloud/leavesNothing": 24,
                                     "refuse countRuleThroughStandIn, main asBefore": 90,
                                     "refuse countRuleThroughStandIn, main asBefore, iCloud/leavesEarlier": 90,
                                     "refuse countRuleThroughStandIn, main rejected": 150,
                                     "refuse countRuleThroughStandIn, main rejected, iCloud/leavesEarlier": 30,
                                     "refuse countRuleThroughStandIn, main rejected, iCloud/leavesNothing": 120,
                                     "refuse countRuleThroughStandIn, step 1 d move -12 h edited 0": 8,
                                     "refuse countRuleThroughStandIn, step 1 d move -12 h edited 1": 4,
                                     "refuse countRuleThroughStandIn, step 1 d move -24 h edited 0": 56,
                                     "refuse countRuleThroughStandIn, step 1 d move -24 h edited 1": 28,
                                     "refuse countRuleThroughStandIn, step 1 d move 12 h edited 2": 4,
                                     "refuse countRuleThroughStandIn, step 1 d move 24 h edited 2": 28,
                                     "refuse countRuleThroughStandIn, step 7 d move -168 h edited 0": 56,
                                     "refuse countRuleThroughStandIn, step 7 d move -168 h edited 1": 28,
                                     "refuse countRuleThroughStandIn, step 7 d move 168 h edited 2": 28,
                                     "refuse countRuleThroughStandIn, zoned iCloud/leavesEarlier": 96,
                                     "refuse countRuleThroughStandIn, zoned iCloud/leavesNothing": 96,
                                     "writeBack, floating iCloud/leavesEarlier": 24,
                                     "writeBack, floating iCloud/leavesNothing": 24,
                                     "writeBack, floating object": 24,
                                     "writeBack, main rejected": 360,
                                     "writeBack, main rejected, iCloud/leavesEarlier": 120,
                                     "writeBack, main rejected, iCloud/leavesNothing": 120,
                                     "writeBack, main rejected, object": 120,
                                     "writeBack, step 1 d move 12 h edited 1": 12,
                                     "writeBack, step 1 d move 24 h edited 1": 84,
                                     "writeBack, step 1 d move 36 h edited 2": 12,
                                     "writeBack, step 1 d move 48 h edited 2": 84,
                                     "writeBack, step 7 d move 168 h edited 1": 84,
                                     "writeBack, step 7 d move 336 h edited 2": 84,
                                     "writeBack, zoned iCloud/leavesEarlier": 96,
                                     "writeBack, zoned iCloud/leavesNothing": 96,
                                     "writeBack, zoned object": 96])
        XCTAssertEqual(collisionLabels.sorted(), FloatingSeriesUndoMatrix560Cells.labels)
        // Production's own forecast (`SeriesDeleteAnchor.forecast`) in every cell whose delete has an anchor (not through a
        // stand-in), checked per cell against production's undo above: a collision forecast is the undo's own decision.
        XCTAssertEqual(productionForecasts, ["none": 5696, "count": 4584, "writeBack": 360])
        // The second pass over the stand-in cells, as series that end by an end date: 60 written back (the third occurrence edited,
        // a later move by one period), 180 refused for an edit before the stand-in; each forecast from the record without an
        // anchor (`RulesAloneOnUndo.forecast(for:anchor:viaStandIn:)`) as the undo decides; every other stand-in cell is as
        // on `main` in that pass.
        XCTAssertEqual(endDatedLabels.sorted(), FloatingSeriesUndoMatrix560StandInCells.labels)
        XCTAssertEqual(standInForecasts, ["none": 2492, "refuse editBeforeStandIn": 180, "writeBack": 60])
        // Verify r6 INFO 37: in the 180 refused cells of that pass, `main` restored the series as before in 90 (the model
        // where a delete through a stand-in leaves the occurrences before it) and did otherwise in 90.
        XCTAssertEqual(endDatedRefusedMain, ["main asBefore": 90, "main otherwise": 90])
        // Production's rules-alone answers through a stand-in in the first pass (no collision), compared with `main`'s after
        // the stand-in clause is mapped back (`asOnMain`): `main` says such a series' occurrences deleted on their own come
        // back; production says those before the stand-in stay deleted. These 1,428 answers differ from `main`'s in text only.
        XCTAssertEqual(standInAnswersQualified, 1428)
        // `main`'s own outcomes over the matrix, recorded on #539 (PR #558 fix round 4): a change of the
        // undo that moves a cell from one outcome to another shows here, and so does a change of the cells.
        XCTAssertEqual(all.count, 15696)
        XCTAssertEqual(kinds, ["notRestorable": 2324, "asBefore": 2234, "firstKeptFromRule": 660, "rulesAlone": 7646, "rejected": 2832])
        XCTAssertEqual(byRID, ["floating notRestorable": 1188, "floating asBefore": 746, "floating firstKeptFromRule": 260,
                               "floating rulesAlone": 5078, "floating rejected": 612,
                               "zoned notRestorable": 1136, "zoned asBefore": 1488, "zoned firstKeptFromRule": 400,
                               "zoned rulesAlone": 2568, "zoned rejected": 2220])
        // Of `main`'s rejected calendars, those with two events at one start (L12: counted by a check, not stated).
        XCTAssertEqual(mainDuplicates, 326)
        // Where the forecast can be read the planner's count agreed with `main`'s undo in every cell (checked per cell above).
        XCTAssertEqual(forecasts, ["none": 3264, "rulesAlone": 4752])
        XCTAssertEqual(rejectedBy, ["floating offsetN applied": 230, "floating offset0 applied": 382,
                                    "zoned offsetN applied": 1850, "zoned offset0 applied": 370])
        XCTAssertEqual(duplicateBy, ["floating offsetN applied": 6, "floating offset0 applied": 56,
                                     "zoned offsetN applied": 220, "zoned offset0 applied": 44])
    }

    // MARK: - named cells

    /// H1 (verify round 2, Codex): the second occurrence edited, the series moved one day later, the new
    /// first occurrence deleted on its own; the series object refreshes. As on `main`.
    // spec-example: undo-history-discard / H1
    func testH1IsRestoredAsOnMain() throws {
        let cell = Cell(host: TimeZone(secondsFromGMT: 8 * 3600)!, step: day, hourOfDay: 6, edited: 1, move: day, deleted: [0], route: .seriesObject)
        let result = try run(cell)
        XCTAssertNotEqual(result.kind, .notRestorable)
        XCTAssertNotEqual(result.kind, .noCapture)
        XCTAssertEqual(result.failures, [])
    }

    /// H4, H5: the first occurrence edited, the series moved one day earlier, the occurrence now on the second
    /// slot (the stale record's wall-clock reading) deleted on its own; the series object refreshes. As on
    /// `main`.
    func testH4IsRestoredAsOnMain() throws {
        let cell = Cell(host: TimeZone(secondsFromGMT: 8 * 3600)!, step: day, hourOfDay: 6, edited: 0, move: -day, deleted: [1], route: .seriesObject)
        let result = try run(cell)
        XCTAssertNotEqual(result.kind, .notRestorable)
        XCTAssertNotEqual(result.kind, .noCapture)
        XCTAssertEqual(result.failures, [])
    }

    /// The first occurrence edited, the series moved two days earlier, the slot the stale record's
    /// wall-clock reading names deleted on its own, through iCloud's stand-in. As on `main`.
    func testTheStandInRouteIsRestoredAsOnMain() throws {
        for leaves in [Leaves.nothing, .earlier] {
            let cell = Cell(host: TimeZone(secondsFromGMT: 8 * 3600)!, step: day, hourOfDay: 6, edited: 0, move: -2 * day, deleted: [2],
                            route: .standIn(leaves))
            XCTAssertEqual(try run(cell).failures, [], leaves.rawValue)
        }
    }

    /// J1 (verify round 3): a stale record whose true slot lies outside every window while its wall-clock
    /// reading names a slot inside one that was deleted on its own, both shapes. As on `main`.
    func testJ1IsRestoredAsOnMain() throws {
        for host in hosts where host.secondsFromGMT() != 0 {
            for route in [Route.seriesObject, .standIn(.nothing), .standIn(.earlier)] {
                let late = Cell(host: host, step: 7 * day, hourOfDay: 6, edited: 209, move: 7 * day, deleted: [208], route: route,
                                count: 280)
                let early = Cell(host: host, step: 7 * day, hourOfDay: 6, edited: 1, move: -7 * day, deleted: [2], route: route,
                                 count: 5 * 52 + 20, yearsBefore: 3)
                for cell in [late, early] {
                    XCTAssertEqual(try run(cell).failures, [], cell.label)
                }
            }
        }
    }

    /// A series begun five years before the delete, its first occurrence outside every window (#319), an
    /// occurrence edited while it had no time zone, not moved: as on `main`, the edit comes back only where
    /// its `/RID=` read as an instant is its slot (at offset 0), and with an edit made while the series had
    /// its zone (L1, L3) everywhere.
    func testASeriesBegunBeforeTheWindowIsRestoredAsOnMain() throws {
        for host in hosts {
            for kind in [RID.floating, .zoned] {
                let cell = Cell(host: host, step: 7 * day, hourOfDay: 6, edited: 5 * 52 + 2, move: 0, deleted: [5 * 52 + 4], route: .seriesObject,
                                rid: kind, count: 5 * 52 + 20, yearsBefore: 5)
                let run = try run(cell)
                XCTAssertEqual(run.failures, [], cell.label)
                let comesBack = kind == .zoned || host.secondsFromGMT() == 0
                XCTAssertEqual(run.kind, comesBack ? .asBefore : .rulesAlone, cell.label)
            }
        }
    }
}
