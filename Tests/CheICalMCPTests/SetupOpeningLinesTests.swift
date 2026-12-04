import XCTest
@testable import CheICalMCP

/// #622 / #625: the lines `--setup` prints before it branches. The non-interactive path requests nothing (#143):
/// it reports each entity's status, and since #625 its two lines say so and how to grant access (before, they
/// said it requests and that dialogs appear). The interactive path opens the setup window, which requests nothing until a Grant button is
/// clicked and ends when it is closed; the system dialog follows a click on a row not yet determined, and none
/// follows on a denied row (a write-only row was not measured).
final class SetupOpeningLinesTests: XCTestCase {

    func testTheNonInteractiveLinesSayNothingIsRequested() {
        XCTAssertEqual(SetupRunner.openingLines(nonInteractive: true), [
            "CheICalMCP Setup — non-interactive session: reporting Calendar & Reminders access; nothing is requested.",
            "(No permission dialog can appear here. To grant access, run this same binary with --setup from Terminal.app in this user's logged-in desktop session on the Mac; in the window that opens, click Grant for an entity not yet decided. For one that is denied or write-only, its Open System Settings button only opens the System Settings pane, where access is switched on or upgraded to full access (unless a policy restricts it).)",
        ])
    }

    /// #625 (maintainer decision): the non-interactive path sends no request and shows no dialog, so its
    /// lines say that, and say what to do instead: run `--setup` in Terminal on the Mac, then Grant for an entity
    /// not yet decided, or the row's Open System Settings button for a denied or write-only one (Grant gives no
    /// dialog after a denial).
    func testTheNonInteractiveLinesClaimNoRequestAndSayHowToGrant() {
        let text = SetupRunner.openingLines(nonInteractive: true).joined(separator: "\n")
        XCTAssertFalse(text.contains("Requesting"))
        XCTAssertFalse(text.contains("This triggers"))
        XCTAssertFalse(text.contains("dialogs for this binary"))
        for phrase in ["nothing is requested", "No permission dialog can appear here",
                       "run this same binary with --setup from Terminal.app in this user's logged-in desktop session on the Mac",
                       "click Grant for an entity not yet decided",
                       "its Open System Settings button only opens the System Settings pane",
                       "where access is switched on or upgraded to full access (unless a policy restricts it)"] {
            XCTAssertEqual(text.components(separatedBy: phrase).count - 1, 1, phrase)
        }
    }

    func testTheInteractiveLinesDescribeTheWindow() {
        XCTAssertEqual(SetupRunner.openingLines(nonInteractive: false), [
            "CheICalMCP Setup — opening the setup window...",
            "(Nothing is requested until you click a Grant button there; macOS shows its permission dialog for a row that is not yet determined, and a denied row gets none and has its own Open System Settings button. Close the window to finish.)",
        ])
    }

    func testTheInteractiveLinesClaimNoRequestOfTheirOwn() {
        let text = SetupRunner.openingLines(nonInteractive: false).joined(separator: "\n")
        XCTAssertFalse(text.contains("Requesting"))
        XCTAssertFalse(text.contains("This triggers"))
    }

    /// #625: a denied or restricted row also shows a Grant button, and macOS shows no dialog after a
    /// denial; when the re-exec does not happen the grant is recorded for the host, which the line after
    /// these says. So the line says a row not yet determined gets the dialog and a denied row gets none,
    /// says nothing about a write-only row (not measured), and names no binary.
    func testTheInteractiveLinesMakeNoClaimForAWriteOnlyRow() {
        let text = SetupRunner.openingLines(nonInteractive: false).joined(separator: "\n")
        XCTAssertFalse(text.contains("for this binary"))
        XCTAssertFalse(text.contains("macOS then shows its permission dialog"))
        // What a Grant click on a write-only row does was not measured, so the line makes no claim about it
        // either way (an "only" would say that row gets no dialog).
        XCTAssertFalse(text.contains("only for a row"))
        XCTAssertFalse(text.contains("write-only"))
        XCTAssertEqual(text.components(separatedBy: "macOS shows its permission dialog for a row that is not yet determined").count - 1, 1)
        XCTAssertEqual(text.components(separatedBy: "a denied row gets none and has its own Open System Settings button").count - 1, 1)
    }
}
