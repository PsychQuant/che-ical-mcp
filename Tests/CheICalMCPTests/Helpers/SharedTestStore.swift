import EventKit
import CheICalMCPObjCTestSupport
@testable import CheICalMCP

/// The one `EKEventStore` the test target builds for in-memory items (#283). Tests that only need an
/// in-memory `EKEvent`, `EKReminder` or `EKCalendar` (never fetched, saved or removed) build it on this
/// store.
///
/// Why one: EventKit refuses to create stores past a per-process limit ("too many EKEventStore
/// instances in this process", surfacing as `error_ekcaderrordomain_1021`), and the limit is not
/// documented. A `let store = EKEventStore()` instance property builds one store per test case
/// when XCTest assembles the suite, before any test runs, so the count grows with every test
/// method. Past the limit, a test that reaches the real store fails with 1021 instead of the error
/// it asserts, in a class unrelated to the cause (seen on PR #282's branch, 2026-10-07).
/// `SharedTestStoreTests` fails when any other test file builds a store.
///
/// #600 (PR #603 verify r2): it is a `GuardedTestStore`, whose every member that reads, writes,
/// commits or refreshes the store stops the test process (`LiveStoreGuard`) before calling
/// EventKit; building an item against it stays allowed.
enum SharedTestStore {
    static let store = GuardedTestStore()
}

/// #600: an `EKEventStore` that stops the test process before any member that reads, writes,
/// commits or refreshes the store, or asks for access, reaches EventKit (`LiveStoreGuardTests` pins
/// the list and the members deliberately left). Items are still built against it
/// (`EKEvent(eventStore:)`, `EKCalendar(for:eventStore:)`). Item-level methods (an item's `refresh()`
/// or `rollback()`) are not intercepted: they act on the item, not through these members.
final class GuardedTestStore: EKEventStore, @unchecked Sendable {
    override var sources: [EKSource] { LiveStoreGuard.check("GuardedTestStore.sources"); return super.sources }
    override func source(withIdentifier identifier: String) -> EKSource? {
        LiveStoreGuard.check("GuardedTestStore.source(withIdentifier:)"); return super.source(withIdentifier: identifier)
    }
    override func calendars(for entityType: EKEntityType) -> [EKCalendar] {
        LiveStoreGuard.check("GuardedTestStore.calendars(for:)"); return super.calendars(for: entityType)
    }
    override func calendar(withIdentifier identifier: String) -> EKCalendar? {
        LiveStoreGuard.check("GuardedTestStore.calendar(withIdentifier:)"); return super.calendar(withIdentifier: identifier)
    }
    override var defaultCalendarForNewEvents: EKCalendar? {
        LiveStoreGuard.check("GuardedTestStore.defaultCalendarForNewEvents"); return super.defaultCalendarForNewEvents
    }
    override func defaultCalendarForNewReminders() -> EKCalendar? {
        LiveStoreGuard.check("GuardedTestStore.defaultCalendarForNewReminders"); return super.defaultCalendarForNewReminders()
    }
    override func saveCalendar(_ calendar: EKCalendar, commit: Bool) throws {
        LiveStoreGuard.check("GuardedTestStore.saveCalendar"); try super.saveCalendar(calendar, commit: commit)
    }
    override func removeCalendar(_ calendar: EKCalendar, commit: Bool) throws {
        LiveStoreGuard.check("GuardedTestStore.removeCalendar"); try super.removeCalendar(calendar, commit: commit)
    }
    override func calendarItem(withIdentifier identifier: String) -> EKCalendarItem? {
        LiveStoreGuard.check("GuardedTestStore.calendarItem(withIdentifier:)"); return super.calendarItem(withIdentifier: identifier)
    }
    override func calendarItems(withExternalIdentifier externalIdentifier: String) -> [EKCalendarItem] {
        LiveStoreGuard.check("GuardedTestStore.calendarItems(withExternalIdentifier:)")
        return super.calendarItems(withExternalIdentifier: externalIdentifier)
    }
    override func save(_ event: EKEvent, span: EKSpan) throws {
        LiveStoreGuard.check("GuardedTestStore.save(event)"); try super.save(event, span: span)
    }
    override func save(_ event: EKEvent, span: EKSpan, commit: Bool) throws {
        LiveStoreGuard.check("GuardedTestStore.save(event, commit)"); try super.save(event, span: span, commit: commit)
    }
    override func remove(_ event: EKEvent, span: EKSpan) throws {
        LiveStoreGuard.check("GuardedTestStore.remove(event)"); try super.remove(event, span: span)
    }
    override func remove(_ event: EKEvent, span: EKSpan, commit: Bool) throws {
        LiveStoreGuard.check("GuardedTestStore.remove(event, commit)"); try super.remove(event, span: span, commit: commit)
    }
    override func event(withIdentifier identifier: String) -> EKEvent? {
        LiveStoreGuard.check("GuardedTestStore.event(withIdentifier:)"); return super.event(withIdentifier: identifier)
    }
    override func events(matching predicate: NSPredicate) -> [EKEvent] {
        LiveStoreGuard.check("GuardedTestStore.events(matching:)"); return super.events(matching: predicate)
    }
    override func enumerateEvents(matching predicate: NSPredicate, using block: @escaping EKEventSearchCallback) {
        LiveStoreGuard.check("GuardedTestStore.enumerateEvents(matching:using:)"); super.enumerateEvents(matching: predicate, using: block)
    }
    override func save(_ reminder: EKReminder, commit: Bool) throws {
        LiveStoreGuard.check("GuardedTestStore.save(reminder)"); try super.save(reminder, commit: commit)
    }
    override func remove(_ reminder: EKReminder, commit: Bool) throws {
        LiveStoreGuard.check("GuardedTestStore.remove(reminder)"); try super.remove(reminder, commit: commit)
    }
    override func fetchReminders(matching predicate: NSPredicate, completion: @escaping ([EKReminder]?) -> Void) -> Any {
        LiveStoreGuard.check("GuardedTestStore.fetchReminders(matching:)"); return super.fetchReminders(matching: predicate, completion: completion)
    }
    override func commit() throws { LiveStoreGuard.check("GuardedTestStore.commit"); try super.commit() }
    override func reset() { LiveStoreGuard.check("GuardedTestStore.reset"); super.reset() }
    override func refreshSourcesIfNecessary() {
        LiveStoreGuard.check("GuardedTestStore.refreshSourcesIfNecessary"); super.refreshSourcesIfNecessary()
    }
    // PR #603 verify r3: the delegate sources and the access requests too.
    override var delegateSources: [EKSource] { LiveStoreGuard.check("GuardedTestStore.delegateSources"); return super.delegateSources }
    override func requestFullAccessToEvents(completion: @escaping EKEventStoreRequestAccessCompletionHandler) {
        LiveStoreGuard.check("GuardedTestStore.requestFullAccessToEvents"); super.requestFullAccessToEvents(completion: completion)
    }
    override func requestWriteOnlyAccessToEvents(completion: @escaping EKEventStoreRequestAccessCompletionHandler) {
        LiveStoreGuard.check("GuardedTestStore.requestWriteOnlyAccessToEvents"); super.requestWriteOnlyAccessToEvents(completion: completion)
    }
    override func requestFullAccessToReminders(completion: @escaping EKEventStoreRequestAccessCompletionHandler) {
        LiveStoreGuard.check("GuardedTestStore.requestFullAccessToReminders"); super.requestFullAccessToReminders(completion: completion)
    }
    override func requestAccess(to entityType: EKEntityType, completion: @escaping EKEventStoreRequestAccessCompletionHandler) {
        LiveStoreGuard.check("GuardedTestStore.requestAccess(to:)"); super.requestAccess(to: entityType, completion: completion)
    }
}

