import EventKit
import XCTest
@testable import CheICalMCP

/// #530: which account `create_calendar` puts a new calendar or list into, what counts as already
/// existing there, and which EventKit refusals are explained. `createCalendar` runs against the
/// store, so its use of these is pinned in source (`CalendarUndoRecordWiringTests`).
final class CalendarAccountTests: XCTestCase {
    private struct Account: Equatable { let number: Int, title: String, holds: Bool }

    private func choose(_ named: String, _ accounts: [Account]) -> Result<Int, Error> {
        Result { try CalendarAccount.one(named: named, among: accounts, title: { $0.title }, holdsKind: { $0.holds }).number }
    }

    /// spectra-scenario: calendar-resolution / The account is chosen by its title / which account a value selects
    func testWhichAccountAValueSelects() throws {
        let icloud = Account(number: 1, title: "iCloud", holds: true), google = Account(number: 2, title: "Google", holds: true)
        XCTAssertEqual(try choose("iCloud", [icloud, google]).get(), 1)
        XCTAssertEqual(try choose("icloud", [icloud, google]).get(), 1)
        XCTAssertEqual(try choose("Work", [Account(number: 1, title: "work", holds: true), Account(number: 2, title: "Work", holds: true)]).get(), 2)
        XCTAssertEqual(try choose("Google", [google, Account(number: 3, title: "Google", holds: false)]).get(), 2)
        let refusals: [(String, [Account], String)] = [
            ("Exchange", [icloud, google], "No account matches calendar_source"),
            ("", [icloud], "No account matches calendar_source"),
            ("", [icloud, Account(number: 4, title: "", holds: true)], "No account matches calendar_source"),
            ("Google", [google, Account(number: 3, title: "Google", holds: true)], "2 accounts match calendar_source"),
            ("Google", [Account(number: 2, title: "Google", holds: false), Account(number: 3, title: "Google", holds: false)], "2 accounts match calendar_source"),
        ]
        for (named, accounts, phrase) in refusals {
            guard case .failure(let error) = choose(named, accounts) else { XCTFail("\(named) was taken"); continue }
            XCTAssertTrue(error is EventKitError)
            let text = error.localizedDescription
            XCTAssertTrue(text.contains(phrase), text)
            XCTAssertTrue(text.contains("Nothing was created"), text)
            for account in accounts where !account.title.isEmpty { XCTAssertFalse(text.contains(account.title), "an account title is not named: \(text)") }
        }
    }

    /// spectra-scenario: calendar-resolution / The same title exists in another account / where a title counts as existing
    func testWhereATitleCountsAsExisting() {
        let rows: [(heldBy: String, asked: String?, exists: Bool)] = [("Google", "iCloud", false), ("iCloud", "iCloud", true), ("Google", nil, true)]
        for row in rows {
            let calendars = [(title: "A", account: row.heldBy)]
            let found = CalendarAccount.existing(calendars, title: "A", account: row.asked, titleOf: { $0.title }, accountOf: { $0.account })
            XCTAssertEqual(found != nil, row.exists, "\(row)")
            XCTAssertNil(CalendarAccount.existing(calendars, title: "B", account: row.asked, titleOf: { $0.title }, accountOf: { $0.account }))
        }
    }

    /// spectra-scenario: calendar-resolution / The save reports no error and the calendar is not there / what is answered as created
    func testWhatIsAnsweredAsCreated() {
        let rows: [(NewObjectSave.Found?, Bool)] = [(.saved, true), (.differs(["title"]), true), (.absent, false),
                                                    (.differs(["account"]), false), (.differs(["account", "title"]), false), (nil, false)]
        for (found, created) in rows {
            do {
                try CalendarAccount.confirm(found)
                XCTAssertTrue(created, "\(String(describing: found))")
            } catch {
                XCTAssertFalse(created, "\(String(describing: found))")
                XCTAssertTrue(error.localizedDescription.contains("Look at list_calendars before trying again"))
            }
        }
    }

    /// The kinds and the domain; the answers are tested in `CalendarWriteHandlerTests`.
    func testWhichRefusalsAreAboutTheAccount() throws {
        func explained(_ code: Int, _ kind: EKEntityType, domain: String = EKErrorDomain) -> String? {
            CalendarAccount.refusal(NSError(domain: domain, code: code), kind: kind)?.localizedDescription
        }
        let calendar = try XCTUnwrap(explained(17, .event)), list = try XCTUnwrap(explained(24, .reminder))
        XCTAssertTrue(calendar.contains("does not accept a new calendar"), calendar)
        XCTAssertTrue(calendar.contains("eventkit_error_17"), calendar)
        XCTAssertTrue(list.contains("does not accept a new reminder list"), list)
        XCTAssertTrue(list.contains("eventkit_error_24"), list)
        for text in [calendar, list] { XCTAssertTrue(text.contains("the save was refused"), text) }
        XCTAssertNotNil(explained(17, .reminder), "an account that takes neither")
        XCTAssertNotNil(explained(25, .event), "an account that holds no events")
        for code in [0, 1, 6, 14, 16, 18] { XCTAssertNil(explained(code, .reminder), "\(code)") }
        XCTAssertNil(explained(17, .event, domain: "EKCADErrorDomain"))
    }
}
