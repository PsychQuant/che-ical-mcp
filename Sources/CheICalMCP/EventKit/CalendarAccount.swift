import EventKit
import Foundation

/// #530: the account (`EKSource`) `create_calendar` puts a new calendar or reminder list into when the
/// call names one. Pure functions over any item type, so the choice is tested without a store.
///
/// What accounts accept, as measured in this repo: iCloud takes both; a Google account refuses a new
/// event calendar (EKErrorDomain 17) and a new list (24) at the save, and nothing is written later
/// (#294, `NewObjectSave`). Exchange, other CalDAV accounts and On My Mac: not measured.
enum CalendarAccount {
    /// The one account titled `named`: exactly, or ignoring case when none is titled exactly so, as
    /// `CalendarNameMatch` compares titles. Two accounts can share a title, and one of them may hold
    /// nothing of the kind, so accounts that hold a calendar of the kind are preferred then.
    static func one<Account>(named: String, among accounts: [Account], title: (Account) -> String,
                             holdsKind: (Account) -> Bool) throws -> Account {
        let matches = CalendarNameMatch.matching(accounts, name: named, source: nil, title: title, sourceTitle: { _ in "" })
        guard let first = matches.first else { throw EventKitError.accountNotFound }
        guard matches.count > 1 else { return first }
        let holding = matches.filter(holdsKind)
        guard holding.count == 1, let one = holding.first else { throw EventKitError.accountsShareTitle(count: matches.count) }
        return one
    }

    /// The calendar a create would repeat: the same title, and in the chosen account when one is given.
    static func existing<Item, ID: Equatable>(_ all: [Item], title: String, account: ID?, titleOf: (Item) -> String,
                                              accountOf: (Item) -> ID?) -> Item? {
        all.first { titleOf($0) == title && (account == nil || accountOf($0) == account) }
    }

    /// The explained form of a refusal that is about the account, nil for any other error.
    static func refusal(_ error: Error, kind: EKEntityType) -> EventKitError? {
        let error = error as NSError
        guard error.domain == EKErrorDomain else { return nil }
        let codes: [EKError.Code] = [.sourceDoesNotAllowCalendarAddDelete, kind == .event ? .sourceDoesNotAllowEvents : .sourceDoesNotAllowReminders]
        return codes.contains { $0.rawValue == error.code } ? .accountTakesNoNewCalendar(isList: kind == .reminder, code: error.code) : nil
    }
}
