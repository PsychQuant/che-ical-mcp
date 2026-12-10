import XCTest
@testable import CheICalMCP

/// #560 fix round 4: the answer when a whole-series delete's undo applies none of the recorded exceptions. A series
/// recreated from a stand-in (#326: the delete reached it through its first remaining occurrence) starts at that
/// occurrence, so an occurrence deleted on its own before it does not come back; the answer says so, for a single undo
/// and in a batch. A series recreated through its own object keeps the sentence it had on `main`.
final class StandInRulesAloneTextTests: XCTestCase {
    private let seriesObjectSentence = "Restored from the series rules alone: the recorded exceptions did not match the occurrences of the recreated series, so none was applied (an occurrence deleted on its own earlier comes back, one edited on its own comes back without its edit)"
    private let standInSentence = "Restored from the series rules alone: the recorded exceptions did not match the occurrences of the recreated series, so none was applied (the series was recreated from its first remaining occurrence: an occurrence deleted on its own earlier comes back where the recreated rule gives its slot, those before the first remaining occurrence stay deleted, and one edited on its own comes back without its edit)"

    private func outcome(standIn: Bool) -> SeriesExceptionsRestorer.Outcome {
        var outcome = SeriesExceptionsRestorer.Outcome(stayedDeleted: 0, oneOffs: 0, notApplied: true)
        outcome.recreatedFromStandIn = standIn
        return outcome
    }

    // spec-example: undo-history-discard / the rules-alone answer names a stand-in
    func testTheSingleAnswerSaysWhatComesBackOnEachRoute() {
        XCTAssertEqual(UndoOperation.seriesExceptionsRestoredNote(outcome(standIn: false)), seriesObjectSentence)
        XCTAssertEqual(UndoOperation.seriesExceptionsRestoredNote(outcome(standIn: true)), standInSentence)
    }

    // spec-example: undo-history-discard / the rules-alone answer names a stand-in
    func testTheBatchAnswerSaysWhatComesBackOnEachRoute() throws {
        let object = try XCTUnwrap(UndoOperation.batchLossNote(events: [.seriesWithExceptions(outcome(standIn: false))]))
        XCTAssertEqual(object, "1 series was restored from its rules alone: its recorded exceptions did not match the occurrences of the recreated series, so none was applied (an occurrence deleted on its own earlier comes back, one edited on its own comes back without its edit)")
        let standIn = try XCTUnwrap(UndoOperation.batchLossNote(events: [.seriesWithExceptions(outcome(standIn: true))]))
        XCTAssertEqual(standIn, "1 series was restored from its rules alone: its recorded exceptions did not match the occurrences of the recreated series, so none was applied (it was recreated from its first remaining occurrence: an occurrence deleted on its own earlier comes back where the recreated rule gives its slot, those before the first remaining occurrence stay deleted, and one edited on its own comes back without its edit)")
        let both = try XCTUnwrap(UndoOperation.batchLossNote(events: [.seriesWithExceptions(outcome(standIn: false)),
                                                                      .seriesWithExceptions(outcome(standIn: true)),
                                                                      .seriesWithExceptions(outcome(standIn: true))]))
        XCTAssertEqual(both, "1 series was restored from its rules alone: its recorded exceptions did not match the occurrences of the recreated series, so none was applied (an occurrence deleted on its own earlier comes back, one edited on its own comes back without its edit). 2 series were restored from their rules alone: their recorded exceptions did not match the occurrences of the recreated series, so none was applied (each was recreated from its first remaining occurrence: an occurrence deleted on its own earlier comes back where the recreated rule gives its slot, those before the first remaining occurrence stay deleted, and one edited on its own comes back without its edit)")
    }
}
