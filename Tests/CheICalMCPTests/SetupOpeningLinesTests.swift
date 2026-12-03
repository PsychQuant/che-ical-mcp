import XCTest
@testable import CheICalMCP

/// #622 / #625: the lines `--setup` prints before it branches. The non-interactive path requests nothing (#143):
/// it reports each entity's status, and keeps the two lines it has printed since #13 although they say it
/// requests. The interactive path opens the setup window, which requests nothing until a Grant button is
/// clicked and ends when it is closed; the system dialog follows a click only on a row not yet determined.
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
            "(Nothing is requested until you click a Grant button there; macOS shows its permission dialog only for a row that is not yet determined, and a denied row has its own Open System Settings button. Close the window to finish.)",
        ])
    }

    func testTheInteractiveLinesClaimNoRequestOfTheirOwn() {
        let text = SetupRunner.openingLines(nonInteractive: false).joined(separator: "\n")
        XCTAssertFalse(text.contains("Requesting"))
        XCTAssertFalse(text.contains("This triggers"))
    }

    /// #625: a denied or restricted row also shows a Grant button, and macOS shows no dialog after a
    /// denial; when the re-exec does not happen the grant is recorded for the host, which the line after
    /// these says. So the line claims a dialog for a row not yet determined only, and names no binary.
    func testTheInteractiveLinesClaimADialogOnlyForAnUndecidedRow() {
        let text = SetupRunner.openingLines(nonInteractive: false).joined(separator: "\n")
        XCTAssertFalse(text.contains("for this binary"))
        XCTAssertFalse(text.contains("macOS then shows its permission dialog"))
        XCTAssertEqual(text.components(separatedBy: "only for a row that is not yet determined").count - 1, 1)
        XCTAssertEqual(text.components(separatedBy: "a denied row has its own Open System Settings button").count - 1, 1)
    }
}
