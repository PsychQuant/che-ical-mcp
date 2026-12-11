import XCTest
@testable import CheICalMCP

/// #622 / #625 / #671: the lines `--setup` prints before it branches. The non-interactive path requests
/// nothing (#143) and reports each entity's status; the interactive path opens the setup window, which
/// requests nothing until a Grant button is clicked. Since #671 both say that and link to the
/// grant-attribution reference for what to do; they name no click and no switch.
final class SetupOpeningLinesTests: XCTestCase {

    private let url = "https://github.com/PsychQuant/che-ical-mcp/blob/main/plugin/skills/troubleshoot-tcc/references/grant-attribution.md#4-giving-cheicalmcp-its-own-access"

    func testTheNonInteractiveLinesSayNothingIsRequested() {
        XCTAssertEqual(SetupRunner.openingLines(nonInteractive: true), [
            "CheICalMCP Setup — non-interactive session: reporting Calendar & Reminders access; nothing is requested.",
            "(No permission dialog can appear here. What to do: \(url))",
        ])
    }

    /// #625: the non-interactive path sends no request and shows no dialog, so its lines say that. #671: how
    /// to grant is the reference's, so the lines no longer say to run from Terminal.app and click Grant.
    func testTheNonInteractiveLinesClaimNoRequestAndSayHowToGrant() {
        let text = SetupRunner.openingLines(nonInteractive: true).joined(separator: "\n")
        XCTAssertFalse(text.contains("Requesting"))
        XCTAssertFalse(text.contains("This triggers"))
        XCTAssertFalse(text.contains("dialogs for this binary"))
        for phrase in ["nothing is requested", "No permission dialog can appear here", "What to do: \(url)"] {
            XCTAssertEqual(text.components(separatedBy: phrase).count - 1, 1, phrase)
        }
        for gone in ["click Grant", "Terminal.app", "Open System Settings", "switched on"] {
            XCTAssertFalse(text.contains(gone), gone)
        }
    }

    func testTheInteractiveLinesDescribeTheWindow() {
        XCTAssertEqual(SetupRunner.openingLines(nonInteractive: false), [
            "CheICalMCP Setup — opening the setup window...",
            "(Nothing is requested until a Grant button is clicked there. Before using the window, read the next line: \(url). Close the window to finish.)",
        ])
    }

    func testTheInteractiveLinesClaimNoRequestOfTheirOwn() {
        let text = SetupRunner.openingLines(nonInteractive: false).joined(separator: "\n")
        XCTAssertFalse(text.contains("Requesting"))
        XCTAssertFalse(text.contains("This triggers"))
    }

    /// The lines name no binary and make no claim about what a click does for a row in any state: the
    /// reference's table for the run's next line says what to do for each (#671).
    func testTheInteractiveLinesMakeNoClaimForAWriteOnlyRow() {
        let text = SetupRunner.openingLines(nonInteractive: false).joined(separator: "\n")
        XCTAssertFalse(text.contains("for this binary"))
        XCTAssertFalse(text.contains("macOS then shows its permission dialog"))
        XCTAssertFalse(text.contains("only for a row"))
        XCTAssertFalse(text.contains("write-only"))
        XCTAssertFalse(text.contains("a denied row"))
        XCTAssertEqual(text.components(separatedBy: "read the next line").count - 1, 1)
    }
}
