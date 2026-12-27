import EventKit
import Foundation

/// #530: the account (`EKSource`) `create_calendar` puts a new calendar or reminder list into when the
/// call names one. Pure functions over any item type, so the choice is tested without a store.
///
/// What accounts accept, as measured on one Mac (2026-12-27): iCloud and one Exchange account take both
/// kinds; another Exchange account takes lists and refuses event calendars (EKErrorDomain 25); a Google
/// account and two other CalDAV accounts refuse event calendars (17) and lists (24) at the save. What was
/// made was read back in its account 5 seconds later. On My Mac: not measured.
enum CalendarAccount {
    /// The one account titled `named`: exactly, or ignoring case when none is titled exactly so, as
    /// `CalendarNameMatch` compares titles. Two accounts can share a title, and one of them may hold
    /// nothing of the kind, so accounts that hold a calendar of the kind are preferred then.
    static func one<Account>(named: String, among accounts: [Account], title: (Account) -> String,
                             holdsKind: (Account) -> Bool) throws -> Account {
        let matches = CalendarNameMatch.matching(accounts, name: named, source: nil, title: title, sourceTitle: { _ in "" })
        // An empty value names no account, also when an account has an empty title.
        guard !named.isEmpty, let first = matches.first else { throw EventKitError.accountNotFound }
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

    /// Whether a new store shows the calendar in the account it was put into, after a save that did not
    /// throw. Anything else, an unreadable store included, is not answered as created.
    static func confirm(_ found: NewObjectSave.Found?) throws {
        switch found {
        case .saved?: return
        case .differs(let fields)? where !fields.contains("account"): return
        default: throw EventKitError.accountCreateUnconfirmed
        }
    }

    /// The explained form of a refusal that is about the account, nil for any other error.
    static func refusal(_ error: Error, kind: EKEntityType) -> EventKitError? {
        let error = error as NSError
        guard error.domain == EKErrorDomain else { return nil }
        let codes: [EKError.Code] = [.sourceDoesNotAllowCalendarAddDelete, kind == .event ? .sourceDoesNotAllowEvents : .sourceDoesNotAllowReminders]
        return codes.contains { $0.rawValue == error.code } ? .accountTakesNoNewCalendar(isList: kind == .reminder, code: error.code) : nil
    }
}
