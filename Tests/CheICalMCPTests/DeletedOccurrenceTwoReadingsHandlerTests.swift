import MCP
import XCTest
@testable import CheICalMCP

/// #553: the refusal that names the two readings reaches the client whole through the server's outer catch
/// (`EventKitErrorSanitizer`, the trusted path for `EventKitError`). The verdict itself needs a store
/// (`DeletedOccurrenceTwoReadingsTests`, `DeletedOccurrenceTwoReadingsWiringTests`); this drives the handler
/// with `CleanupHandlerTests`' fake, the one handler seam that throws a scripted error.
final class DeletedOccurrenceTwoReadingsHandlerTests: XCTestCase {
    private func responseText(for error: Error) async throws -> String {
        let fake = FakeEventKitManager()
        await fake.scriptListError(error)
        let server = try await TestServer.make(reminderCleanupSource: fake)
        let result = await server.handleToolCallForTesting(name: "cleanup_completed_reminders", arguments: [:])
        XCTAssertTrue(result.isError ?? false)
        guard case let .text(text, _, _) = result.content.first else { XCTFail("expected text"); return "" }
        return text
    }

    func testTheUpdateRefusalReachesTheClientWithItsCause() async throws {
        let reason = DeletedOccurrenceCheck.unknownReason(.editedSlotTwoReadings)
        let text = try await responseText(for: EventKitError.seriesWriteRefused(reason: reason))
        XCTAssertEqual(text, "Error: " + reason)
        XCTAssertTrue(text.contains(DeletedOccurrenceCheck.editedSlotTwoReadingsText))
    }

    func testTheAccountMoveRefusalReachesTheClientWithItsCause() async throws {
        let reason = DeletedOccurrenceCheck.accountMoveReason(.unknown(.editedSlotTwoReadings))
        let text = try await responseText(for: EventKitError.moveRefused(reason: reason))
        XCTAssertEqual(text, "Error: " + reason)
    }
}
