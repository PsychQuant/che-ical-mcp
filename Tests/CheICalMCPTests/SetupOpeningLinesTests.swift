import XCTest
@testable import CheICalMCP

/// #622: the lines `--setup` prints before it branches. The non-interactive path requests both
/// permissions itself and keeps the lines it has printed since #13; the interactive path opens the
/// setup window, which requests nothing until a Grant button is clicked and ends when it is closed.
final class SetupOpeningLinesTests: XCTestCase {

    func testTheNonInteractiveLinesAreUnchanged() {
        XCTAssertEqual(SetupRunner.openingLines(nonInteractive: true), [
            "CheICalMCP Setup — Requesting Calendar & Reminders permissions...",
            "(This triggers macOS TCC permission dialogs for this binary)",
        ])
    }

    func testTheInteractiveLinesDescribeTheWindow() {
        XCTAssertEqual(SetupRunner.openingLines(nonInteractive: false), [
            "CheICalMCP Setup — opening the setup window...",
            "(Nothing is requested until you click a Grant button there; macOS then shows its permission dialog for this binary. Close the window to finish.)",
        ])
    }

    func testTheInteractiveLinesClaimNoRequestOfTheirOwn() {
        let text = SetupRunner.openingLines(nonInteractive: false).joined(separator: "\n")
        XCTAssertFalse(text.contains("Requesting"))
        XCTAssertFalse(text.contains("This triggers"))
    }
}