/// #600 (PR #603 Codex seat M1): `CheICalRaisingEventStore` (#288) as the tests build it. The
/// Objective-C parent overrides the two lookups an event lookup makes (`eventWithIdentifier:`,
/// `calendarItemWithIdentifier:`), so they never reach EventKit; this subclass guards every other
/// member `GuardedTestStore` guards, so a test or a future change that asks it for anything else
/// stops the test process instead of reading the live store.
final class GuardedRaisingEventStore: CheICalRaisingEventStore, @unchecked Sendable {
    override var sources: [EKSource] { LiveStoreGuard.check("GuardedRaisingEventStore.sources"); return super.sources }
    override func source(withIdentifier identifier: String) -> EKSource? {
        LiveStoreGuard.check("GuardedRaisingEventStore.source(withIdentifier:)"); return super.source(withIdentifier: identifier)
    }
    override func calendars(for entityType: EKEntityType) -> [EKCalendar] {
        LiveStoreGuard.check("GuardedRaisingEventStore.calendars(for:)"); return super.calendars(for: entityType)
    }
    override func calendar(withIdentifier identifier: String) -> EKCalendar? {
        LiveStoreGuard.check("GuardedRaisingEventStore.calendar(withIdentifier:)"); return super.calendar(withIdentifier: identifier)
    }
    override var defaultCalendarForNewEvents: EKCalendar? {
        LiveStoreGuard.check("GuardedRaisingEventStore.defaultCalendarForNewEvents"); return super.defaultCalendarForNewEvents
    }
    override func defaultCalendarForNewReminders() -> EKCalendar? {
        LiveStoreGuard.check("GuardedRaisingEventStore.defaultCalendarForNewReminders"); return super.defaultCalendarForNewReminders()
    }
    override func saveCalendar(_ calendar: EKCalendar, commit: Bool) throws {
        LiveStoreGuard.check("GuardedRaisingEventStore.saveCalendar"); try super.saveCalendar(calendar, commit: commit)
    }
    override func removeCalendar(_ calendar: EKCalendar, commit: Bool) throws {
        LiveStoreGuard.check("GuardedRaisingEventStore.removeCalendar"); try super.removeCalendar(calendar, commit: commit)
    }
    override func calendarItems(withExternalIdentifier externalIdentifier: String) -> [EKCalendarItem] {
        LiveStoreGuard.check("GuardedRaisingEventStore.calendarItems(withExternalIdentifier:)")
        return super.calendarItems(withExternalIdentifier: externalIdentifier)
    }
    override func save(_ event: EKEvent, span: EKSpan) throws {
        LiveStoreGuard.check("GuardedRaisingEventStore.save(event)"); try super.save(event, span: span)
    }
    override func save(_ event: EKEvent, span: EKSpan, commit: Bool) throws {
        LiveStoreGuard.check("GuardedRaisingEventStore.save(event, commit)"); try super.save(event, span: span, commit: commit)
    }
    override func remove(_ event: EKEvent, span: EKSpan) throws {
        LiveStoreGuard.check("GuardedRaisingEventStore.remove(event)"); try super.remove(event, span: span)
    }
    override func remove(_ event: EKEvent, span: EKSpan, commit: Bool) throws {
        LiveStoreGuard.check("GuardedRaisingEventStore.remove(event, commit)"); try super.remove(event, span: span, commit: commit)
    }
    override func events(matching predicate: NSPredicate) -> [EKEvent] {
        LiveStoreGuard.check("GuardedRaisingEventStore.events(matching:)"); return super.events(matching: predicate)
    }
    override func enumerateEvents(matching predicate: NSPredicate, using block: @escaping EKEventSearchCallback) {
        LiveStoreGuard.check("GuardedRaisingEventStore.enumerateEvents(matching:using:)"); super.enumerateEvents(matching: predicate, using: block)
    }
    override func save(_ reminder: EKReminder, commit: Bool) throws {
        LiveStoreGuard.check("GuardedRaisingEventStore.save(reminder)"); try super.save(reminder, commit: commit)
    }
    override func remove(_ reminder: EKReminder, commit: Bool) throws {
        LiveStoreGuard.check("GuardedRaisingEventStore.remove(reminder)"); try super.remove(reminder, commit: commit)
    }
    override func fetchReminders(matching predicate: NSPredicate, completion: @escaping ([EKReminder]?) -> Void) -> Any {
        LiveStoreGuard.check("GuardedRaisingEventStore.fetchReminders(matching:)"); return super.fetchReminders(matching: predicate, completion: completion)
    }
    override func commit() throws { LiveStoreGuard.check("GuardedRaisingEventStore.commit"); try super.commit() }
    override func reset() { LiveStoreGuard.check("GuardedRaisingEventStore.reset"); super.reset() }
    override func refreshSourcesIfNecessary() {
        LiveStoreGuard.check("GuardedRaisingEventStore.refreshSourcesIfNecessary"); super.refreshSourcesIfNecessary()
    }
    // PR #603 verify r3: the delegate sources and the access requests too.
    override var delegateSources: [EKSource] { LiveStoreGuard.check("GuardedRaisingEventStore.delegateSources"); return super.delegateSources }
    override func requestFullAccessToEvents(completion: @escaping EKEventStoreRequestAccessCompletionHandler) {
        LiveStoreGuard.check("GuardedRaisingEventStore.requestFullAccessToEvents"); super.requestFullAccessToEvents(completion: completion)
    }
    override func requestWriteOnlyAccessToEvents(completion: @escaping EKEventStoreRequestAccessCompletionHandler) {
        LiveStoreGuard.check("GuardedRaisingEventStore.requestWriteOnlyAccessToEvents"); super.requestWriteOnlyAccessToEvents(completion: completion)
    }
    override func requestFullAccessToReminders(completion: @escaping EKEventStoreRequestAccessCompletionHandler) {
        LiveStoreGuard.check("GuardedRaisingEventStore.requestFullAccessToReminders"); super.requestFullAccessToReminders(completion: completion)
    }
    override func requestAccess(to entityType: EKEntityType, completion: @escaping EKEventStoreRequestAccessCompletionHandler) {
        LiveStoreGuard.check("GuardedRaisingEventStore.requestAccess(to:)"); super.requestAccess(to: entityType, completion: completion)
    }
}
