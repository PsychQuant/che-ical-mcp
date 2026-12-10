import EventKit
import XCTest
@testable import CheICalMCP

/// #553: in a timed series with no time zone, the `/RID=` of an occurrence edited while it had none is the
/// slot's wall-clock time written as UTC (#539). Read as an instant it falls where the rule gives none on a
/// host not at UTC offset 0, so the #503 check cannot tell and refuses. The refusal stays (Choice Default
/// Record on #553's Diagnosis); it now names that cause when every off-rule slot is such an occurrence.
/// Pure: the zones are injected, so these run the same under any `TZ`.
/// spec-example: deleted-occurrence-check / the cause by host and listing
final class DeletedOccurrenceTwoReadingsTests: XCTestCase {
    private let utc = TimeZone(identifier: "UTC")!

    private func date(_ text: String, in zone: TimeZone) -> Date {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = zone
        formatter.formatOptions = [.withFullDate, .withTime, .withColonSeparatorInTime, .withDashSeparatorInDate]
        return formatter.date(from: text)!
    }

    private func weekly(count: Int) -> DeletedOccurrenceCheck.Rule {
        .init(frequency: .weekly, interval: 1, daysOfWeek: [], daysOfMonth: [], endDate: nil, occurrenceCount: count, hasOtherParts: false)
    }

    /// The issue's series: weekly at 20:00 with no zone, six occurrences, read on a host in `zone`; the
    /// occurrences at `editedIndexes` were edited while it had no zone, so their `/RID=` digits are 20:00 UTC
    /// of their day. Returns the verdict inputs as `deletedOccurrenceVerdict` builds them.
    private struct Shape {
        let firstStart: Date
        let observed: [Date]
        let twoReadings: [Date]
        let scannedTo: Date
        let calendar: Calendar
    }

