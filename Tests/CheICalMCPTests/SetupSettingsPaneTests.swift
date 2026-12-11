import XCTest
import EventKit
@testable import CheICalMCP

/// #622: the setup window's settings control. Each row whose entity is denied, write-only or in an
/// error state offers a control that opens that entity's own System Settings pane; before #622 one
/// button always opened the Calendars pane. Pure values only: no test calls `SetupModel.openSettings`
/// or `copyBinaryPath`, which would open System Settings and overwrite the clipboard on the machine
/// running the suite.
final class SetupSettingsPaneTests: XCTestCase {

    func testOnlyARowTheRequestCannotFixOffersTheSettingsPane() {
        XCTAssertTrue(SetupEntityState.denied.offersSettingsPane)
        XCTAssertTrue(SetupEntityState.writeOnly.offersSettingsPane)
        XCTAssertTrue(SetupEntityState.error("x").offersSettingsPane)
        XCTAssertFalse(SetupEntityState.granted.offersSettingsPane, "a granted row needs no settings control")
        XCTAssertFalse(SetupEntityState.notDetermined.offersSettingsPane, "Grant presents the dialog for an undetermined row")
    }

    func testEachEntityOpensItsOwnPane() {
        XCTAssertEqual(SetupSettingsPane.urlString(for: .reminder),
                       "x-apple.systempreferences:com.apple.preference.security?Privacy_Reminders")
        XCTAssertEqual(SetupSettingsPane.urlString(for: .event),
                       "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")
        XCTAssertNotNil(URL(string: SetupSettingsPane.urlString(for: .reminder)))
        XCTAssertNotNil(URL(string: SetupSettingsPane.urlString(for: .event)))
    }

    /// Reminders denied, Calendar granted (the case #622 reports): only the Reminders row offers the
    /// control, and it opens the Reminders pane.
    func testRemindersDeniedCalendarGrantedPointsAtTheRemindersPane() {
        let rows: [(EKEntityType, SetupEntityState)] = [(.event, .granted), (.reminder, .denied)]
        let offered = rows.filter { $0.1.offersSettingsPane }.map { SetupSettingsPane.urlString(for: $0.0) }
        XCTAssertEqual(offered, ["x-apple.systempreferences:com.apple.preference.security?Privacy_Reminders"])
    }

    /// #671: the summaries say the state only. A row shows the status of the process macOS checks for the
    /// run, which is not always CheICalMCP, so it names no control to use (before, the denied summary sent
    /// the reader to the row's Open System Settings button "to grant").
    func testTheDeniedSummaryNamesTheRowsOwnControl() {
        XCTAssertEqual(SetupEntityState.denied.summary, "denied or restricted")
        XCTAssertEqual(SetupEntityState.notDetermined.summary, "not yet determined")
        XCTAssertEqual(SetupEntityState.writeOnly.summary, "write-only (partial)")
        XCTAssertEqual(SetupEntityState.granted.summary, "full access granted")
        XCTAssertFalse(SetupEntityState.denied.summary.contains("below"))
    }
}