    private func floatingSeries(host zone: TimeZone, first: String = "2026-12-03T20:00:00", editedIndexes: [Int]) -> Shape {
        let calendar = Calendar.gregorian(in: zone)
        let firstStart = date(first, in: zone)
        let scannedTo = calendar.date(byAdding: .year, value: 1, to: firstStart)!
        let slots = DeletedOccurrenceCheck.expectedSlots(of: weekly(count: 6), firstStart: firstStart, until: scannedTo, calendar: calendar)!
        var observed: [Date] = []
        var twoReadings: [Date] = []
        for (index, slot) in slots.enumerated() {
            guard editedIndexes.contains(index) else { observed.append(slot); continue }
            // The digits: the slot's wall-clock time written as UTC.
            let wall = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: slot)
            let digits = Calendar.gregorian(in: utc).date(from: wall)!
            observed.append(digits)
            if UndoPostState.wallClockReading(ofRID: digits, isAllDay: false, zone: zone) != nil { twoReadings.append(digits) }
        }
        return Shape(firstStart: firstStart, observed: observed, twoReadings: twoReadings, scannedTo: scannedTo, calendar: calendar)
    }

    private func verdict(_ shape: Shape, twoReadings: [Date]? = nil) -> DeletedOccurrenceCheck.Verdict {
        DeletedOccurrenceCheck.verdict(
            rules: [weekly(count: 6)], firstStart: shape.firstStart, observedSlots: shape.observed, uneditedSlots: shape.observed,
            slotsTrusted: true, changesAllDay: false, reachedFrom: nil, scannedTo: shape.scannedTo, coversWholeSeries: true,
            calendar: shape.calendar, twoReadings: twoReadings ?? shape.twoReadings)
    }

    private func verdictOnMain(_ shape: Shape) -> DeletedOccurrenceCheck.Verdict {
        DeletedOccurrenceCheck.verdictOnMain(
            rules: [weekly(count: 6)], firstStart: shape.firstStart, observedSlots: shape.observed, uneditedSlots: shape.observed,
            slotsTrusted: true, changesAllDay: false, reachedFrom: nil, scannedTo: shape.scannedTo, coversWholeSeries: true,
            calendar: shape.calendar)
    }

    // MARK: - The cause

    /// The issue's measured shape on a host at +08:00: the 2026-12-17 and 2026-12-31 occurrences edited.
    func testAFloatingSeriesWithEditedOccurrencesIsRefusedForTheTwoReadings() {
        let shape = floatingSeries(host: TimeZone(identifier: "Asia/Taipei")!, editedIndexes: [2, 4])
        XCTAssertEqual(shape.twoReadings.count, 2)
        XCTAssertEqual(verdict(shape), .unknown(.editedSlotTwoReadings))
        XCTAssertEqual(verdictOnMain(shape), .unknown(.listedOffRule), "main refused it too, with the general cause")
    }

    /// West of UTC and across a daylight-saving change (2027-03-14 in Los Angeles), the same.
    func testWestOfUTCAcrossDaylightSavingTheSame() {
        let shape = floatingSeries(host: TimeZone(identifier: "America/Los_Angeles")!, first: "2027-02-25T20:00:00", editedIndexes: [1, 3])
        XCTAssertEqual(shape.twoReadings.count, 2)
        XCTAssertEqual(verdict(shape), .unknown(.editedSlotTwoReadings))
        XCTAssertEqual(verdictOnMain(shape), .unknown(.listedOffRule))
    }

    /// On a host at UTC offset 0 the two readings are one instant: nothing reads two ways, and the verdict
    /// is main's (here none: every slot is held). That this same series passes there is #645.
    func testAtUTCNothingReadsTwoWaysAndTheVerdictIsMains() {
        let shape = floatingSeries(host: utc, editedIndexes: [2, 4])
        XCTAssertTrue(shape.twoReadings.isEmpty)
        XCTAssertEqual(verdict(shape), .none)
        XCTAssertEqual(verdictOnMain(shape), .none)
    }

    /// An off-rule slot that does not read two ways keeps main's cause, even beside one that does.
    func testAnotherOffRuleSlotKeepsTheGeneralCause() {
        let shape = floatingSeries(host: TimeZone(identifier: "Asia/Taipei")!, editedIndexes: [2])
        let stray = shape.firstStart.addingTimeInterval(3 * 86_400)   // a Sunday, which the rule does not give
        let mixed = Shape(firstStart: shape.firstStart, observed: shape.observed + [stray], twoReadings: shape.twoReadings,
                          scannedTo: shape.scannedTo, calendar: shape.calendar)
        XCTAssertEqual(verdict(mixed), .unknown(.listedOffRule))
        XCTAssertEqual(verdict(shape, twoReadings: []), .unknown(.listedOffRule), "without the readings, main's cause")
        // A listed slot the off-rule test does not compare (before the first start) is no other cause.
        let early = Shape(firstStart: shape.firstStart, observed: shape.observed + [shape.firstStart.addingTimeInterval(-86_400)],
                          twoReadings: shape.twoReadings, scannedTo: shape.scannedTo, calendar: shape.calendar)
        XCTAssertEqual(verdict(early), .unknown(.editedSlotTwoReadings))
    }

    /// A reading that is on the rule changes nothing: the cause is chosen only where main already refuses.
    func testReadingsOnTheRuleChangeNothing() {
        let shape = floatingSeries(host: TimeZone(identifier: "Asia/Taipei")!, editedIndexes: [])
        XCTAssertEqual(verdict(shape, twoReadings: [shape.observed[1]]), .none)
        let gone = Shape(firstStart: shape.firstStart, observed: Array(shape.observed.dropLast(2)) + [shape.observed[5]],
                         twoReadings: [], scannedTo: shape.scannedTo, calendar: shape.calendar)
        XCTAssertEqual(verdict(gone, twoReadings: [shape.observed[1]]), verdictOnMain(gone))
        XCTAssertEqual(verdictOnMain(gone), .deleted(blocked: nil))
    }

    // MARK: - The text

    /// The clause reads after "this check cannot rule one out:" in the three refusals that carry it, and
    /// says neither that the series is refused on every host nor that it could be given a zone.
    func testTheCauseTextIsTrueInItsThreeFrames() {
        let cause = DeletedOccurrenceCheck.unknownCause(.editedSlotTwoReadings)
        XCTAssertEqual(cause, DeletedOccurrenceCheck.editedSlotTwoReadingsText)
        XCTAssertTrue(cause.contains("in a series with no time zone"))
        XCTAssertTrue(cause.contains("the slot's wall-clock time written as UTC"))
        XCTAssertTrue(cause.contains("read as an instant it falls where the rule gives none"))
        XCTAssertTrue(cause.contains("(#539, #553)"))
        XCTAssertNotEqual(cause, DeletedOccurrenceCheck.unknownCause(.listedOffRule))
        let frames = [DeletedOccurrenceCheck.unknownReason(.editedSlotTwoReadings),
                      DeletedOccurrenceCheck.accountMoveReason(.unknown(.editedSlotTwoReadings)),
                      DeletedOccurrenceCheck.undoAccountMoveReason(.unknown(.editedSlotTwoReadings), title: "x")]
        for frame in frames {
            XCTAssertTrue(frame.contains("this check cannot rule one out: " + cause), frame)
            XCTAssertFalse(frame.contains("falls where the rule gives none."), "the general cause is not added: \(frame)")
        }
        XCTAssertTrue(frames[0].hasSuffix("Nothing was written."))
        XCTAssertFalse(cause.contains("every host"))
        XCTAssertFalse(cause.lowercased().contains("can be given"))
    }
}

/// #553: the documents say the refusal names the cause and that which calls are refused did not change; each
/// phrase once in its document.
final class DeletedOccurrenceTwoReadingsDocsTests: XCTestCase {
    private func repoFile(_ relative: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(relative), encoding: .utf8)
    }

    private func assertOnce(_ phrases: [String], in relative: String, file: StaticString = #filePath, line: UInt = #line) throws {
        let text = try repoFile(relative)
        for phrase in phrases {
            XCTAssertEqual(text.components(separatedBy: phrase).count - 1, 1, "\(relative): \(phrase)", file: file, line: line)
        }
    }

    func testTheDocumentsSayTheRefusalNamesTheCause() throws {
        try assertOnce(["The refusal names that cause: read as an instant, such an occurrence's RID falls where the rule gives none",
                        "which calls are refused did not change."], in: "README.md")
        try assertOnce(["拒絕訊息寫明這個原因：這種場次的 RID 讀成時刻時落在規則沒有的時段", "哪些呼叫會被拒絕沒有改變。"], in: "README_zh-TW.md")
        try assertOnce(["**The #503 refusal names the cause on a floating series with an edited occurrence** (#553)",
                        "Which calls are refused does not change (a generated grid of 4,000 calls",
                        "a Mac at UTC offset 0, where the check does not refuse it, is #645."], in: "CHANGELOG.md")
        try assertOnce(["differ from the intended instant, and the refusal names that cause."], in: "Sources/CheICalMCP/Server.swift")
        try assertOnce(["## Release gate：浮動系列的修改場次讓 #503 拒絕時寫明原因（#553）", "這一格**沒有跑過，不擋 tag**",
                        // #667 verify round 1: the offset at the time the edited occurrence's digits give, as the #549 gate says.
                        "這台 Mac 在第 3 場 `/RID=` 數字給的時刻與 UTC 的時差為 0（不在夏令時間切換時）時，同樣的寫入不會被這個檢查拒絕（#645）"], in: ".claude/rules/mcp-binary-version-testing.md")
        let rules = try String(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent(".claude/rules/mcp-binary-version-testing.md"), encoding: .utf8)
        let gate553 = try XCTUnwrap(DocSections.section(of: rules, heading: "## Release gate：浮動系列的修改場次讓 #503 拒絕時寫明原因（#553）"))
        XCTAssertFalse(gate553.contains("在時差為 0 的 Mac 上同樣的寫入"))
    }
}
